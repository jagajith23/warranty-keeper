// Backup and restore: what goes in comes out, and a bad file changes nothing.
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:warranty_keeper/data/backup.dart';
import 'package:warranty_keeper/data/backup_flow.dart';
import 'package:warranty_keeper/data/models.dart';
import 'package:warranty_keeper/data/store.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    rounds = 100; // the real number takes a second each time
  });

  var clock = DateTime(2026, 12, 28, 20, 30);

  Future<(Directory, Store)> fresh() async {
    final dir = Directory.systemTemp.createTempSync('wk');
    final store = await Store.open(factory: databaseFactoryFfi, path: '${dir.path}/w.db', clock: () => clock);
    addTearDown(store.close);
    return (dir, store);
  }

  File made(Directory dir, String name, int size) {
    final random = Random(size);
    return File('${dir.path}/$name')..writeAsBytesSync([for (var i = 0; i < size; i++) random.nextInt(256)]);
  }

  /// A store with a bit of everything, its photo and its policy file.
  Future<(Directory, Store, List<int>, List<int>)> filled() async {
    final (dir, store) = await fresh();
    // bigger than one piece, so that several are written
    final photo = made(dir, 'bill.jpg', 700000), paper = made(dir, 'policy.pdf', 300000);
    final id = await store.save(Item(
      name: 'Refrigerator',
      kind: ItemKind.fridge,
      room: Room.kitchen,
      shop: 'City Electronics ₹',
      boughtOn: DateTime(2026, 3, 5),
      amount: 32500.5,
      bill: photo.path,
      warranties: [
        Warranty(label: 'Product', months: 12, expiresOn: DateTime(2027, 3, 5), remindDays: [30, 7]),
        Warranty(label: 'Compressor', months: 120, expiresOn: DateTime(2036, 3, 5), remindDays: [15]),
      ],
    ));
    await store.savePolicy(Policy(
      kind: PolicyKind.device,
      insurer: 'Gadget Guard',
      number: 'AB-12',
      startsOn: DateTime(2026, 4, 1),
      endsOn: DateTime(2027, 3, 31),
      premium: 900,
      itemId: id,
      file: paper.path,
    ));
    await store.setAccent(3);
    return (dir, store, photo.readAsBytesSync(), paper.readAsBytesSync());
  }

  test('a backup restores everything on an empty app', () async {
    final (_, old, photo, paper) = await filled();
    await old.setLockOn(true);
    final file = await makeBackup(old, 'open sesame');
    expect(file.path, endsWith('warranty-keeper-2026-12-28.wkbackup'));
    // nothing readable is left in the file
    final text = String.fromCharCodes(file.readAsBytesSync());
    for (final secret in ['Gadget', 'Refrigerator', 'AB-12', 'policies']) {
      expect(text.contains(secret), isFalse, reason: secret);
    }

    final (_, store) = await fresh();
    final opened = await openBackup(store, file.path, 'open sesame');
    expect((opened.items, opened.policies, opened.files, opened.made), (1, 1, 2, clock));
    expect(store.items, isEmpty);
    await useBackup(store, opened);

    final item = store.items.single;
    expect((item.name, item.shop, item.amount, item.boughtOn), ('Refrigerator', 'City Electronics ₹', 32500.5, DateTime(2026, 3, 5)));
    expect([for (final w in item.warranties) (w.label, w.months, w.remindDays.join(','))], [('Product', 12, '30,7'), ('Compressor', 120, '15')]);
    expect(store.billFile(item)!.readAsBytesSync(), photo);
    final policy = store.policies.single;
    expect((policy.insurer, policy.number, policy.itemId, policy.premium), ('Gadget Guard', 'AB-12', item.id, 900));
    expect(store.policyFile(policy)!.readAsBytesSync(), paper);
    expect(store.accentIndex, 3);
    // the lock belongs to the phone, not to the backup
    expect(store.lockOn, isFalse);
    expect(store.staging.existsSync(), isFalse);
    // and new things still get new numbers
    final next = await store.save(Item(name: 'TV', kind: ItemKind.tv, room: Room.living, boughtOn: clock, warranties: []));
    expect(next, greaterThan(item.id!));
  });

  test('restoring replaces what is there, and clears its files away', () async {
    final (_, old, _, _) = await filled();
    final file = await makeBackup(old, 'open sesame');

    final (dir, store) = await fresh();
    final other = made(dir, 'other.jpg', 40);
    await store.save(Item(name: 'Old mixer', kind: ItemKind.mixer, room: Room.kitchen, boughtOn: clock, bill: other.path, warranties: []));
    final kept = store.billFile(store.items.single)!;
    await store.setLockOn(true);

    await useBackup(store, await openBackup(store, file.path, 'open sesame'));
    expect(store.items.map((i) => i.name), ['Refrigerator']);
    expect(kept.existsSync(), isFalse);
    expect(store.lockOn, isTrue);
  });

  test('a wrong password, a cut or changed file, and other files change nothing', () async {
    final (dir, old, _, _) = await filled();
    final file = await makeBackup(old, 'open sesame');
    final bytes = file.readAsBytesSync();

    final (_, store) = await fresh();
    await store.save(Item(name: 'Old mixer', kind: ItemKind.mixer, room: Room.kitchen, boughtOn: clock, warranties: []));

    Future<void> refused(List<int> content, BackupFault fault, [String password = 'open sesame']) async {
      final bad = File('${dir.path}/bad')..writeAsBytesSync(content);
      await expectLater(
        openBackup(store, bad.path, password),
        throwsA(isA<BackupProblem>().having((e) => e.fault, 'fault', fault)),
      );
      expect(store.staging.existsSync(), isFalse);
      expect(store.items.map((i) => i.name), ['Old mixer']);
    }

    await refused(bytes, BackupFault.wrongPassword, 'open sesamee');
    await refused([1, 2, 3], BackupFault.notBackup);
    await refused('%PDF-1.7 something long enough to be read as a header'.codeUnits, BackupFault.notBackup);
    await refused(bytes.sublist(0, bytes.length - 1), BackupFault.damaged);
    // the whole last piece missing
    await refused(bytes.sublist(0, 25 + 5 + (1 << 18) + 16), BackupFault.damaged);
    await refused([...bytes, 0], BackupFault.damaged);
    final changed = [...bytes];
    changed[bytes.length - 100] ^= 1;
    await refused(changed, BackupFault.damaged);
    final newer = [...bytes]..[4] = 2;
    await refused(newer, BackupFault.newer);
  });

  test('a file that was lost is left out, and the rest is saved', () async {
    final (_, old, _, _) = await filled();
    old.billFile(old.items.single)!.deleteSync();
    final file = await makeBackup(old, 'open sesame');
    final (_, store) = await fresh();
    await useBackup(store, await openBackup(store, file.path, 'open sesame'));
    expect(store.items.single.bill, isNull);
    expect(store.policies.single.file, isNotNull);
  });

  test('a backup that names a path outside its folders is turned away', () async {
    final dir = Directory.systemTemp.createTempSync('wk');
    final source = made(dir, 'x', 10);
    for (final name in ['bills/../../evil', '../evil', 'bills/..', 'other/a', 'bills/a/b']) {
      final out = '${dir.path}/b';
      await writeBackup(out: out, password: 'pw', manifest: {}, files: {name: source.path}, rounds: 10);
      await expectLater(
        readBackup(path: out, password: 'pw', into: '${dir.path}/into'),
        throwsA(isA<BackupProblem>()),
        reason: name,
      );
    }
    expect(File('${dir.path}/evil').existsSync(), isFalse);
  });

  test('empty files and an empty app survive the trip', () async {
    final dir = Directory.systemTemp.createTempSync('wk');
    final empty = made(dir, 'empty', 0), some = made(dir, 'some', 9);
    await writeBackup(
        out: '${dir.path}/b', password: 'pw', manifest: {'a': 1}, files: {'bills/e': empty.path, 'bills/s': some.path}, rounds: 10);
    final manifest = await readBackup(path: '${dir.path}/b', password: 'pw', into: '${dir.path}/into');
    expect(manifest['a'], 1);
    expect(File('${dir.path}/into/bills/e').lengthSync(), 0);
    expect(File('${dir.path}/into/bills/s').readAsBytesSync(), some.readAsBytesSync());

    final (_, old) = await fresh();
    final file = await makeBackup(old, 'open sesame');
    final (_, store) = await fresh();
    await useBackup(store, await openBackup(store, file.path, 'open sesame'));
    expect(store.items, isEmpty);
  });
}
