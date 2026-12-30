// The app lock: when it shuts, what opens it, and what stays hidden meanwhile.
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:warranty_keeper/data/store.dart';
import 'package:warranty_keeper/lock/lock.dart';
import 'package:warranty_keeper/lock/owner.dart';
import 'package:warranty_keeper/main.dart';
import 'package:warranty_keeper/phone.dart';
import 'package:warranty_keeper/screens/settings.dart';
import 'package:warranty_keeper/ui/away.dart';
import 'package:warranty_keeper/ui/controls.dart';

void main() {
  late Store store;
  late List<String> asked;
  late List<bool> hidden;
  var answer = Proof.yes;
  setUpAll(() => sqfliteFfiInit());

  setUp(() {
    asked = [];
    hidden = [];
    answer = Proof.yes;
    canLock = () async => true;
    askOwner = (reason) async {
      asked.add(reason);
      return answer;
    };
    hideFromRecents = (hide) async => hidden.add(hide);
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
      await tester.pump(const Duration(milliseconds: 200));
    }
  }

  Future<void> start(WidgetTester tester, {required bool on}) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(420, 940);
    addTearDown(tester.view.reset);
    await tester.runAsync(() async {
      final dir = Directory.systemTemp.createTempSync('wk');
      store = await Store.open(factory: databaseFactoryFfiNoIsolate, path: '${dir.path}/l.db', clock: () => DateTime(2026, 12, 28, 9));
      if (on) await store.setLockOn(true);
    });
    await tester.pumpWidget(WarrantyKeeper(store: store));
    await settle(tester);
  }

  Future<void> leaveAndReturn(WidgetTester tester) async {
    for (final s in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
    await tester.pump();
    for (final s in [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
    await settle(tester);
  }

  final locked = find.text('Locked');
  Finder home() => find.bySemanticsLabel('Settings');

  testWidgets('with the lock off the app just opens', (tester) async {
    await start(tester, on: false);
    expect(locked, findsNothing);
    expect(asked, isEmpty);
    await leaveAndReturn(tester);
    expect(locked, findsNothing);
    expect(hidden, [false]);
  });

  testWidgets('a locked app shows nothing until the owner is recognised', (tester) async {
    answer = Proof.no;
    await start(tester, on: true);
    expect(locked, findsOneWidget);
    expect(home(), findsNothing);
    // it asked once by itself, and doesn't nag
    expect(asked, ['Unlock Warranty Keeper']);
    await settle(tester);
    expect(asked, hasLength(1));
    expect(hidden, [true]);

    answer = Proof.yes;
    await tester.tap(find.text('Unlock'));
    await settle(tester);
    expect(asked, hasLength(2));
    expect(locked, findsNothing);
    expect(home(), findsOneWidget);
  });

  testWidgets('leaving shuts it again, with the page underneath kept', (tester) async {
    await start(tester, on: true);
    await tester.tap(home());
    await settle(tester);
    expect(find.byType(SettingsScreen), findsOneWidget);

    answer = Proof.no;
    await leaveAndReturn(tester);
    expect(locked, findsOneWidget);
    expect(find.byType(SettingsScreen), findsNothing);
    expect(asked, hasLength(2));

    // "back" leaves the app rather than turning pages that can't be seen
    final left = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'SystemNavigator.pop') left.add(call.method);
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(left, ['SystemNavigator.pop']);

    answer = Proof.yes;
    await tester.tap(find.text('Unlock'));
    await settle(tester);
    expect(find.byType(SettingsScreen), findsOneWidget);
  });

  testWidgets('the camera, a share or the file chooser does not count as leaving', (tester) async {
    await start(tester, on: true);
    await tester.runAsync(() async {});
    final job = Future<void>.delayed(const Duration(seconds: 1));
    final away = whileAway(() => job);
    await leaveAndReturn(tester);
    expect(locked, findsNothing);
    await tester.pump(const Duration(seconds: 1));
    await away;
    // once it is closed, leaving counts again
    answer = Proof.no;
    await leaveAndReturn(tester);
    expect(locked, findsOneWidget);
  });

  testWidgets('even then, being gone for more than three minutes shuts it', (tester) async {
    await start(tester, on: false);
    var now = DateTime(2026, 12, 28, 9);
    await tester.runAsync(() => store.setLockOn(true));
    final lock = Lock(store, clock: () => now);
    addTearDown(lock.dispose);
    await lock.unlock();
    expect(lock.locked, isFalse);
    answer = Proof.no;
    await whileAway(() async {
      lock.left();
      now = now.add(const Duration(minutes: 2));
      lock.back();
      expect(lock.locked, isFalse);
      lock.left();
      now = now.add(const Duration(minutes: 4));
      lock.back();
      expect(lock.locked, isTrue);
    });
  });

  testWidgets('with no screen lock left on the phone, it lets the owner in and turns off', (tester) async {
    answer = Proof.noScreenLock;
    await start(tester, on: true);
    expect(locked, findsNothing);
    expect(store.lockOn, isFalse);
  });

  testWidgets('Settings turns it on and off, asking the owner both ways', (tester) async {
    await start(tester, on: false);
    await tester.tap(home());
    await settle(tester);
    final toggle = find.byType(Toggle);
    await tester.ensureVisible(toggle);
    await settle(tester);

    // a phone with no lock of its own
    canLock = () async => false;
    await tester.tap(toggle);
    await settle(tester);
    expect(store.lockOn, isFalse);
    expect(find.textContaining('Set a screen lock'), findsOneWidget);
    expect(asked, isEmpty);

    // changing their mind at the prompt leaves it off
    canLock = () async => true;
    answer = Proof.no;
    await tester.tap(toggle);
    await settle(tester);
    expect(store.lockOn, isFalse);

    answer = Proof.yes;
    await tester.tap(toggle);
    await settle(tester);
    expect(store.lockOn, isTrue);
    expect(locked, findsNothing);
    expect(hidden.last, isTrue);

    answer = Proof.no;
    await tester.tap(toggle);
    await settle(tester);
    expect(store.lockOn, isTrue);

    answer = Proof.yes;
    await tester.tap(toggle);
    await settle(tester);
    expect(store.lockOn, isFalse);
    expect(asked.last, 'Turn off app lock');
  });
}
