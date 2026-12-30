/// Saving everything to one locked file, and bringing it back.
library;

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../data/backup.dart';
import '../data/backup_flow.dart';
import '../data/expiry.dart';
import '../data/store.dart';
import '../phone.dart';
import '../theme.dart';
import '../ui/away.dart';
import '../ui/controls.dart';

/// Sends the backup through whatever the person picks. False if they backed out.
Future<bool> Function(File file) sendBackup = (file) async {
  final result = await SharePlus.instance.share(ShareParams(files: [XFile(file.path, mimeType: 'application/octet-stream')]));
  return result.status != ShareResultStatus.dismissed;
};

const shortestPassword = 6;

String countWords(int items, int policies) => [
      if (items > 0 || policies == 0) plural(items, 'item'),
      if (policies > 0) '$policies ${policies == 1 ? 'policy' : 'policies'}',
    ].join(', ');

String _size(int bytes) => bytes < 1000000 ? '${(bytes / 1000).ceil()} KB' : '${(bytes / 1000000).toStringAsFixed(1)} MB';

class BackupScreen extends StatefulWidget {
  const BackupScreen({super.key, required this.store});
  final Store store;

  @override
  State<BackupScreen> createState() => _BackupScreenState();
}

class _BackupScreenState extends State<BackupScreen> {
  final _first = TextEditingController(), _second = TextEditingController();
  bool _busy = false, _shown = false, _saved = false;
  File? _file;
  int _bytes = 0;
  String? _problem;

  Store get store => widget.store;

  @override
  void dispose() {
    _first.dispose();
    _second.dispose();
    // the copy made here is only a stepping stone
    _file?.parent.delete(recursive: true).then((_) {}, onError: (_) {});
    super.dispose();
  }

  bool get _empty => store.items.isEmpty && store.policies.isEmpty;

  bool get _ready => !_empty && _first.text.length >= shortestPassword && _first.text == _second.text;

  Future<void> _make() async {
    if (!_ready || _busy) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _problem = null;
    });
    try {
      final file = await makeBackup(store, _first.text);
      final bytes = await file.length();
      if (!mounted) return;
      setState(() {
        _file = file;
        _bytes = bytes;
      });
    } catch (e) {
      if (mounted) setState(() => _problem = 'The backup couldn\'t be made: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _keep(Future<bool> Function() how) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _problem = null;
    });
    try {
      if (await whileAway(how)) {
        await store.noteBackup();
        if (mounted) setState(() => _saved = true);
      }
    } on PlatformException catch (e) {
      if (mounted) setState(() => _problem = 'It couldn\'t be saved: ${e.message ?? e.code}');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final file = _file;
    return ScreenPage(
      header: const ScreenHeader(title: 'Back up', subtitle: 'One file with everything'),
      footer: file == null
          ? PillButton(label: _busy ? 'Locking the file…' : 'Make backup', onTap: _ready && !_busy ? _make : null)
          : Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (_saved) ...[
                PillButton(label: 'Done', onTap: () => Navigator.of(context).pop()),
                const SizedBox(height: 8),
                PillButton(label: 'Save another copy', primary: false, onTap: () => _keep(() => saveFile(file.path, _name(file)))),
              ] else ...[
                PillButton(label: 'Save to phone or Drive', onTap: _busy ? null : () => _keep(() => saveFile(file.path, _name(file)))),
                const SizedBox(height: 8),
                PillButton(label: 'Send it somewhere', primary: false, onTap: _busy ? null : () => _keep(() => sendBackup(file))),
              ],
            ]),
      child: file == null ? _form() : _made(file),
    );
  }

  String _name(File file) => file.uri.pathSegments.last;

  Widget _form() => _Body(children: [
        Text(_empty ? 'Nothing to save yet' : countWords(store.items.length, store.policies.length), style: display(28, weight: 600)),
        const SizedBox(height: 6),
        Text(
          _empty ? 'Add an item or a policy first.' : 'with their warranties, bill photos and policy files',
          style: body(14, color: grey, height: 1.5),
        ),
        const SizedBox(height: 28),
        Text('Lock it with a password', style: body(15, weight: FontWeight.w700)),
        const SizedBox(height: 12),
        PasswordField(
          controller: _first,
          hint: 'Password',
          shown: _shown,
          onToggle: () => setState(() => _shown = !_shown),
          onChanged: () => setState(() {}),
        ),
        const SizedBox(height: 8),
        PasswordField(
          controller: _second,
          hint: 'Type it again',
          shown: _shown,
          onChanged: () => setState(() {}),
          onDone: _make,
        ),
        const SizedBox(height: 8),
        Text(_advice, style: body(13, color: grey, height: 1.5)),
        const SizedBox(height: 18),
        Text(
          'Keep the password somewhere safe. Without it the file can\'t be opened, and nobody can reset it.',
          style: body(13, height: 1.5),
        ),
        if (_busy) ...[const SizedBox(height: 18), const _Working()],
        if (_problem != null) ...[const SizedBox(height: 12), Text(_problem!, style: body(13, height: 1.5))],
      ]);

  String get _advice {
    if (_first.text.length < shortestPassword) return 'At least $shortestPassword characters.';
    if (_first.text == _second.text) return 'Both match.';
    return _second.text.isEmpty ? 'Now type it again.' : 'The two don\'t match yet.';
  }

  Widget _made(File file) => _Body(top: 36, children: [
        Icon(_saved ? Icons.check_circle_outline_rounded : Icons.lock_outline_rounded,
            size: 44, color: Theme.of(context).colorScheme.primary),
        const SizedBox(height: 18),
        Text(_saved ? 'Backup saved' : 'Backup ready', textAlign: TextAlign.center, style: display(28, weight: 600)),
        const SizedBox(height: 8),
        Text('${_name(file)}\n${_size(_bytes)}', textAlign: TextAlign.center, style: body(13, color: grey, height: 1.6)),
        const SizedBox(height: 18),
        Text(
          _saved
              ? 'Make a new one after you add things. To bring it back, use Restore in Settings.'
              : 'It isn\'t saved anywhere yet. Keep it somewhere other than only this phone, such as Drive.',
          textAlign: TextAlign.center,
          style: body(14, height: 1.5),
        ),
        if (_problem != null) ...[
          const SizedBox(height: 12),
          Text(_problem!, textAlign: TextAlign.center, style: body(13, height: 1.5)),
        ],
      ]);
}

class RestoreScreen extends StatefulWidget {
  const RestoreScreen({super.key, required this.store});
  final Store store;

  @override
  State<RestoreScreen> createState() => _RestoreScreenState();
}

class _RestoreScreenState extends State<RestoreScreen> {
  final _password = TextEditingController();
  bool _busy = false, _shown = false;
  String? _path, _problem;
  Opened? _opened;

  Store get store => widget.store;

  @override
  void dispose() {
    _password.dispose();
    if (_opened != null) dropBackup(store);
    final path = _path;
    if (path != null) File(path).delete().then((_) {}, onError: (_) {});
    super.dispose();
  }

  Future<void> _run(Future<void> Function() job) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _problem = null;
    });
    try {
      await job();
    } on BackupProblem catch (e) {
      if (mounted) setState(() => _problem = e.message);
    } on PlatformException catch (e) {
      if (mounted) setState(() => _problem = 'That file couldn\'t be read: ${e.message ?? e.code}');
    } catch (e) {
      if (mounted) setState(() => _problem = 'That didn\'t work, and nothing was changed: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _choose() => _run(() async {
        final path = await whileAway(pickBackup);
        if (path == null || !mounted) return;
        setState(() {
          _path = path;
          _password.clear();
        });
      });

  Future<void> _open() {
    if (_password.text.isEmpty) return Future.value();
    FocusScope.of(context).unfocus();
    return _run(() async {
      final opened = await openBackup(store, _path!, _password.text);
      // the screen was left while it was being unlocked
      if (!mounted) return dropBackup(store);
      setState(() => _opened = opened);
    });
  }

  Future<void> _restore() => _run(() async {
        final opened = _opened!;
        final navigator = Navigator.of(context);
        final messenger = ScaffoldMessenger.of(context);
        _opened = null;
        try {
          await useBackup(store, opened);
        } catch (_) {
          // nothing was changed; the file has to be opened again
          if (mounted) setState(() {});
          rethrow;
        }
        navigator.popUntil((r) => r.isFirst);
        messenger.showSnackBar(SnackBar(content: Text('Restored ${countWords(opened.items, opened.policies)}')));
      });

  @override
  Widget build(BuildContext context) {
    final opened = _opened;
    return PopScope(
      // not while the data is being swapped
      canPop: !_busy,
      child: ScreenPage(
        header: const ScreenHeader(title: 'Restore', subtitle: 'From a backup file'),
        footer: opened != null
            ? Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                PillButton(label: _busy ? 'Restoring…' : 'Restore', onTap: _busy ? null : _restore),
                const SizedBox(height: 8),
                PillButton(label: 'Cancel', primary: false, onTap: _busy ? null : () => Navigator.of(context).pop()),
              ])
            : _path == null
                ? PillButton(label: 'Choose backup file', onTap: _busy ? null : _choose)
                : Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    PillButton(label: _busy ? 'Opening…' : 'Open backup', onTap: _busy ? null : _open),
                    const SizedBox(height: 8),
                    PillButton(label: 'Choose another file', primary: false, onTap: _busy ? null : _choose),
                  ]),
        child: _Body(children: [
          if (opened != null) ..._summary(opened) else if (_path == null) ..._start() else ..._locked(),
          if (_busy) ...[const SizedBox(height: 18), const _Working()],
          if (_problem != null) ...[const SizedBox(height: 14), Text(_problem!, style: body(14, height: 1.5))],
        ]),
      ),
    );
  }

  List<Widget> _start() => [
        Text('Bring your things back', style: display(28, weight: 600)),
        const SizedBox(height: 8),
        Text(
          'Choose the .wkbackup file you saved, from this phone or from Drive.',
          style: body(14, color: grey, height: 1.5),
        ),
      ];

  List<Widget> _locked() => [
        Text('Enter its password', style: display(28, weight: 600)),
        const SizedBox(height: 8),
        Text('The one you chose when you made the backup.', style: body(14, color: grey, height: 1.5)),
        const SizedBox(height: 18),
        PasswordField(
          controller: _password,
          hint: 'Password',
          shown: _shown,
          onToggle: () => setState(() => _shown = !_shown),
          onChanged: () {},
          onDone: _open,
        ),
      ];

  List<Widget> _summary(Opened opened) {
    final here = store.items.length + store.policies.length;
    final files = opened.files == 0 ? '' : ', with ${opened.files} ${opened.files == 1 ? 'photo or file' : 'photos and files'}';
    return [
      Text(countWords(opened.items, opened.policies), style: display(28, weight: 600)),
      const SizedBox(height: 8),
      Text(
        'Saved on ${formatDay(opened.made)}$files',
        style: body(14, color: grey, height: 1.5),
      ),
      const SizedBox(height: 24),
      Text(
        here == 0
            ? 'They will be added to this phone, and their reminders set again.'
            : 'Restoring removes what is in the app now (${countWords(store.items.length, store.policies.length)}) and puts these in its place.',
        style: body(15, color: here == 0 ? white : Theme.of(context).colorScheme.primary, height: 1.5),
      ),
    ];
  }
}

/// A password box with an eye to show what was typed.
class PasswordField extends StatelessWidget {
  const PasswordField({
    super.key,
    required this.controller,
    required this.hint,
    required this.shown,
    required this.onChanged,
    this.onToggle,
    this.onDone,
  });

  final TextEditingController controller;
  final String hint;
  final bool shown;
  final VoidCallback onChanged;
  final VoidCallback? onToggle, onDone;

  @override
  Widget build(BuildContext context) => Container(
        height: 56,
        padding: const EdgeInsets.only(left: 16, right: 6),
        decoration: ShapeDecoration(color: panel, shape: squircle(rChip, side: line(.24))),
        child: Row(children: [
          Expanded(
            child: TextField(
              controller: controller,
              obscureText: !shown,
              autocorrect: false,
              enableSuggestions: false,
              textInputAction: onDone == null ? TextInputAction.next : TextInputAction.done,
              onChanged: (_) => onChanged(),
              onSubmitted: onDone == null ? null : (_) => onDone!(),
              style: body(15),
              decoration: InputDecoration(border: InputBorder.none, isDense: true, hintText: hint, hintStyle: body(15, color: grey)),
            ),
          ),
          if (onToggle != null)
            Pressable(
              label: shown ? 'Hide password' : 'Show password',
              onTap: onToggle,
              child: SizedBox(
                width: 44,
                height: 44,
                child: Icon(shown ? Icons.visibility_off_outlined : Icons.visibility_outlined, size: 20, color: grey),
              ),
            ),
        ]),
      );
}

/// The scrolling part of these pages, held a little way off the heading so that nothing
/// runs into it when the keyboard pushes things up.
class _Body extends StatelessWidget {
  const _Body({required this.children, this.top = 16});
  final List<Widget> children;
  final double top;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 12),
        child: ListView(padding: EdgeInsets.fromLTRB(24, top, 24, 12), children: children),
      );
}

class _Working extends StatelessWidget {
  const _Working();

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(2),
        child: LinearProgressIndicator(minHeight: 3, backgroundColor: line(.14)),
      );
}
