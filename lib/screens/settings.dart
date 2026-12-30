import 'package:material_ui/material_ui.dart';

import '../buddy/buddy.dart';
import '../data/expiry.dart';
import '../data/store.dart';
import '../lock/lock.dart';
import '../notify/reminders.dart';
import '../theme.dart';
import '../ui/controls.dart';
import 'backup.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key, required this.store, this.stillBuddy = false});
  final Store store;

  /// Hold the buddy in one pose (for screenshots).
  final bool stillBuddy;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final index = store.accentIndex.clamp(0, accents.length - 1);
          final (name, colour) = accents[index];
          final reminders = RemindersScope.of(context);
          final lock = LockScope.of(context);
          final last = store.lastBackup;
          void open(Widget screen) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));
          return ScreenPage(
            header: const ScreenHeader(title: 'Settings'),
            child: ListView(padding: EdgeInsets.zero, children: [
              Buddy(colour: colour, still: stillBuddy),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 0),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
                    Expanded(child: Text('Colour', style: body(15, weight: FontWeight.w700))),
                    Text(name, style: body(13, color: grey)),
                  ]),
                  const SizedBox(height: 12),
                  Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                    for (var i = 0; i < accents.length; i++) _swatch(i, i == index),
                  ]),
                  const SizedBox(height: 18),
                  Container(height: 1, color: line(.22)),
                  const SizedBox(height: 18),
                  if (reminders != null) ...[
                    _ReminderSettings(reminders: reminders),
                    const SizedBox(height: 18),
                    Container(height: 1, color: line(.22)),
                    const SizedBox(height: 18),
                  ],
                  if (lock != null) ...[
                    _LockSetting(lock: lock),
                    const SizedBox(height: 18),
                    Container(height: 1, color: line(.22)),
                    const SizedBox(height: 18),
                  ],
                  Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
                    Expanded(child: Text('Backup', style: body(15, weight: FontWeight.w700))),
                    Text(last == null ? 'Never' : 'Last on ${formatDay(last)}', style: body(13, color: grey)),
                  ]),
                  const SizedBox(height: 6),
                  Text(
                    'One password-protected file with everything, to keep somewhere safe.',
                    style: body(13, color: grey, height: 1.5),
                  ),
                  const SizedBox(height: 12),
                  PillButton(label: 'Back up now', onTap: () => open(BackupScreen(store: store))),
                  const SizedBox(height: 8),
                  PillButton(label: 'Restore from a file', primary: false, onTap: () => open(RestoreScreen(store: store))),
                  const SizedBox(height: 18),
                  Text(
                    'Everything stays on this phone. Delete the app and it all goes with it, so keep a recent backup somewhere else.',
                    style: body(13, color: colour, height: 1.5),
                  ),
                  const SizedBox(height: 24),
                ]),
              ),
            ]),
          );
        },
      );

  Widget _swatch(int i, bool on) => Flexible(
        child: Pressable(
          label: accents[i].$1,
          selected: on,
          onTap: () => store.setAccent(i),
          child: Container(
            width: 50,
            height: 50,
            padding: const EdgeInsets.all(2),
            decoration: ShapeDecoration(shape: squircle(rTile, side: on ? white : Colors.transparent, width: 2)),
            child: Padding(
              padding: const EdgeInsets.all(2),
              child: DecoratedBox(
                decoration: ShapeDecoration(color: accents[i].$2, shape: squircle(rField + 1)),
                child: on ? const Icon(Icons.check_rounded, color: black, size: 20) : null,
              ),
            ),
          ),
        ),
      );
}

class _LockSetting extends StatelessWidget {
  const _LockSetting({required this.lock});
  final Lock lock;

  Future<void> _turn(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final problem = await lock.turn(!lock.store.lockOn);
    if (problem != null) messenger.showSnackBar(SnackBar(content: Text(problem)));
  }

  @override
  Widget build(BuildContext context) => Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('App lock', style: body(15, weight: FontWeight.w700)),
            const SizedBox(height: 6),
            Text('Ask for your fingerprint or phone PIN to open the app.', style: body(13, color: grey, height: 1.5)),
          ]),
        ),
        const SizedBox(width: 16),
        Toggle(label: 'App lock', on: lock.store.lockOn, onTap: () => _turn(context)),
      ]);
}

/// Whether reminders can get through, and a way to find out.
class _ReminderSettings extends StatefulWidget {
  const _ReminderSettings({required this.reminders});
  final Reminders reminders;

  @override
  State<_ReminderSettings> createState() => _ReminderSettingsState();
}

class _ReminderSettingsState extends State<_ReminderSettings> {
  bool _sent = false;

  Future<void> _test() async {
    await widget.reminders.test();
    if (mounted) setState(() => _sent = widget.reminders.problem == null);
  }

  @override
  Widget build(BuildContext context) {
    final allowed = widget.reminders.allowed;
    final problem = widget.reminders.problem;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
        Expanded(child: Text('Reminders', style: body(15, weight: FontWeight.w700))),
        if (allowed != null) Text(allowed ? 'On' : 'Off', style: body(13, color: grey)),
      ]),
      const SizedBox(height: 6),
      Text(
        allowed == false
            ? 'Notifications are off for this app, so reminders can\'t reach you.'
            : 'Around 10 am, on the days you pick for each warranty and policy.',
        style: body(13, color: grey, height: 1.5),
      ),
      const SizedBox(height: 12),
      allowed == false
          ? PillButton(label: 'Turn on notifications', onTap: widget.reminders.turnOn)
          : PillButton(label: 'Send a test reminder', primary: false, onTap: _test),
      if (_sent && allowed != false) ...[
        const SizedBox(height: 8),
        Text(
          'It should arrive in a minute or two. Close the app now. If nothing comes, let Warranty Keeper run in the background in your phone\'s battery settings.',
          style: body(13, height: 1.5),
        ),
      ],
      if (problem != null) ...[
        const SizedBox(height: 8),
        Text('Reminders could not be set: $problem', style: body(12, color: grey, height: 1.5)),
      ],
    ]);
  }
}
