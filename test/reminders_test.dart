import 'dart:io';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:warranty_keeper/data/models.dart';
import 'package:warranty_keeper/data/reminders.dart';
import 'package:warranty_keeper/data/store.dart';
import 'package:warranty_keeper/notify/notifier.dart';
import 'package:warranty_keeper/notify/reminders.dart';

/// Remembers what it was told, in place of a phone.
class FakeNotifier implements Notifier {
  bool may = false;
  bool answer = true;
  bool broken = false;
  int asked = 0, opened = 0;
  List<Reminder> set = const [];
  DateTime? testAt;

  @override
  Future<void> start(void Function(String payload) onOpen) async {}
  @override
  Future<bool> allowed() async => may;
  @override
  Future<bool> ask() async {
    asked++;
    return may = answer;
  }

  @override
  Future<void> openSettings() async => opened++;
  @override
  Future<void> replaceAll(List<Reminder> reminders, Color colour) async {
    if (broken) throw StateError('no alarms');
    set = reminders;
  }

  @override
  Future<void> test(DateTime at, Color colour) async => testAt = at;
}

Item item(int? id, String name, List<Warranty> warranties, {String shop = ''}) => Item(
      id: id,
      name: name,
      kind: ItemKind.fridge,
      room: Room.kitchen,
      shop: shop,
      boughtOn: DateTime(2026, 1, 1),
      warranties: warranties,
    );

Warranty warranty(String label, DateTime ends, [List<int> days = const [30, 7]]) =>
    Warranty(label: label, months: 12, expiresOn: ends, remindDays: days);

void main() {
  final now = DateTime(2026, 12, 27, 17, 0);

  group('what is planned', () {
    test('10 am on each chosen day, soonest first', () {
      final plan = planReminders([item(1, 'Refrigerator', [warranty('Product', DateTime(2027, 3, 1))])], now);
      expect([for (final r in plan) r.at], [DateTime(2027, 1, 30, 10), DateTime(2027, 2, 22, 10)]);
    });

    test('days already past are skipped, including this morning', () {
      // 30 days before is long gone; 7 days before was today at 10
      final plan = planReminders([item(1, 'TV', [warranty('Product', DateTime(2027, 1, 3))])], now);
      expect(plan, isEmpty);
      final earlier = planReminders([item(1, 'TV', [warranty('Product', DateTime(2027, 1, 3))])], DateTime(2026, 12, 27, 9));
      expect(earlier.single.at, DateTime(2026, 12, 27, 10));
    });

    test('the words name the item, and the warranty when there is more than one', () {
      final one = planReminders([item(1, 'Refrigerator', [warranty('Product', DateTime(2027, 8, 3), [30])], shop: 'City Electronics')], now);
      expect(one.single.title, 'Refrigerator warranty ends in 30 days');
      expect(one.single.body, 'Covered until 3 Aug 2027. Bought at City Electronics.');

      final two = planReminders([
        item(1, 'Refrigerator', [warranty('Product', DateTime(2027, 8, 3), [1]), warranty('Compressor', DateTime(2035, 8, 3), [7])]),
      ], now);
      expect([for (final r in two) r.title],
          ['Refrigerator: product warranty ends tomorrow', 'Refrigerator: compressor warranty ends in 7 days']);
    });

    test('every reminder has its own id, never 0, and keeps it', () {
      final items = [
        for (var i = 1; i <= 40; i++)
          item(i, 'Item $i', [warranty('Product', DateTime(2030), [60, 30, 7]), warranty('Parts', DateTime(2030), [60, 30, 7])]),
      ];
      final ids = [for (final r in planReminders(items, now)) r.id];
      expect(ids.toSet().length, ids.length);
      expect(ids.every((id) => id > 0 && id <= 0x7fffffff), isTrue);
      expect({for (final r in planReminders(items.reversed.toList(), now)) r.id}, ids.toSet());
    });

    test('no more than the phone will hold, keeping the soonest', () {
      final items = [
        for (var i = 1; i <= 150; i++) item(i, 'Item $i', [warranty('Product', DateTime(2028, 1, i), [30, 7])]),
      ];
      final plan = planReminders(items, now);
      expect(plan.length, mostReminders);
      expect(plan.first.itemId, 1);
    });
  });

  group('keeping the phone in step', () {
    late Directory dir;
    late Store store;
    late FakeNotifier phone;
    late Reminders reminders;

    setUpAll(() => sqfliteFfiInit());
    setUp(() async {
      dir = Directory.systemTemp.createTempSync('wk');
      store = await Store.open(factory: databaseFactoryFfi, path: '${dir.path}/test.db', clock: () => now);
      phone = FakeNotifier();
      reminders = Reminders(store, phone);
    });
    tearDown(() async {
      reminders.dispose();
      await store.close();
      dir.deleteSync(recursive: true);
    });

    /// Lets the queued work finish.
    Future<void> settle() => reminders.sync();

    Item fridge() => item(null, 'Refrigerator', [warranty('Product', DateTime(2027, 8, 3))]);

    test('saving sets them, deleting clears them', () async {
      await reminders.start((_) {});
      final id = await store.save(fridge());
      await settle();
      expect(phone.set.length, 2);
      expect(phone.set.every((r) => r.itemId == id), isTrue);
      await store.delete(id);
      await settle();
      expect(phone.set, isEmpty);
    });

    test('permission is asked once, when there is first something to remind about', () async {
      await reminders.start((_) {});
      expect(phone.asked, 0);
      phone.answer = false;
      await store.save(fridge());
      await settle();
      await store.save(fridge());
      await settle();
      expect(phone.asked, 1);
      expect(reminders.allowed, isFalse);
      // still scheduled, so they arrive if notifications are allowed later
      expect(phone.set.length, 4);
    });

    test('turning on opens the phone settings if it will not ask again', () async {
      await reminders.start((_) {});
      phone.answer = false;
      await reminders.turnOn();
      expect(phone.opened, 1);
    });

    test('a test reminder is a minute ahead', () async {
      await reminders.start((_) {});
      await reminders.test();
      expect(phone.testAt, now.add(const Duration(minutes: 1)));
    });

    test('a phone that refuses is reported, not crashed', () async {
      phone.broken = true;
      await reminders.start((_) {});
      expect(reminders.problem, contains('no alarms'));
    });
  });
}
