// Backing up and restoring, tapped through the way a person would.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:warranty_keeper/data/backup_flow.dart' as flow;
import 'package:warranty_keeper/data/models.dart';
import 'package:warranty_keeper/data/store.dart';
import 'package:warranty_keeper/main.dart';
import 'package:warranty_keeper/phone.dart';
import 'package:warranty_keeper/screens/backup.dart';
import 'package:warranty_keeper/ui/controls.dart';

void main() {
  late Store store;
  late Directory dir;
  late File saved;
  setUpAll(() => sqfliteFfiInit());

  setUp(() {
    flow.rounds = 1000;
    hideFromRecents = (_) async {};
  });

  /// Runs the app on until [seen] turns up: files and the locking happen off the test's clock.
  Future<void> until(WidgetTester tester, Finder seen) async {
    for (var i = 0; i < 200 && seen.evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 100));
    }
    for (var i = 0; i < 4; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(seen, findsWidgets);
  }

  Future<void> start(WidgetTester tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(420, 940);
    addTearDown(tester.view.reset);
    await tester.runAsync(() async {
      dir = Directory.systemTemp.createTempSync('wk');
      store = await Store.open(factory: databaseFactoryFfiNoIsolate, path: '${dir.path}/b.db', clock: () => DateTime(2026, 12, 28, 9));
    });
    saved = File('${dir.path}/kept.wkbackup');
    saveFile = (path, name) async {
      File(path).copySync(saved.path);
      return true;
    };
    pickBackup = () async => saved.copySync('${dir.path}/chosen.wkbackup').path;
    await tester.pumpWidget(WarrantyKeeper(store: store));
    await until(tester, find.bySemanticsLabel('Settings'));
  }

  Item tv() => Item(name: 'Family TV', kind: ItemKind.tv, room: Room.living, boughtOn: DateTime(2026, 4, 2), warranties: []);

  Future<void> tap(WidgetTester tester, Finder what) async {
    await tester.ensureVisible(what);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(what);
    await tester.pump(const Duration(milliseconds: 400));
  }

  testWidgets('a backup made in Settings brings everything back on an empty app', (tester) async {
    await start(tester);
    late int id;
    await tester.runAsync(() async {
      id = await store.save(tv());
      await store.setBill(id, (File('${dir.path}/bill.jpg')..writeAsBytesSync(List.generate(5000, (i) => i % 251))).path);
    });
    await until(tester, find.textContaining('Family TV'));

    await tap(tester, find.bySemanticsLabel('Settings'));
    await until(tester, find.text('Never'));
    await tap(tester, find.text('Back up now'));
    await until(tester, find.text('1 item'));

    // nothing happens until the password is long enough and typed twice
    await tap(tester, find.text('Make backup'));
    expect(find.text('Backup ready'), findsNothing);
    await tester.enterText(find.byType(TextField).first, 'open sesame');
    await tester.enterText(find.byType(TextField).last, 'open sesame!');
    await tester.pump();
    expect(find.text('The two don\'t match yet.'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, 'open sesame');
    await tester.pump();
    await tap(tester, find.text('Make backup'));
    await until(tester, find.text('Backup ready'));
    expect(store.lastBackup, isNull);

    await tap(tester, find.text('Save to phone or Drive'));
    await until(tester, find.text('Backup saved'));
    expect(saved.existsSync(), isTrue);
    expect(store.lastBackup, DateTime(2026, 12, 28, 9));
    await tap(tester, find.text('Done'));
    await until(tester, find.text('Last on 28 Dec 2026'));

    // a new phone: nothing here
    await tester.runAsync(() => store.delete(id));
    await tap(tester, find.bySemanticsLabel('Back'));
    await until(tester, find.text('Restore a backup'));
    await tap(tester, find.text('Restore a backup'));
    await until(tester, find.text('Choose backup file'));
    await tap(tester, find.text('Choose backup file'));
    await until(tester, find.text('Enter its password'));

    await tester.enterText(find.byType(TextField), 'not this one');
    await tap(tester, find.text('Open backup'));
    await until(tester, find.textContaining('password'));
    await until(tester, find.text('Open backup'));
    expect(store.items, isEmpty);

    await tester.enterText(find.byType(TextField), 'open sesame');
    await tap(tester, find.text('Open backup'));
    await until(tester, find.text('1 item'));
    expect(find.textContaining('added to this phone'), findsOneWidget);
    await tap(tester, find.widgetWithText(PillButton, 'Restore'));
    await until(tester, find.text('Restored 1 item'));
    expect(find.byType(RestoreScreen), findsNothing);
    final item = store.items.single;
    expect(item.name, 'Family TV');
    expect(store.billFile(item)!.lengthSync(), 5000);
  });
}
