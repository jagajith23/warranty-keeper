/// Choosing a photo or a file. Android may close the app while the camera is open, so what
/// the choice was for is written down first and taken up again on the next start.
library;

import 'dart:convert';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../data/store.dart';
import '../theme.dart';
import 'away.dart';
import 'controls.dart';

/// The phone's camera or gallery. Gives the path of the picture, or null if none was picked.
Future<String?> Function(bool camera) pickPhoto = (camera) async {
  final picked = await ImagePicker().pickImage(
    source: camera ? ImageSource.camera : ImageSource.gallery,
    // small print stays readable; the file stays small
    maxWidth: 2400,
    maxHeight: 2400,
    imageQuality: 88,
  );
  return picked?.path;
};

/// The phone's file browser, for a PDF or a picture saved as a file.
Future<String?> Function() pickDocument = () async {
  final file = await openFile(acceptedTypeGroups: const [
    XTypeGroup(label: 'PDF or picture', mimeTypes: ['application/pdf', 'image/*']),
  ]);
  return file?.path;
};

/// The photo Android held on to when it closed the app, if there is one.
Future<String?> Function() lostPhoto = () async => (await ImagePicker().retrieveLostData()).file?.path;

/// What a choice is being made for.
class PickNote {
  /// The bill of a saved item.
  const PickNote.item(int this.id)
      : target = 'item',
        draft = null;

  /// The document of a saved policy.
  const PickNote.policy(int this.id)
      : target = 'policy',
        draft = null;

  /// The item form, with what has been typed into it.
  const PickNote.itemForm(Map<String, Object?> this.draft)
      : target = 'item_form',
        id = null;

  const PickNote.policyForm(Map<String, Object?> this.draft)
      : target = 'policy_form',
        id = null;

  const PickNote._(this.target, this.id, this.draft);

  final String target;
  final int? id;
  final Map<String, Object?>? draft;

  String encode(DateTime at) => jsonEncode({'target': target, 'id': id, 'draft': draft, 'at': at.toIso8601String()});

  static ({PickNote note, DateTime at})? decode(String text) {
    try {
      final map = jsonDecode(text) as Map<String, Object?>;
      return (
        note: PickNote._(map['target']! as String, map['id'] as int?, map['draft'] as Map<String, Object?>?),
        at: DateTime.parse(map['at']! as String),
      );
    } catch (_) {
      return null;
    }
  }
}

const _pending = 'pending_pick';

/// Runs [pick] with a note of what it is for kept until it comes back.
Future<String?> _noting(Store store, PickNote note, Future<String?> Function() pick) async {
  await store.setSetting(_pending, note.encode(store.now));
  try {
    return await whileAway(pick);
  } finally {
    await store.setSetting(_pending, '');
  }
}

/// What was being chosen when the app was closed, with the photo if Android kept it.
/// Null when nothing was interrupted, or it was too long ago to be worth taking up.
Future<({PickNote note, String? path})?> recoverPick(Store store) async {
  final text = await store.setting(_pending);
  if (text == null || text.isEmpty) return null;
  await store.setSetting(_pending, '');
  final found = PickNote.decode(text);
  if (found == null || store.now.difference(found.at) > const Duration(hours: 1)) return null;
  String? path;
  try {
    path = await lostPhoto();
  } catch (_) {
    // nothing was kept
  }
  return (note: found.note, path: path);
}

/// What was chosen on the sheet: a new file's path, or to remove the one there is.
class FileChoice {
  const FileChoice.file(String this.path);
  const FileChoice.remove() : path = null;
  final String? path;
}

/// Asks where the photo or file should come from. Null means nothing changes.
Future<FileChoice?> chooseFile(
  BuildContext context,
  Store store, {
  required PickNote note,
  required String title,
  required String hint,
  bool documents = false,
  String? remove,
}) async {
  FocusScope.of(context).unfocus();
  final messenger = ScaffoldMessenger.of(context);
  final answer = await showChoiceSheet(context, title: title, hint: hint, choices: [
    ('camera', 'Take a photo'),
    ('gallery', 'Choose from gallery'),
    if (documents) ('file', 'Choose a PDF or file'),
    if (remove != null) ('remove', remove),
  ]);
  if (answer == null) return null;
  if (answer == 'remove') return const FileChoice.remove();
  try {
    final path = await _noting(store, note, () => answer == 'file' ? pickDocument() : pickPhoto(answer == 'camera'));
    return path == null ? null : FileChoice.file(path);
  } on PlatformException catch (e) {
    messenger.showSnackBar(SnackBar(content: Text('Couldn\'t get the ${answer == 'file' ? 'file' : 'photo'}: ${e.message ?? e.code}')));
    return null;
  }
}

/// A sheet from the foot of the screen with a few big buttons; the first one is the usual choice.
Future<String?> showChoiceSheet(
  BuildContext context, {
  required String title,
  String? hint,
  required List<(String, String)> choices,
}) =>
    showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: black,
      barrierColor: const Color(0xB3000000),
      shape: RoundedSuperellipseBorder(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(rSheet)),
        side: BorderSide(color: line(.24)),
      ),
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 22, 24, 16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(title, style: display(22, weight: 600)),
            if (hint != null) ...[
              const SizedBox(height: 4),
              Text(hint, style: body(13, color: grey, height: 1.5)),
            ],
            const SizedBox(height: 16),
            for (final (n, (value, label)) in choices.indexed) ...[
              if (n > 0) const SizedBox(height: 8),
              PillButton(label: label, primary: n == 0, onTap: () => Navigator.of(context).pop(value)),
            ],
          ]),
        ),
      ),
    );
