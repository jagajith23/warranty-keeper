/// Puts the lock screen over the whole app. What was open stays as it was underneath.
library;

import 'package:material_ui/material_ui.dart';

import '../buddy/buddy.dart';
import '../theme.dart';
import '../ui/controls.dart';
import 'lock.dart';

class LockGate extends StatelessWidget {
  const LockGate({super.key, required this.lock, required this.child});
  final Lock lock;
  final Widget child;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: lock,
        child: child,
        builder: (context, child) => Stack(fit: StackFit.expand, children: [
          // nothing underneath can be seen, touched, focused or read out
          ExcludeFocus(
            excluding: lock.locked,
            child: Offstage(
              offstage: lock.locked,
              child: TickerMode(enabled: !lock.locked, child: child!),
            ),
          ),
          if (lock.locked) _LockScreen(lock: lock),
        ]),
      );
}

class _LockScreen extends StatefulWidget {
  const _LockScreen({required this.lock});
  final Lock lock;

  @override
  State<_LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<_LockScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.lock.promptIfDue();
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 14, 24, 18),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('Warranty Keeper', style: body(14, weight: FontWeight.w700)),
              const Spacer(),
              Buddy(colour: Theme.of(context).colorScheme.primary),
              const SizedBox(height: 20),
              Semantics(header: true, child: Text('Locked', textAlign: TextAlign.center, style: display(34))),
              const SizedBox(height: 8),
              Text(
                'Use your fingerprint or your phone\'s PIN to open it.',
                textAlign: TextAlign.center,
                style: body(14, color: grey, height: 1.5),
              ),
              const Spacer(),
              PillButton(label: 'Unlock', onTap: widget.lock.asking ? null : widget.lock.unlock),
            ]),
          ),
        ),
      );
}
