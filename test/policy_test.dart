import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:warranty_keeper/data/expiry.dart';
import 'package:warranty_keeper/data/models.dart';
import 'package:warranty_keeper/data/reminders.dart';
import 'package:warranty_keeper/data/store.dart';

void main() {
  late Directory dir;
  setUpAll(() => sqfliteFfiInit());
  setUp(() => dir = Directory.systemTemp.createTempSync('wk'));
  tearDown(() => dir.deleteSync(recursive: true));

  Future<Store> open() => Store.open(factory: databaseFactoryFfi, path: '${dir.path}/test.db', clock: () => DateTime(2026, 12, 28));

  Item scooter() => Item(
        name: 'Scooter',
        kind: ItemKind.scooter,
        room: Room.parking,
        boughtOn: DateTime(2024, 1, 15),
        warranties: [Warranty(label: 'Product', months: 60, expiresOn: DateTime(2029, 1, 15))],
      );

  Policy cover({int? itemId, String? file, DateTime? ends}) => Policy(
        kind: PolicyKind.vehicle,
        insurer: 'Sample Insurance Co.',
        number: 'POL-99-4821',
        startsOn: DateTime(2026, 1, 15),
        endsOn: ends ?? DateTime(2027, 1, 14),
        premium: 2400,
        phone: '1800 000 000',
        itemId: itemId,
        file: file,
        remindDays: [30, 7],
      );

  String source(String name, String contents) => (File('${dir.path}/$name')..writeAsStringSync(contents)).path;

  test('a database from the last build keeps its items and gains policies', () async {
    // the tables exactly as version 1 made them
    final old = await databaseFactoryFfi.openDatabase('${dir.path}/test.db',
        options: OpenDatabaseOptions(
          version: 1,
          onCreate: (db, _) async {
            await db.execute('CREATE TABLE items(id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL, kind TEXT NOT NULL, '
                "room TEXT NOT NULL, shop TEXT NOT NULL DEFAULT '', purchase_date TEXT NOT NULL, amount REAL, "
                'bill_image_path TEXT, created_at TEXT NOT NULL)');
            await db.execute('CREATE TABLE warranties(id INTEGER PRIMARY KEY AUTOINCREMENT, item_id INTEGER NOT NULL '
                'REFERENCES items(id) ON DELETE CASCADE, label TEXT NOT NULL, months INTEGER NOT NULL, expires_on TEXT NOT NULL)');
            await db.execute('CREATE TABLE reminders(id INTEGER PRIMARY KEY AUTOINCREMENT, warranty_id INTEGER NOT NULL '
                'REFERENCES warranties(id) ON DELETE CASCADE, days_before INTEGER NOT NULL, notification_id INTEGER)');
            await db.execute('CREATE TABLE settings(key TEXT PRIMARY KEY, value TEXT NOT NULL)');
          },
        ));
    final id = await old.insert('items', {
      'name': 'Refrigerator',
      'kind': 'fridge',
      'room': 'kitchen',
      'purchase_date': '2025-08-03',
      'bill_image_path': 'kept.jpg',
      'created_at': '2025-08-03T10:00:00',
    });
    final warranty = await old.insert('warranties', {'item_id': id, 'label': 'Compressor', 'months': 120, 'expires_on': '2035-08-03'});
    await old.insert('reminders', {'warranty_id': warranty, 'days_before': 30});
    await old.insert('settings', {'key': 'accent', 'value': '3'});
    await old.close();

    var store = await open();
    final item = store.items.single;
    expect(item.name, 'Refrigerator');
    expect(item.bill, 'kept.jpg');
    expect(item.warranties.single.expiresOn, DateTime(2035, 8, 3));
    expect(item.warranties.single.remindDays, [30]);
    expect(store.accentIndex, 3);
    expect(store.policies, isEmpty);
    await store.savePolicy(cover(itemId: id));
    await store.close();

    store = await open();
    expect(store.items.single.name, 'Refrigerator');
    expect(store.policies.single.itemId, id);
  });

  test('a policy survives reopening, with its own copy of the file', () async {
    var store = await open();
    final picked = source('policy.pdf', '%PDF first');
    await store.savePolicy(cover(file: picked));
    File(picked).deleteSync();
    await store.close();

    store = await open();
    final p = store.policies.single;
    expect(p.kind, PolicyKind.vehicle);
    expect(p.insurer, 'Sample Insurance Co.');
    expect(p.number, 'POL-99-4821');
    expect(p.startsOn, DateTime(2026, 1, 15));
    expect(p.endsOn, DateTime(2027, 1, 14));
    expect(p.premium, 2400);
    expect(p.phone, '1800 000 000');
    expect(p.remindDays, [30, 7]);
    expect(p.file, endsWith('.pdf'));
    expect(store.policyFile(p)!.readAsStringSync(), '%PDF first');
  });

  test('a file with no ending is told apart by how it begins', () async {
    final store = await open();
    final a = await store.savePolicy(cover(file: source('download', '%PDF-1.7')));
    final b = await store.savePolicy(cover(file: source('snapshot', 'jpeg bytes')));
    expect(store.policyById(a)!.file, endsWith('.pdf'));
    expect(store.policyById(b)!.file, endsWith('.jpg'));
  });

  test('a replaced, removed or deleted file does not stay behind', () async {
    final store = await open();
    final id = await store.savePolicy(cover(file: source('one.pdf', '%PDF 1')));
    final first = store.policyFile(store.policyById(id)!)!;
    await store.setPolicyFile(id, source('two.jpg', 'photo'));
    final second = store.policyFile(store.policyById(id)!)!;
    expect(first.existsSync(), isFalse);
    expect(second.existsSync(), isTrue);
    // editing without touching the file keeps it
    await store.savePolicy(store.policyById(id)!.copy()..insurer = 'Other Co.');
    expect(second.existsSync(), isTrue);
    await store.deletePolicy(id);
    expect(second.existsSync(), isFalse);
    expect(store.policies, isEmpty);
  });

  test('deleting an item leaves its policy, no longer linked; editing the item keeps the link', () async {
    final store = await open();
    final item = await store.save(scooter());
    await store.savePolicy(cover(itemId: item));
    await store.save(store.byId(item)!.copy()..name = 'Activa');
    expect(store.policiesFor(item), hasLength(1));
    await store.delete(item);
    expect(store.policies.single.itemId, isNull);
  });

  test('where a policy stands', () {
    final today = DateTime(2026, 12, 28);
    expect(cover(ends: DateTime(2027, 6, 1)).stateOn(today).verdict, 'Insured');
    expect(cover().stateOn(today).verdict, 'Insured for 17 more days');
    expect(cover(ends: today).stateOn(today).verdict, 'Last day of cover');
    expect(cover(ends: DateTime(2026, 12, 27)).stateOn(today).status, Status.expired);
  });

  test('renewing offers the same length again, from the day after it ends', () {
    final next = renewalOf(cover(), DateTime(2026, 12, 28));
    expect(next.start, DateTime(2027, 1, 15));
    expect(next.end, DateTime(2028, 1, 14));
    final three = Policy(kind: PolicyKind.vehicle, insurer: 'x', startsOn: DateTime(2024, 3, 1), endsOn: DateTime(2027, 2, 28));
    expect(renewalOf(three, DateTime(2026, 12, 28)).end, DateTime(2030, 2, 28));
    // lapsed: from today, not from long ago
    final late = renewalOf(cover(ends: DateTime(2026, 6, 30)), DateTime(2026, 12, 28));
    expect(late.start, DateTime(2026, 12, 28));
    expect(yearFrom(DateTime(2026, 4, 1)), DateTime(2027, 3, 31));
  });

  group('reminders for policies', () {
    final now = DateTime(2026, 12, 1, 9);

    test('name the policy or the item, never the number', () async {
      final store = await open();
      final item = await store.save(scooter());
      final id = await store.savePolicy(cover(itemId: item));
      await store.savePolicy(cover(ends: DateTime(2027, 2, 1)));
      final plan = planReminders(store.items, now, policies: store.policies);
      expect(plan.first.title, 'Scooter insurance ends in 30 days');
      expect(plan.first.body, 'Renew by 14 Jan 2027. With Sample Insurance Co.');
      expect(plan.first.payload, 'p$id');
      expect(plan.map((r) => r.title), contains('Vehicle insurance ends in 7 days'));
      expect(plan.every((r) => !r.title.contains('4821') && !r.body.contains('4821')), isTrue);
    });

    test('never share an id with a warranty\'s', () {
      final items = [
        for (var i = 1; i <= 60; i++) scooter()..id = i..warranties.single.expiresOn = DateTime(2027, 3, 1),
      ];
      final policies = [for (var i = 1; i <= 60; i++) cover(ends: DateTime(2027, 3, 1))..id = i];
      final ids = planReminders(items, now, policies: policies).map((r) => r.id).toList();
      expect(ids.toSet().length, ids.length);
      expect(ids.every((id) => id > 0 && id <= 0x7fffffff), isTrue);
    });
  });
}
