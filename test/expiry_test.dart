import 'package:flutter_test/flutter_test.dart';
import 'package:warranty_keeper/data/expiry.dart';
import 'package:warranty_keeper/data/models.dart';

final today = DateTime(2026, 12, 27);

Item item(String name, List<(String, DateTime)> ends) => Item(
      name: name,
      kind: ItemKind.other,
      room: Room.living,
      boughtOn: DateTime(2025, 1, 1),
      warranties: [for (final (label, end) in ends) Warranty(label: label, months: 12, expiresOn: end)],
    );

void main() {
  test('adding months stays inside the month', () {
    expect(addMonths(DateTime(2026, 8, 31), 6), DateTime(2027, 2, 28));
    expect(addMonths(DateTime(2027, 8, 31), 6), DateTime(2028, 2, 29));
    expect(addMonths(DateTime(2026, 12, 24), 12), DateTime(2027, 12, 24));
    expect(addMonths(DateTime(2026, 1, 15), 120), DateTime(2036, 1, 15));
    expect(addMonths(DateTime(2026, 3, 10), -3), DateTime(2025, 12, 10));
  });

  test('days are counted on the calendar', () {
    expect(daysBetween(today, DateTime(2027, 1, 3)), 7);
    expect(daysBetween(today, today), 0);
    expect(daysBetween(today, DateTime(2026, 12, 26)), -1);
  });

  test('lengths and what is left read plainly', () {
    expect(lengthWords(DateTime(2026, 12, 24), DateTime(2027, 12, 24)), '1 year');
    expect(lengthWords(DateTime(2026, 12, 24), DateTime(2028, 6, 26)), '1 year 6 months 2 days');
    expect(leftShort(today, DateTime(2027, 1, 3)), '7 days');
    expect(leftShort(today, today), 'Last day');
    expect(leftShort(today, DateTime(2026, 8, 3)), 'Lapsed');
    expect(leftShort(today, DateTime(2027, 7, 30)), '7 months');
    expect(leftShort(today, DateTime(2035, 8, 3)), '8y 7m');
  });

  test('money uses Indian grouping', () {
    expect(formatAmount(999), '₹999');
    expect(formatAmount(32500), '₹32,500');
    expect(formatAmount(840000), '₹8,40,000');
    expect(formatAmount(12345678), '₹1,23,45,678');
    expect(formatAmount(1299.5), '₹1,299.50');
  });

  test('status and wording', () {
    final soon = item('Mixer', [('Product', DateTime(2027, 1, 3))]).stateOn(today);
    expect(soon.status, Status.expiring);
    expect(soon.verdict, 'Covered for 7 more days');

    final fine = item('TV', [('Product', DateTime(2027, 6, 10))]).stateOn(today);
    expect(fine.status, Status.active);
    expect(fine.verdict, 'Covered');

    final part = item('Fridge', [('Product', DateTime(2026, 8, 3)), ('Compressor', DateTime(2035, 8, 3))]).stateOn(today);
    expect(part.status, Status.active);
    expect(part.verdict, 'Only the compressor is covered');

    final gone = item('AC', [('Product', DateTime(2026, 11, 12))]).stateOn(today);
    expect(gone.status, Status.expired);
    expect(gone.verdict, 'Not covered');

    final last = item('Phone', [('Product', today)]).stateOn(today);
    expect(last.status, Status.expiring);
    expect(last.verdict, 'Last day of cover');
  });

  test('a second one of a kind is offered a numbered name', () {
    final phone = item('Phone', [('Product', DateTime(2030, 1, 1))])..kind = ItemKind.phone;
    expect(freshName('Phone', const []), 'Phone');
    expect(freshName('Phone', [phone]), 'Phone 2');
    expect(freshName('Phone', [phone, phone.copy()..name = 'phone 2']), 'Phone 3');
    expect(freshName('Phone', [phone.copy()..name = "Dad's phone"]), 'Phone');
  });

  test('two with one name are told apart by the month bought', () {
    Item tv(int id, String name, DateTime bought) =>
        Item(id: id, name: name, kind: ItemKind.tv, room: Room.living, boughtOn: bought, warranties: []);
    final a = tv(1, 'TV', DateTime(2025, 6, 2)), b = tv(2, 'TV', DateTime(2026, 1, 9)), c = tv(3, 'Bedroom TV', DateTime(2026, 1, 9));
    expect(tellApart(a, [a, b, c]), 'TV, Jun 2025');
    expect(tellApart(c, [a, b, c]), 'Bedroom TV');
    final d = tv(4, 'TV', DateTime(2025, 6, 20));
    expect([tellApart(a, [a, d]), tellApart(d, [a, d])], ['TV, Jun 2025 (1)', 'TV, Jun 2025 (2)']);
  });

  test('search understands everyday words', () {
    final fridge = item('Refrigerator', [('Compressor', DateTime(2030, 1, 1))])..kind = ItemKind.fridge;
    for (final q in ['frid', 'Fridge', 'refrig', 'comp', 'living fridge']) {
      expect(fridge.matches(q), isTrue, reason: q);
    }
    final mixer = item('Mixer grinder', [('Product', DateTime(2030, 1, 1))])..kind = ItemKind.mixer;
    expect(mixer.matches('mixie'), isTrue);
    expect(mixer.matches('tv'), isFalse);
    // 'ac' is a whole word of its own, not a piece of another
    expect(mixer.matches('ac'), isFalse);
  });

  test('soonest expiry comes first, lapsed last', () {
    final list = [
      item('lapsed long ago', [('Product', DateTime(2025, 1, 1))]),
      item('far', [('Product', DateTime(2030, 1, 1))]),
      item('near', [('Product', DateTime(2027, 1, 1))]),
      item('just lapsed', [('Product', DateTime(2026, 12, 1))]),
    ];
    expect([for (final i in byExpiry(list, today)) i.name], ['near', 'far', 'just lapsed', 'lapsed long ago']);
  });
}
