import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'expiry.dart';
import 'models.dart';

/// Everything the app keeps, on the phone only. Screens listen to it.
class Store extends ChangeNotifier {
  Store._(this._db, this._clock);

  final Database _db;
  final DateTime Function() _clock;

  /// Today, without the time of day.
  DateTime get today => dayOf(_clock());

  /// The moment, for deciding what is still to come.
  DateTime get now => _clock();

  /// The item saved last, so Home can show it. Home takes it once.
  int? justSaved;

  /// The same for a policy.
  int? justSavedPolicy;

  List<Item> _items = const [];
  List<Item> get items => _items;

  List<Policy> _policies = const [];
  List<Policy> get policies => _policies;

  static const _accentKey = 'accent';
  int _accent = 0;
  int get accentIndex => _accent;

  /// The shape of the database. A backup says which one it was made from.
  static const schema = 2;

  /// Settings that belong to this phone: they are not saved in a backup or replaced by one.
  static const _phoneOnly = {'app_lock', 'pending_pick', 'asked_notifications', 'last_backup'};

  static const _lockKey = 'app_lock';
  bool _lockOn = false;

  /// Whether the app asks for a fingerprint or PIN when it is opened.
  bool get lockOn => _lockOn;

  static const _backupKey = 'last_backup';
  DateTime? _lastBackup;
  DateTime? get lastBackup => _lastBackup;

  static Future<Store> open({DatabaseFactory? factory, String? path, DateTime Function() clock = DateTime.now}) async {
    final db = await (factory ?? databaseFactory).openDatabase(
      path ?? p.join(await getDatabasesPath(), 'warranty_keeper.db'),
      options: OpenDatabaseOptions(
        version: schema,
        onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
        onCreate: _create,
        // what is already saved stays as it is; policies are added beside it
        onUpgrade: (db, from, to) async {
          if (from < 2) await _createPolicies(db);
        },
        singleInstance: false,
      ),
    );
    final store = Store._(db, clock);
    await store.load();
    return store;
  }

  static Future<void> _create(Database db, int version) async {
    await db.execute('''
      CREATE TABLE items(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        kind TEXT NOT NULL,
        room TEXT NOT NULL,
        shop TEXT NOT NULL DEFAULT '',
        purchase_date TEXT NOT NULL,
        amount REAL,
        bill_image_path TEXT,
        created_at TEXT NOT NULL
      )''');
    await db.execute('''
      CREATE TABLE warranties(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        item_id INTEGER NOT NULL REFERENCES items(id) ON DELETE CASCADE,
        label TEXT NOT NULL,
        months INTEGER NOT NULL,
        expires_on TEXT NOT NULL
      )''');
    await db.execute('''
      CREATE TABLE reminders(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        warranty_id INTEGER NOT NULL REFERENCES warranties(id) ON DELETE CASCADE,
        days_before INTEGER NOT NULL,
        notification_id INTEGER
      )''');
    await db.execute('CREATE TABLE settings(key TEXT PRIMARY KEY, value TEXT NOT NULL)');
    await _createPolicies(db);
  }

  static Future<void> _createPolicies(Database db) => db.execute('''
      CREATE TABLE policies(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        item_id INTEGER REFERENCES items(id) ON DELETE SET NULL,
        type TEXT NOT NULL,
        insurer TEXT NOT NULL,
        policy_number TEXT NOT NULL DEFAULT '',
        start_date TEXT NOT NULL,
        expires_on TEXT NOT NULL,
        premium REAL,
        claim_phone TEXT NOT NULL DEFAULT '',
        document_path TEXT,
        remind_days TEXT NOT NULL DEFAULT '30,7',
        created_at TEXT NOT NULL
      )''');

  /// Dates are kept as yyyy-mm-dd, so a change of time zone never moves them.
  static String _write(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  static DateTime _read(String s) =>
      DateTime(int.parse(s.substring(0, 4)), int.parse(s.substring(5, 7)), int.parse(s.substring(8, 10)));

  Future<void> load() async {
    _accent = int.tryParse(await setting(_accentKey) ?? '') ?? 0;
    _lockOn = await setting(_lockKey) == 'on';
    _lastBackup = DateTime.tryParse(await setting(_backupKey) ?? '');
    final itemRows = await _db.query('items');
    final warrantyRows = await _db.query('warranties', orderBy: 'id');
    final reminderRows = await _db.query('reminders', orderBy: 'days_before DESC');
    final days = <int, List<int>>{};
    for (final r in reminderRows) {
      days.putIfAbsent(r['warranty_id'] as int, () => []).add(r['days_before'] as int);
    }
    final warranties = <int, List<Warranty>>{};
    for (final r in warrantyRows) {
      warranties.putIfAbsent(r['item_id'] as int, () => []).add(Warranty(
            id: r['id'] as int,
            label: r['label'] as String,
            months: r['months'] as int,
            expiresOn: _read(r['expires_on'] as String),
            remindDays: days[r['id'] as int] ?? [],
          ));
    }
    _items = [
      for (final r in itemRows)
        Item(
          id: r['id'] as int,
          name: r['name'] as String,
          kind: ItemKind.named(r['kind'] as String),
          room: Room.values.firstWhere((x) => x.name == r['room'], orElse: () => Room.living),
          shop: r['shop'] as String,
          boughtOn: _read(r['purchase_date'] as String),
          amount: (r['amount'] as num?)?.toDouble(),
          bill: r['bill_image_path'] as String?,
          warranties: warranties[r['id'] as int] ?? [],
          createdAt: DateTime.parse(r['created_at'] as String),
        )
    ];
    _policies = [
      for (final r in await _db.query('policies'))
        Policy(
          id: r['id'] as int,
          itemId: r['item_id'] as int?,
          kind: PolicyKind.named(r['type'] as String),
          insurer: r['insurer'] as String,
          number: r['policy_number'] as String,
          startsOn: _read(r['start_date'] as String),
          endsOn: _read(r['expires_on'] as String),
          premium: (r['premium'] as num?)?.toDouble(),
          phone: r['claim_phone'] as String,
          file: r['document_path'] as String?,
          remindDays: [for (final d in (r['remind_days'] as String).split(',')) ?int.tryParse(d)],
          createdAt: DateTime.parse(r['created_at'] as String),
        )
    ];
    notifyListeners();
  }

  Item? byId(int id) {
    for (final i in _items) {
      if (i.id == id) return i;
    }
    return null;
  }

  List<Item> sorted() => byExpiry(_items, today);

  Policy? policyById(int id) {
    for (final p in _policies) {
      if (p.id == id) return p;
    }
    return null;
  }

  List<Policy> sortedPolicies() => policiesByExpiry(_policies, today);

  /// The policies on one item, soonest to end first.
  List<Policy> policiesFor(int itemId) => [for (final p in sortedPolicies()) if (p.itemId == itemId) p];

  /// Bill photos and policy files sit beside the database, in the app's private storage.
  Directory get _bills => Directory(p.join(p.dirname(_db.path), 'bills'));
  Directory get _papers => Directory(p.join(p.dirname(_db.path), 'policies'));

  File? _file(Directory dir, String? name) =>
      name == null ? null : File(p.isAbsolute(name) ? name : p.join(dir.path, name));

  /// Where an item's bill photo is, if it has one.
  File? billFile(Item item) => _file(_bills, item.bill);

  /// Where a policy's document is, if it has one.
  File? policyFile(Policy policy) => _file(_papers, policy.file);

  /// Copies a picked file into the app's folder and gives back its name there.
  Future<String> _keep(Directory dir, String source) async {
    await dir.create(recursive: true);
    var ext = p.extension(source).toLowerCase();
    // some file providers leave the ending off, so look at how the file begins
    if (ext.isEmpty) ext = await _looksLikePdf(source) ? '.pdf' : '.jpg';
    final name = '${DateTime.now().microsecondsSinceEpoch}$ext';
    await File(source).copy(p.join(dir.path, name));
    return name;
  }

  static Future<bool> _looksLikePdf(String source) async {
    final file = await File(source).open();
    try {
      return String.fromCharCodes(await file.read(4)) == '%PDF';
    } finally {
      await file.close();
    }
  }

  Future<void> _drop(Directory dir, String? name) async {
    if (name == null) return;
    try {
      await File(p.join(dir.path, name)).delete();
    } on FileSystemException {
      // already gone
    }
  }

  /// Adds, replaces or (with null) removes an item's bill photo, leaving the rest alone.
  Future<void> setBill(int id, String? source) async {
    final before = byId(id)?.bill;
    final name = source == null ? null : await _keep(_bills, source);
    await _db.update('items', {'bill_image_path': name}, where: 'id = ?', whereArgs: [id]);
    await _drop(_bills, before);
    await load();
  }

  /// The same for a policy's document.
  Future<void> setPolicyFile(int id, String? source) async {
    final before = policyById(id)?.file;
    final name = source == null ? null : await _keep(_papers, source);
    await _db.update('policies', {'document_path': name}, where: 'id = ?', whereArgs: [id]);
    await _drop(_papers, before);
    await load();
  }

  /// Adds a policy, or replaces the one with the same id.
  Future<int> savePolicy(Policy policy) async {
    final before = policy.id == null ? null : policyById(policy.id!)?.file;
    var file = policy.file;
    if (file != null && p.isAbsolute(file)) file = await _keep(_papers, file);
    final row = <String, Object?>{
      'item_id': policy.itemId,
      'type': policy.kind.name,
      'insurer': policy.insurer,
      'policy_number': policy.number,
      'start_date': _write(policy.startsOn),
      'expires_on': _write(policy.endsOn),
      'premium': policy.premium,
      'claim_phone': policy.phone,
      'document_path': file,
      'remind_days': policy.remindDays.join(','),
      'created_at': policy.createdAt.toIso8601String(),
    };
    var id = policy.id;
    if (id == null) {
      id = await _db.insert('policies', row);
    } else {
      await _db.update('policies', row, where: 'id = ?', whereArgs: [id]);
    }
    if (before != file) await _drop(_papers, before);
    justSavedPolicy = id;
    await load();
    return id;
  }

  Future<void> deletePolicy(int id) async {
    final file = policyById(id)?.file;
    await _db.delete('policies', where: 'id = ?', whereArgs: [id]);
    await _drop(_papers, file);
    await load();
  }

  /// Adds a new item, or replaces the one with the same id, warranties and all.
  Future<int> save(Item item) async {
    final before = item.id == null ? null : byId(item.id!)?.bill;
    var bill = item.bill;
    if (bill != null && p.isAbsolute(bill)) bill = await _keep(_bills, bill);
    final id = await _db.transaction((tx) async {
      final row = <String, Object?>{
        'name': item.name,
        'kind': item.kind.name,
        'room': item.room.name,
        'shop': item.shop,
        'purchase_date': _write(item.boughtOn),
        'amount': item.amount,
        'bill_image_path': bill,
        'created_at': item.createdAt.toIso8601String(),
      };
      var id = item.id;
      if (id == null) {
        id = await tx.insert('items', row);
      } else {
        await tx.update('items', row, where: 'id = ?', whereArgs: [id]);
        await tx.delete('warranties', where: 'item_id = ?', whereArgs: [id]);
      }
      for (final w in item.warranties) {
        final warrantyId = await tx.insert('warranties', {
          'item_id': id,
          'label': w.label,
          'months': w.months,
          'expires_on': _write(w.expiresOn),
        });
        for (final d in w.remindDays) {
          await tx.insert('reminders', {'warranty_id': warrantyId, 'days_before': d});
        }
      }
      return id;
    });
    if (before != bill) await _drop(_bills, before);
    justSaved = id;
    await load();
    return id;
  }

  Future<void> delete(int id) async {
    final bill = byId(id)?.bill;
    await _db.delete('items', where: 'id = ?', whereArgs: [id]);
    await _drop(_bills, bill);
    await load();
  }

  Future<void> setAccent(int index) async {
    _accent = index;
    // recolour at once; the write follows
    notifyListeners();
    await _db.insert('settings', {'key': _accentKey, 'value': '$index'}, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> setLockOn(bool on) async {
    await setSetting(_lockKey, on ? 'on' : 'off');
    _lockOn = on;
    notifyListeners();
  }

  /// Notes that a backup has just been saved somewhere.
  Future<void> noteBackup() async {
    _lastBackup = now;
    await setSetting(_backupKey, _lastBackup!.toIso8601String());
    notifyListeners();
  }

  /// Everything a backup holds: the rows of each table, and where each saved file is,
  /// under the name it will have in the backup.
  Future<({Map<String, List<Map<String, Object?>>> tables, Map<String, String> files})> snapshot() async {
    final tables = await _db.transaction((tx) async => {
          for (final t in _tables) t: [for (final r in await tx.query(t)) {...r}],
          'settings': [
            for (final r in await tx.query('settings'))
              if (!_phoneOnly.contains(r['key'])) {...r},
          ],
        });
    final files = <String, String>{};
    for (final (table, column, folder, dir) in [
      ('items', 'bill_image_path', 'bills', _bills),
      ('policies', 'document_path', 'policies', _papers),
    ]) {
      for (final row in tables[table]!) {
        final file = _file(dir, row[column] as String?);
        if (file == null) continue;
        // a row whose file has gone is saved without one
        if (!file.existsSync()) {
          row[column] = null;
          continue;
        }
        final name = p.basename(file.path);
        row[column] = name;
        files['$folder/$name'] = file.path;
      }
    }
    return (tables: tables, files: files);
  }

  /// Parents before the rows that point at them.
  static const _tables = ['items', 'warranties', 'reminders', 'policies'];

  /// Replaces everything saved here with what came out of a backup. [staged] holds its
  /// files. The rows are swapped in one step, so a failure leaves what was here as it was.
  Future<void> restore(Map<String, Object?> tables, Directory staged) async {
    final rows = {
      for (final t in [..._tables, 'settings'])
        t: [for (final r in (tables[t] as List? ?? const [])) Map<String, Object?>.from(r as Map)],
    };
    try {
      for (final (folder, dir) in [('bills', _bills), ('policies', _papers)]) {
        final from = Directory(p.join(staged.path, folder));
        if (!from.existsSync()) continue;
        await dir.create(recursive: true);
        await for (final f in from.list()) {
          if (f is File) await f.rename(p.join(dir.path, p.basename(f.path)));
        }
      }
      await _db.transaction((tx) async {
        for (final t in _tables.reversed) {
          await tx.delete(t);
        }
        for (final t in _tables) {
          for (final r in rows[t]!) {
            await tx.insert(t, r);
          }
        }
        await tx.delete('settings', where: 'key NOT IN (${_phoneOnly.map((_) => '?').join(',')})', whereArgs: [..._phoneOnly]);
        for (final r in rows['settings']!) {
          if (!_phoneOnly.contains(r['key'])) await tx.insert('settings', r);
        }
      });
    } finally {
      // whichever way it went, keep only the files that a row still names
      await _sweep('items', 'bill_image_path', _bills);
      await _sweep('policies', 'document_path', _papers);
      await load();
    }
  }

  Future<void> _sweep(String table, String column, Directory dir) async {
    if (!dir.existsSync()) return;
    final named = {
      for (final r in await _db.query(table, columns: [column]))
        if (r[column] != null) p.basename(r[column] as String),
    };
    await for (final f in dir.list()) {
      if (f is File && !named.contains(p.basename(f.path))) await f.delete();
    }
  }

  /// A place to unpack a backup, beside the database so files can be moved, not copied.
  Directory get staging => Directory(p.join(p.dirname(_db.path), 'restoring'));

  /// Small things the app remembers about itself.
  Future<String?> setting(String key) async {
    final rows = await _db.query('settings', where: 'key = ?', whereArgs: [key]);
    return rows.isEmpty ? null : rows.first['value'] as String;
  }

  Future<void> setSetting(String key, String value) async =>
      _db.insert('settings', {'key': key, 'value': value}, conflictAlgorithm: ConflictAlgorithm.replace);

  Future<void> close() => _db.close();
}
