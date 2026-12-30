/// Making a backup of the store, and bringing one back.
library;

import 'dart:io';
import 'dart:isolate';

import 'package:path/path.dart' as p;

import 'backup.dart';
import 'store.dart';

const _app = 'warranty_keeper';
const _format = 1;

/// Fewer in tests, so that they don't wait.
int rounds = backupRounds;

String backupName(DateTime day) =>
    'warranty-keeper-${day.year}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}.wkbackup';

/// Writes a locked copy of everything to a temporary file and gives it back.
Future<File> makeBackup(Store store, String password) async {
  final (:tables, :files) = await store.snapshot();
  final dir = await Directory.systemTemp.createTemp('backup');
  final out = p.join(dir.path, backupName(store.today));
  await _write(
    out,
    password,
    {'app': _app, 'format': _format, 'schema': Store.schema, 'made': store.now.toIso8601String(), 'tables': tables},
    files,
    rounds,
  );
  return File(out);
}

/// A backup that has been unlocked and unpacked, and not yet used.
class Opened {
  Opened._(this.made, this.items, this.policies, this.files, this._tables);

  final DateTime made;
  final int items, policies, files;
  final Map<String, Object?> _tables;
}

/// Unlocks the backup at [path]. Nothing in the app changes until [useBackup].
Future<Opened> openBackup(Store store, String path, String password) async {
  final staging = store.staging;
  await dropBackup(store);
  await staging.create(recursive: true);
  try {
    final manifest = await _read(path, password, staging.path);
    if (manifest['app'] != _app) throw const BackupProblem(BackupFault.notBackup);
    final format = manifest['format'], schema = manifest['schema'];
    if (format is! int || schema is! int) throw const BackupProblem(BackupFault.damaged);
    if (format > _format || schema > Store.schema) throw const BackupProblem(BackupFault.newer);
    final tables = manifest['tables'], made = DateTime.tryParse('${manifest['made']}');
    if (tables is! Map<String, Object?> || made == null) throw const BackupProblem(BackupFault.damaged);
    return Opened._(
      made,
      (tables['items'] as List? ?? const []).length,
      (tables['policies'] as List? ?? const []).length,
      (manifest['files'] as List? ?? const []).length,
      tables,
    );
  } catch (_) {
    await dropBackup(store);
    rethrow;
  }
}

/// Puts an opened backup in place of what the app holds now.
Future<void> useBackup(Store store, Opened opened) async {
  try {
    await store.restore(opened._tables, store.staging);
  } finally {
    await dropBackup(store);
  }
}

/// Throws away what was unpacked.
Future<void> dropBackup(Store store) async {
  if (await store.staging.exists()) await store.staging.delete(recursive: true);
}

// Apart from the screen's thread. These take only plain values, which can be handed over.

Future<void> _write(String out, String password, Map<String, Object?> manifest, Map<String, String> files, int rounds) =>
    Isolate.run(() => writeBackup(out: out, password: password, manifest: manifest, files: files, rounds: rounds));

Future<Map<String, Object?>> _read(String path, String password, String into) =>
    Isolate.run(() => readBackup(path: path, password: password, into: into));
