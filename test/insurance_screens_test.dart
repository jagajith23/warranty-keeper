// The insurance screens, tapped through.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:warranty_keeper/data/models.dart';
import 'package:warranty_keeper/data/reminders.dart';
import 'package:warranty_keeper/data/store.dart';
import 'package:warranty_keeper/main.dart';
import 'package:warranty_keeper/notify/notifier.dart';
import 'package:warranty_keeper/notify/reminders.dart';
import 'package:warranty_keeper/phone.dart';
import 'package:warranty_keeper/screens/policy_details.dart';
import 'package:warranty_keeper/screens/policy_file.dart';

class Phone implements Notifier {
  void Function(String)? open;
  List<Reminder> set = const [];
  @override
  Future<void> start(void Function(String payload) onOpen) async => open = onOpen;
  @override
  Future<bool> allowed() async => true;
  @override
  Future<bool> ask() async => true;
  @override
  Future<void> openSettings() async {}
  @override
  Future<void> replaceAll(List<Reminder> reminders, Color colour) async => set = reminders;
  @override
  Future<void> test(DateTime at, Color colour) async {}
}

/// A 1x1 picture, standing in for a page of a PDF.
final dot = base64Decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==');

void main() {
  late Store store;
  setUpAll(() => sqfliteFfiInit());

  /// Lets database work, which runs off the test's clock, catch up.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 8; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
      await tester.pump(const Duration(milliseconds: 200));
    }
  }

  Future<String> open(WidgetTester tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(600, 1200);
    addTearDown(tester.view.reset);
    late Directory dir;
    await tester.runAsync(() async {
      dir = Directory.systemTemp.createTempSync('wk');
      store = await Store.open(factory: databaseFactoryFfiNoIsolate, path: '${dir.path}/i.db', clock: () => DateTime(2026, 12, 28, 9));
    });
    return dir.path;
  }

  Policy cover({String? file}) => Policy(
        kind: PolicyKind.health,
        insurer: 'Sample Insurance Co.',
        phone: '1800 000 000',
        startsOn: DateTime(2026, 4, 1),
        endsOn: DateTime(2027, 3, 31),
        file: file,
      );

  testWidgets('a saved policy is reminded about, and a tapped reminder opens it', (tester) async {
    await open(tester);
    final phone = Phone();
    await tester.pumpWidget(WarrantyKeeper(store: store, reminders: Reminders(store, phone)));
    await settle(tester);
    late int id;
    await tester.runAsync(() async => id = await store.savePolicy(cover()));
    await settle(tester);
    expect(phone.set.map((r) => r.payload), ['p$id', 'p$id']);
    // the room it went to shows it
    expect(find.text('Health insurance'), findsWidgets);

    phone.open!('p$id');
    await settle(tester);
    expect(find.byType(PolicyDetailsScreen), findsOneWidget);

    final rung = <String>[];
    dial = (n) async => rung.add(n);
    await tester.tap(find.text('Call insurer on 1800 000 000'));
    expect(rung, ['1800 000 000']);

    await tester.tap(find.text('Delete'));
    await settle(tester);
    await tester.tap(find.text('Delete').last);
    await settle(tester);
    expect(store.policies, isEmpty);
    expect(phone.set, isEmpty);
  });

  testWidgets('adding one from the + button', (tester) async {
    await open(tester);
    await tester.pumpWidget(WarrantyKeeper(store: store));
    await settle(tester);
    await tester.tap(find.bySemanticsLabel('Add'));
    await settle(tester);
    await tester.tap(find.text('Add insurance'));
    await settle(tester);
    await tester.enterText(find.byType(TextField).first, 'Road Assurance');
    await tester.pump();
    await tester.tap(find.text('Vehicle'));
    await settle(tester);
    await tester.tap(find.text('Save policy'));
    await settle(tester);
    final p = store.policies.single;
    expect(p.kind, PolicyKind.vehicle);
    expect(p.insurer, 'Road Assurance');
    expect(p.startsOn, DateTime(2026, 12, 28));
    expect(p.endsOn, DateTime(2027, 12, 27));
    expect(p.remindDays, [30, 7]);
    expect(find.text('Tap a policy'), findsOneWidget);
  });

  testWidgets('a locked PDF asks for its password', (tester) async {
    final dir = await open(tester);
    final tried = <String?>[];
    pdfPageCount = (path, password) async {
      tried.add(password);
      if (password != 'right') throw PlatformException(code: 'locked');
      return 2;
    };
    pdfPage = (path, page, width, password) async => dot;
    late int id;
    await tester.runAsync(() async {
      final file = File('$dir/p.pdf')..writeAsStringSync('%PDF');
      id = await store.savePolicy(cover(file: file.path));
    });
    await tester.pumpWidget(MaterialApp(home: PolicyFileScreen(store: store, id: id)));
    await settle(tester);
    expect(find.text('This PDF has a password'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'wrong');
    await tester.tap(find.text('Open'));
    await settle(tester);
    expect(find.textContaining('didn\'t open it'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'right');
    await tester.tap(find.text('Open'));
    await settle(tester);
    expect(find.text('Page 1 of 2. Swipe for more'), findsOneWidget);
    expect(tried, [null, 'wrong', 'right']);
    await tester.fling(find.byType(PageView), const Offset(-400, 0), 1000);
    await settle(tester);
    expect(find.text('Page 2 of 2. Swipe for more'), findsOneWidget);
  });

  testWidgets('a file that can\'t be read says so', (tester) async {
    final dir = await open(tester);
    pdfPageCount = (path, password) async => throw PlatformException(code: 'unreadable');
    late int id;
    await tester.runAsync(() async {
      final file = File('$dir/p.pdf')..writeAsStringSync('junk');
      id = await store.savePolicy(cover(file: file.path));
    });
    await tester.pumpWidget(MaterialApp(home: PolicyFileScreen(store: store, id: id)));
    await settle(tester);
    expect(find.textContaining('can\'t be opened here'), findsOneWidget);
    expect(find.text('Share'), findsOneWidget);
  });
}
