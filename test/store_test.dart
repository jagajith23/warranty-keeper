import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:warranty_keeper/data/models.dart';
import 'package:warranty_keeper/data/store.dart';

void main() {
  late Directory dir;
  setUpAll(() => sqfliteFfiInit());
  setUp(() {
    dir = Directory.systemTemp.createTempSync('wk');
  });
  tearDown(() => dir.deleteSync(recursive: true));

  Future<Store> open() => Store.open(factory: databaseFactoryFfi, path: '${dir.path}/test.db');

  Item fridge() => Item(
        name: 'Refrigerator',
        kind: ItemKind.fridge,
        room: Room.kitchen,
        shop: 'City Electronics',
        boughtOn: DateTime(2025, 8, 3),
        amount: 32500,
        warranties: [
          Warranty(label: 'Product', months: 12, expiresOn: DateTime(2026, 8, 3), remindDays: [30, 7]),
          Warranty(label: 'Compressor', months: 120, expiresOn: DateTime(2035, 8, 3), remindDays: [60]),
        ],
      );

  test('items survive closing and reopening, with their warranties', () async {
    var store = await open();
    await store.save(fridge());
    await store.close();

    store = await open();
    final item = store.items.single;
    expect(item.name, 'Refrigerator');
    expect(item.kind, ItemKind.fridge);
    expect(item.room, Room.kitchen);
    expect(item.amount, 32500);
    expect(item.boughtOn, DateTime(2025, 8, 3));
    expect([for (final w in item.warranties) w.label], ['Product', 'Compressor']);
    expect(item.warranties.last.expiresOn, DateTime(2035, 8, 3));
    expect(item.warranties.first.remindDays, [30, 7]);
    await store.close();
  });

  test('editing replaces, deleting removes everything under the item', () async {
    final store = await open();
    final id = await store.save(fridge());
    final edited = store.byId(id)!.copy()
      ..name = 'Fridge'
      ..warranties = [Warranty(label: 'Product', months: 24, expiresOn: DateTime(2027, 8, 3))];
    await store.save(edited);
    expect(store.items.single.name, 'Fridge');
    expect(store.items.single.warranties.single.months, 24);

    await store.delete(id);
    expect(store.items, isEmpty);
    final again = await open();
    expect(again.items, isEmpty);
    await again.close();
    await store.close();
  });

  group('bill photos', () {
    File photo(String name, String text) => File('${dir.path}/$name')..writeAsStringSync(text);

    test('are copied in with the item and survive reopening', () async {
      var store = await open();
      final picked = photo('camera.JPG', 'first');
      final id = await store.save(fridge()..bill = picked.path);
      picked.deleteSync();
      await store.close();

      store = await open();
      final item = store.byId(id)!;
      expect(item.bill, isNot(contains('/')));
      expect(item.bill, endsWith('.jpg'));
      expect(store.billFile(item)!.readAsStringSync(), 'first');
      await store.close();
    });

    test('stay through an edit, and the old file goes when replaced or removed', () async {
      final store = await open();
      final id = await store.save(fridge()..bill = photo('a.png', 'a').path);
      final first = store.billFile(store.byId(id)!)!;
      await store.save(store.byId(id)!.copy()..name = 'Fridge');
      expect(store.billFile(store.byId(id)!)!.path, first.path);

      await store.setBill(id, photo('b.png', 'b').path);
      final second = store.billFile(store.byId(id)!)!;
      expect(first.existsSync(), isFalse);
      expect(second.readAsStringSync(), 'b');

      await store.setBill(id, null);
      expect(store.byId(id)!.bill, isNull);
      expect(second.existsSync(), isFalse);
      await store.close();
    });

    test('go when the item is deleted, or saved without one', () async {
      final store = await open();
      final a = await store.save(fridge()..bill = photo('a.jpg', 'a').path);
      final file = store.billFile(store.byId(a)!)!;
      await store.delete(a);
      expect(file.existsSync(), isFalse);

      final b = await store.save(fridge()..bill = photo('b.jpg', 'b').path);
      final other = store.billFile(store.byId(b)!)!;
      await store.save(store.byId(b)!.copy()..bill = null);
      expect(other.existsSync(), isFalse);
      await store.close();
    });
  });

  test('the chosen colour is remembered after reopening', () async {
    var store = await open();
    expect(store.accentIndex, 0);
    await store.setAccent(3);
    await store.setAccent(4);
    await store.close();

    store = await open();
    expect(store.accentIndex, 4);
    await store.close();
  });
}
