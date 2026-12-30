// What happens when Android closes the app while the camera or file browser is open.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:warranty_keeper/data/models.dart';
import 'package:warranty_keeper/data/store.dart';
import 'package:warranty_keeper/main.dart';
import 'package:warranty_keeper/ui/pick.dart';

void main() {
  late Directory dir;
  late Store store;
  late File photo;
  var now = DateTime(2026, 12, 28, 11);
  setUpAll(() => sqfliteFfiInit());

  Future<void> start(WidgetTester tester, PickNote Function() note, {bool kept = true, Duration after = Duration.zero}) async {
    tester.view.devicePixelRatio = 2;
    tester.view.physicalSize = const Size(780, 1688);
    addTearDown(tester.view.reset);
    await tester.runAsync(() async {
      await store.setSetting('pending_pick', note().encode(now));
    });
    now = now.add(after);
    lostPhoto = () async => kept ? photo.path : null;
    await tester.pumpWidget(WarrantyKeeper(store: store));
    // the database work happens off the test's clock
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await tester.pump(const Duration(milliseconds: 200));
    }
  }

  Future<void> open(WidgetTester tester) => tester.runAsync(() async {
        dir = Directory.systemTemp.createTempSync('wk');
        photo = File('${dir.path}/lost.jpg')..writeAsBytesSync([1, 2, 3]);
        store = await Store.open(factory: databaseFactoryFfiNoIsolate, path: '${dir.path}/t.db', clock: () => now);
      });

  Item tv() => Item(name: 'TV', kind: ItemKind.tv, room: Room.living, boughtOn: DateTime(2026, 4, 2), warranties: []);

  testWidgets('a bill photo taken for a saved item is put on it', (tester) async {
    await open(tester);
    late int id;
    await tester.runAsync(() async => id = await store.save(tv()));
    await start(tester, () => PickNote.item(id));
    expect(store.byId(id)!.bill, isNotNull);
    expect(find.text('Bill photo'), findsOneWidget);
  });

  testWidgets('a half-filled item form comes back with its photo', (tester) async {
    await open(tester);
    await start(
      tester,
      () => const PickNote.itemForm({
        'id': null,
        'kind': 'fridge',
        'from': 'kitchen',
        'name': 'Fridge upstairs',
        'shop': 'City Electronics',
        'amount': '32500',
        'room': 'living',
        'boughtOn': '2026-03-05T00:00:00.000',
        'bill': null,
      }),
    );
    expect(find.text('The details'), findsOneWidget);
    expect(find.text('Fridge upstairs'), findsOneWidget);
    expect(find.text('City Electronics'), findsOneWidget);
    expect(find.text('5 Mar 2026'), findsOneWidget);
    expect(find.text('Change'), findsOneWidget);
  });

  testWidgets('a half-filled policy form comes back, even with no file', (tester) async {
    await open(tester);
    await start(
      tester,
      () => const PickNote.policyForm({
        'id': null,
        'renew': false,
        'kind': 'vehicle',
        'insurer': 'Road Assurance',
        'number': 'AB-12',
        'premium': '2400',
        'phone': '1800 000 000',
        'starts': '2026-01-15T00:00:00.000',
        'ends': '2027-01-14T00:00:00.000',
        'endSet': true,
        'item': null,
        'file': null,
        'days': [30, 7],
      }),
      kept: false,
    );
    expect(find.text('Add insurance'), findsOneWidget);
    expect(find.text('Road Assurance'), findsWidgets);
    expect(find.text('14 Jan 2027'), findsWidgets);
    expect(find.text('+ Policy file'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('an old note is let go', (tester) async {
    await open(tester);
    late int id;
    await tester.runAsync(() async => id = await store.save(tv()));
    await start(tester, () => PickNote.item(id), after: const Duration(hours: 2));
    expect(store.byId(id)!.bill, isNull);
    expect(find.text('Bill photo'), findsNothing);
  });

  testWidgets('the note is cleared once the choice comes back', (tester) async {
    await open(tester);
    String? during;
    pickPhoto = (camera) async {
      during = await store.setting('pending_pick');
      return null;
    };
    late BuildContext context;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(builder: (c) {
      context = c;
      return const SizedBox();
    }))));
    final choice = chooseFile(context, store, note: const PickNote.item(1), title: 'Bill photo', hint: '');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Take a photo'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pumpAndSettle();
    expect(await choice, isNull);
    expect(PickNote.decode(during!)!.note.id, 1);
    await tester.runAsync(() async => expect(await store.setting('pending_pick'), ''));
  });
}
