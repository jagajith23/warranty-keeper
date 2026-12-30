import 'package:flutter_test/flutter_test.dart';
import 'package:warranty_keeper/data/models.dart';
import 'package:warranty_keeper/three_d/room.dart';

void main() {
  var id = 0;
  Item of(ItemKind kind, [Room? room]) => Item(
      id: ++id, name: kind.label, kind: kind, room: room ?? kind.room, boughtOn: DateTime(2026, 1, 1), warranties: []);

  test('one object stands for all of a kind, and none of them is left out', () {
    final items = [
      for (final kind in [ItemKind.tv, ItemKind.phone, ItemKind.laptop, ItemKind.ac])
        for (var n = 0; n < 3; n++) of(kind),
    ];
    final layout = layoutRoom(Room.living, items);
    expect(layout.more, isEmpty);
    expect([for (final p in layout.placed) (p.item as Item).kind], [ItemKind.tv, ItemKind.phone, ItemKind.laptop, ItemKind.ac]);
    expect([for (final p in layout.placed) p.group.length], [3, 3, 3, 3]);
    // the first of each, which the caller has sorted to be the most urgent
    expect(layout.placed.first.item, items.first);
  });

  test('the picked one is shown, and nothing moves', () {
    final items = [of(ItemKind.scooter), of(ItemKind.scooter), of(ItemKind.car)];
    final before = layoutRoom(Room.parking, items);
    final after = layoutRoom(Room.parking, items, prefer: items[1].id);
    expect(before.placed.first.item, items[0]);
    expect(after.placed.first.item, items[1]);
    expect([for (final p in after.placed) p.at], [for (final p in before.placed) p.at]);
  });

  test('papers: one for each kind of policy, on the walls, the picked one shown', () {
    Policy cover(PolicyKind kind) =>
        Policy(id: ++id, kind: kind, insurer: 'x', startsOn: DateTime(2026, 1, 1), endsOn: DateTime(2026, 12, 31));
    final policies = [for (var n = 0; n < 2; n++) for (final kind in PolicyKind.values) cover(kind)];
    final placed = layoutPapers(policies, prefer: policies.last.id);
    expect([for (final p in placed) p.item.model], [for (final k in PolicyKind.values) k.model]);
    expect([for (final p in placed) p.group.length], [2, 2, 2, 2]);
    expect(placed.last.item, policies.last);
    // each has a wall place of its own, clear of the others
    final boxes = [for (final p in placed) boxOfPlaced(p)];
    for (var i = 0; i < boxes.length; i++) {
      for (var j = i + 1; j < boxes.length; j++) {
        expect(boxes[i].deflate(8).overlaps(boxes[j].deflate(8)), isFalse, reason: '$i over $j');
      }
    }
    expect(layoutPapers([]), isEmpty);
  });

  test('every kind of its own room has a place', () {
    for (final room in Room.forItems) {
      final items = [for (final k in ItemKind.values) if (k.room == room) of(k)];
      expect(layoutRoom(room, items).more, isEmpty, reason: room.label);
    }
  });
}
