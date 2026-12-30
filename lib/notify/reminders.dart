/// Keeps the phone's scheduled notifications in step with what is saved.
library;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/reminders.dart';
import '../data/store.dart';
import '../theme.dart';
import 'notifier.dart';

class Reminders extends ChangeNotifier {
  Reminders(this.store, this.notifier);

  final Store store;
  final Notifier notifier;

  static const _askedKey = 'asked_notifications';

  /// Whether the phone lets the app show notifications; null until it has been asked.
  bool? allowed;

  /// What went wrong the last time reminders were set, if anything did.
  String? problem;

  Future<void> _queue = Future.value();
  bool _started = false;

  /// [onOpen] gets a reminder's payload when it is tapped.
  Future<void> start(void Function(String payload) onOpen) async {
    await _guard(() => notifier.start(onOpen));
    _started = true;
    store.addListener(sync);
    await sync();
  }

  /// Sets the notifications again. Calls run one after another.
  Future<void> sync() {
    if (!_started) return Future.value();
    return _queue = _queue.then((_) => _guard(_apply));
  }

  Future<void> _apply() async {
    final plan = planReminders(store.items, store.now, policies: store.policies);
    var may = await notifier.allowed();
    // ask once, the first time there is something to remind about
    if (!may && plan.isNotEmpty && await store.setting(_askedKey) == null) {
      await store.setSetting(_askedKey, 'yes');
      may = await notifier.ask();
    }
    allowed = may;
    await notifier.replaceAll(plan, _colour);
  }

  /// Asks again, or opens the phone's settings if it will no longer ask.
  Future<void> turnOn() async {
    await _guard(() async {
      if (!await notifier.ask()) await notifier.openSettings();
    });
    await sync();
  }

  /// A reminder in a minute, to see that they reach this phone.
  Future<void> test() => _guard(() => notifier.test(store.now.add(const Duration(minutes: 1)), _colour));

  Color get _colour => accents[store.accentIndex.clamp(0, accents.length - 1)].$2;

  /// A phone that refuses a notification must not stop the app.
  Future<void> _guard(Future<void> Function() job) async {
    try {
      await job();
      problem = null;
    } catch (e) {
      problem = e is PlatformException ? e.message ?? e.code : '$e';
      debugPrint('Reminders: $problem');
    }
    notifyListeners();
  }

  @override
  void dispose() {
    store.removeListener(sync);
    super.dispose();
  }
}

/// Lets any screen see whether reminders can reach the person.
class RemindersScope extends InheritedNotifier<Reminders> {
  const RemindersScope({super.key, required Reminders? reminders, required super.child}) : super(notifier: reminders);

  static Reminders? of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<RemindersScope>()?.notifier;
}
