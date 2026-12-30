/// When the app is shut, and what opens it.
library;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/store.dart';
import '../phone.dart';
import '../ui/away.dart';
import 'owner.dart';

class Lock extends ChangeNotifier {
  Lock(this.store, {this.clock = DateTime.now}) : _locked = store.lockOn {
    store.addListener(_follow);
    _follow();
  }

  final Store store;
  final DateTime Function() clock;

  /// Even the camera can't hold the app open longer than this.
  static const longest = Duration(minutes: 3);

  bool _locked;
  bool get locked => _locked;

  bool _asking = false;
  bool get asking => _asking;

  /// It asks by itself once each time it shuts; after that there is a button.
  bool _due = true;

  DateTime? _leftAt;
  bool? _hidden;

  /// The app has gone out of sight.
  void left() {
    _leftAt = clock();
    if (store.lockOn && !onOwnScreen) _shut();
  }

  /// And has come back.
  void back() {
    final left = _leftAt;
    _leftAt = null;
    if (store.lockOn && left != null && clock().difference(left) > longest) _shut();
    promptIfDue();
  }

  void _shut() {
    _due = true;
    if (_locked) return;
    _locked = true;
    FocusManager.instance.primaryFocus?.unfocus();
    notifyListeners();
  }

  void promptIfDue() {
    final state = WidgetsBinding.instance.lifecycleState;
    if (_locked && _due && (state == null || state == AppLifecycleState.resumed)) unlock();
  }

  Future<void> unlock() async {
    if (_asking) return;
    _asking = true;
    _due = false;
    notifyListeners();
    final proof = await _ask('Unlock Warranty Keeper');
    // with no lock left on the phone, this one would only shut the owner out
    if (proof == Proof.noScreenLock) await store.setLockOn(false);
    if (proof != Proof.no) _locked = false;
    _asking = false;
    notifyListeners();
  }

  /// Turns the lock on or off, asking the owner first. Gives back what to say if it can't.
  Future<String?> turn(bool on) async {
    const noLock = 'Set a screen lock on your phone first, then turn this on.';
    if (_asking) return null;
    try {
      if (on && !await canLock()) return noLock;
      _asking = true;
      final proof = await _ask(on ? 'Turn on app lock' : 'Turn off app lock');
      if (proof == Proof.no) return null;
      if (proof == Proof.noScreenLock && on) return noLock;
      await store.setLockOn(on);
      return null;
    } on PlatformException catch (e) {
      return 'That didn\'t work: ${e.message ?? e.code}';
    } finally {
      _asking = false;
    }
  }

  /// The phone's prompt may cover the app, which isn't leaving it.
  Future<Proof> _ask(String reason) => whileAway(() async {
        try {
          return await askOwner(reason);
        } on PlatformException {
          return Proof.no;
        }
      });

  /// Keeps the app's picture out of the list of recent apps while the lock is on.
  void _follow() {
    if (_hidden == store.lockOn) return;
    _hidden = store.lockOn;
    hideFromRecents(store.lockOn).catchError((_) {});
  }

  @override
  void dispose() {
    store.removeListener(_follow);
    super.dispose();
  }
}

/// Lets Settings reach the lock.
class LockScope extends InheritedNotifier<Lock> {
  const LockScope({super.key, required Lock lock, required super.child}) : super(notifier: lock);

  static Lock? of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<LockScope>()?.notifier;
}
