/// The photo of a bill: taking it, showing it, and sending it with a claim.
library;

import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../data/expiry.dart';
import '../data/models.dart';
import '../data/store.dart';
import '../theme.dart';
import 'away.dart';
import 'controls.dart';
import 'pick.dart';

/// Asks for a bill photo. Null means nothing changes.
Future<FileChoice?> chooseBill(BuildContext context, Store store, {required PickNote note, bool canRemove = false}) => chooseFile(
      context,
      store,
      note: note,
      title: 'Bill photo',
      hint: 'Lay it flat in good light, with the date and total in view.',
      remove: canRemove ? 'Remove photo' : null,
    );

/// A small picture of the bill.
class BillThumb extends StatelessWidget {
  const BillThumb(this.file, {super.key, this.size = 56});
  final File file;
  final double size;

  @override
  Widget build(BuildContext context) => ClipRSuperellipse(
        borderRadius: BorderRadius.circular(rField),
        child: Image.file(
          file,
          width: size,
          height: size,
          fit: BoxFit.cover,
          cacheWidth: (size * 3).round(),
          gaplessPlayback: true,
          errorBuilder: (_, _, _) => Container(
            width: size,
            height: size,
            color: panel,
            child: const Icon(Icons.receipt_long_outlined, size: 20, color: grey),
          ),
        ),
      );
}

/// Sends the photo through whatever the person picks: mail, a chat, a printer.
Future<void> shareBill(Item item, File file) {
  final name = item.name.replaceAll(RegExp(r'[\\/:*?"<>|]'), ' ').trim();
  final ext = file.path.split('.').last;
  final shop = item.shop.isEmpty ? '' : ' from ${item.shop}';
  return whileAway(() => SharePlus.instance.share(ShareParams(
        files: [XFile(file.path)],
        fileNameOverrides: ['$name bill.$ext'],
        text: 'Bill for ${item.name}, bought ${formatDay(item.boughtOn)}$shop.',
      )));
}

/// The bill, full screen: pinch to read the small print.
class BillScreen extends StatelessWidget {
  const BillScreen({super.key, required this.store, required this.id});
  final Store store;
  final int id;

  Future<void> _change(BuildContext context) async {
    final choice = await chooseBill(context, store, note: PickNote.item(id), canRemove: true);
    if (choice == null) return;
    if (choice.path == null && context.mounted) Navigator.of(context).pop();
    await store.setBill(id, choice.path);
  }

  Future<void> _share(BuildContext context, Item item, File file) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await shareBill(item, file);
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Couldn\'t share the bill: $e')));
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final item = store.byId(id);
          final file = item == null ? null : store.billFile(item);
          // removed a moment ago; the screen is on its way out
          if (item == null || file == null) return const Scaffold();
          return ScreenPage(
            header: ScreenHeader(title: 'Bill', subtitle: item.name),
            footer: Row(children: [
              Expanded(flex: 10, child: PillButton(label: 'Change', primary: false, onTap: () => _change(context))),
              const SizedBox(width: 12),
              Expanded(flex: 22, child: PillButton(label: 'Share', onTap: () => _share(context, item, file))),
            ]),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 6),
              child: Semantics(
                image: true,
                label: 'Photo of the bill',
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
