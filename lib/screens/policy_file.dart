/// The policy document inside the app: a photo to pinch, or the pages of a PDF.
library;

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../data/expiry.dart';
import '../data/models.dart';
import '../data/store.dart';
import '../phone.dart';
import '../theme.dart';
import '../ui/away.dart';
import '../ui/controls.dart';
import '../ui/pick.dart';

/// Sends the document through whatever the person picks.
Future<void> sharePolicy(Policy policy, File file) {
  final name = '${policy.name} ${policy.insurer}'.replaceAll(RegExp(r'[\\/:*?"<>|]'), ' ').trim();
  final ext = file.path.split('.').last;
  final number = policy.number.isEmpty ? '' : ', number ${policy.number}';
  return whileAway(
    () => SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path)],
        fileNameOverrides: ['$name.$ext'],
        text: '${policy.name} with ${policy.insurer}$number, valid until ${formatDay(policy.endsOn)}.',
      ),
    ),
  );
}

class PolicyFileScreen extends StatelessWidget {
  const PolicyFileScreen({super.key, required this.store, required this.id});
  final Store store;
  final int id;

  Future<void> _change(BuildContext context) async {
    final choice = await chooseFile(
      context,
      store,
      note: PickNote.policy(id),
      title: 'Policy file',
      hint: 'The PDF your insurer sent, or a photo of the policy.',
      documents: true,
      remove: 'Remove file',
    );
    if (choice == null) return;
    if (choice.path == null && context.mounted) Navigator.of(context).pop();
    await store.setPolicyFile(id, choice.path);
  }

  Future<void> _share(BuildContext context, Policy policy, File file) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await sharePolicy(policy, file);
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Couldn\'t share the file: $e')));
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) {
      final policy = store.policyById(id);
      final file = policy == null ? null : store.policyFile(policy);
      // removed a moment ago; the screen is on its way out
      if (policy == null || file == null) return const Scaffold();
      return ScreenPage(
        header: ScreenHeader(title: 'Policy file', subtitle: '${policy.name}, ${policy.insurer}'),
        footer: Row(
          children: [
            Expanded(
              flex: 10,
              child: PillButton(label: 'Change', primary: false, onTap: () => _change(context)),
            ),
            const SizedBox(width: 12),
            Expanded(
              flex: 22,
              child: PillButton(label: 'Share', onTap: () => _share(context, policy, file)),
            ),
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 6),
          child: file.path.toLowerCase().endsWith('.pdf')
              ? _Pdf(key: ValueKey(file.path), path: file.path)
              : Semantics(
                  image: true,
                  label: 'Photo of the policy',
                  child: InteractiveViewer(
                    maxScale: 6,
                    child: Center(
                      child: Image.file(
                        file,
                        fit: BoxFit.contain,
                        gaplessPlayback: true,
                        errorBuilder: (_, _, _) => Text('This photo can\'t be opened', style: body(14, color: grey)),
                      ),
                    ),
                  ),
                ),
        ),
      );
    },
  );
}

/// The pages of a PDF, one at a time: swipe between them, pinch to read the small print.
class _Pdf extends StatefulWidget {
  const _Pdf({super.key, required this.path});
  final String path;

  @override
  State<_Pdf> createState() => _PdfState();
}

class _PdfState extends State<_Pdf> {
  final _typed = TextEditingController();
  final _drawn = <int, Future<Uint8List>>{};
  final _zoom = TransformationController();
  String? _password, _problem;
  int? _count;
  int _at = 0;
  bool _zoomed = false;

  @override
  void initState() {
    super.initState();
    _zoom.addListener(() {
      final zoomed = _zoom.value.getMaxScaleOnAxis() > 1.01;
      if (zoomed != _zoomed) setState(() => _zoomed = zoomed);
    });
    _open();
  }

  @override
  void dispose() {
    _typed.dispose();
    _zoom.dispose();
    super.dispose();
  }

  Future<void> _open() async {
    try {
      final count = await pdfPageCount(widget.path, _password);
      if (mounted) {
        setState(() {
          _count = count;
          _problem = null;
        });
      }
    } on PlatformException catch (e) {
      if (mounted) setState(() => _problem = e.code);
    }
  }

  void _unlock() {
    if (_typed.text.isEmpty) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _password = _typed.text;
      _problem = null;
    });
    _open();
  }

  @override
  Widget build(BuildContext context) {
    if (_problem == 'locked') return _locked();
    if (_problem != null) {
      return Center(
        child: Text(
          'This file can\'t be opened here. Share it to try another app.',
          textAlign: TextAlign.center,
          style: body(14, color: grey, height: 1.5),
        ),
      );
    }
    final count = _count;
    if (count == null) return const SizedBox.expand();
    // drawn sharp enough to zoom into
    final width = (MediaQuery.sizeOf(context).width * MediaQuery.devicePixelRatioOf(context) * 1.5).round().clamp(1000, 2400);
    return Column(
      children: [
        Expanded(
          child: PageView.builder(
            itemCount: count,
            // while zoomed in, a drag moves about the page
            physics: _zoomed ? const NeverScrollableScrollPhysics() : null,
            onPageChanged: (i) => setState(() {
              _at = i;
              _zoom.value = Matrix4.identity();
            }),
            itemBuilder: (context, i) => FutureBuilder<Uint8List>(
              future: _drawn[i] ??= pdfPage(widget.path, i, width, _password),
              builder: (context, page) {
                if (page.hasError) {
                  return Center(child: Text('This page can\'t be shown', style: body(14, color: grey)));
                }
                if (!page.hasData) return const SizedBox.expand();
                return Semantics(
                  image: true,
                  label: 'Page ${i + 1} of the policy',
                  child: InteractiveViewer(
                    transformationController: i == _at ? _zoom : null,
                    maxScale: 5,
                    child: Center(child: Image.memory(page.data!, fit: BoxFit.contain, gaplessPlayback: true)),
                  ),
                );
              },
            ),
          ),
        ),
        if (count > 1)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text('Page ${_at + 1} of $count. Swipe for more', style: body(12, color: grey)),
          ),
      ],
    );
  }

  Widget _locked() => Center(
    child: SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Icon(Icons.lock_outline_rounded, size: 28),
          const SizedBox(height: 12),
          Text('This PDF has a password', textAlign: TextAlign.center, style: display(20, weight: 600)),
          const SizedBox(height: 6),
          Text(
            _password == null
                ? 'Your insurer\'s email usually says what it is. It isn\'t saved.'
                : 'That didn\'t open it. Try again, or share it to open in another app.',
            textAlign: TextAlign.center,
            style: body(13, color: grey, height: 1.5),
          ),
          const SizedBox(height: 16),
          Container(
            height: 52,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            alignment: Alignment.center,
            decoration: ShapeDecoration(
              color: panel,
              shape: squircle(rChip, side: line(.24)),
            ),
            child: TextField(
              controller: _typed,
              obscureText: true,
              autocorrect: false,
              enableSuggestions: false,
              style: body(16, weight: FontWeight.w700),
              decoration: InputDecoration.collapsed(
                hintText: 'Password',
                hintStyle: body(16, color: const Color(0xFF7E7E7E)),
              ),
              onSubmitted: (_) => _unlock(),
            ),
          ),
          const SizedBox(height: 10),
          PillButton(label: 'Open', primary: false, onTap: _unlock),
        ],
      ),
    ),
  );
}
