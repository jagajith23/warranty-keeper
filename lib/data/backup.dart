/// The backup file: everything the app keeps, locked with a password.
///
/// Layout, in order:
///   header   'WKBK', version (1 byte), PBKDF2 rounds (4 bytes), salt (16 bytes)
///   pieces   last-piece flag (1 byte), length (4 bytes), ciphertext, tag (16 bytes)
///
/// The pieces hold one stream: the manifest's length (4 bytes), the manifest as JSON,
/// then every file named in it, one after another. Each piece is locked with
/// ChaCha20-Poly1305 and numbered, so pieces can't be swapped, changed or cut off.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:path/path.dart' as p;

/// Why a file could not be opened.
enum BackupFault { notBackup, newer, wrongPassword, damaged }

class BackupProblem implements Exception {
  const BackupProblem(this.fault);
  final BackupFault fault;

  String get message => switch (fault) {
        BackupFault.notBackup => 'That isn\'t a Warranty Keeper backup.',
        BackupFault.newer => 'A newer version of the app made this backup. Update the app first.',
        BackupFault.wrongPassword => 'That password didn\'t open it.',
        BackupFault.damaged => 'This backup is damaged or incomplete, so nothing was changed.',
      };

  @override
  String toString() => message;
}

/// How hard the password is made to guess. About a second on a phone.
const backupRounds = 200000;

const _magic = [0x57, 0x4B, 0x42, 0x4B];
const _version = 1;
const _headerLength = 25;
const _piece = 1 << 18;
const _folders = ['bills', 'policies'];

final _cipher = Chacha20.poly1305Aead();

Future<SecretKey> _key(String password, List<int> salt, int rounds) =>
    Pbkdf2(macAlgorithm: Hmac.sha256(), iterations: rounds, bits: 256)
        .deriveKeyFromPassword(password: password, nonce: salt);

/// A piece's number, as the twelve bytes the cipher wants. A new salt for every
/// backup means a new key, so numbering from nought is safe.
Uint8List _nonce(int n) => Uint8List(12)..buffer.asByteData().setUint64(4, n);

Uint8List _u32(int n) => Uint8List(4)..buffer.asByteData().setUint32(0, n);

/// Writes [manifest] and the files to [out]. [files] maps a name in the backup,
/// such as `bills/1.jpg`, to where the file is now.
Future<void> writeBackup({
  required String out,
  required String password,
  required Map<String, Object?> manifest,
  required Map<String, String> files,
  int rounds = backupRounds,
}) async {
  final random = Random.secure();
  final salt = [for (var i = 0; i < 16; i++) random.nextInt(256)];
  final header = [..._magic, _version, ..._u32(rounds), ...salt];
  final key = await _key(password, salt, rounds);

  final listed = [
    for (final e in files.entries) {'name': e.key, 'bytes': File(e.value).lengthSync()},
  ];
  final head = utf8.encode(jsonEncode({...manifest, 'files': listed}));

  final sink = File(out).openSync(mode: FileMode.write);
  try {
    sink.writeFromSync(header);
    final held = Uint8List(_piece);
    var filled = 0;
    var number = 0;

    Future<void> lock({required bool last}) async {
      final box = await _cipher.encrypt(
        Uint8List.sublistView(held, 0, filled),
        secretKey: key,
        nonce: _nonce(number++),
        aad: [...header, last ? 1 : 0],
      );
      sink.writeByteSync(last ? 1 : 0);
      sink.writeFromSync(_u32(box.cipherText.length));
      sink.writeFromSync(box.cipherText);
      sink.writeFromSync(box.mac.bytes);
      filled = 0;
    }

    Future<void> add(List<int> bytes) async {
      var at = 0;
      while (at < bytes.length) {
        // a full piece is only locked once there is more, so the last one is known
        if (filled == _piece) await lock(last: false);
        final n = min(_piece - filled, bytes.length - at);
        held.setRange(filled, filled + n, bytes, at);
        filled += n;
        at += n;
      }
    }

    await add(_u32(head.length));
    await add(head);
    for (final (i, path) in files.values.indexed) {
      var left = listed[i]['bytes']! as int;
      final source = File(path).openSync();
      try {
        while (left > 0) {
          final bytes = source.readSync(min(_piece, left));
          if (bytes.isEmpty) throw FileSystemException('A file changed while it was being saved', path);
          await add(bytes);
          left -= bytes.length;
        }
      } finally {
        source.closeSync();
      }
    }
    await lock(last: true);
    sink.flushSync();
  } finally {
    sink.closeSync();
  }
}

/// Opens the backup at [path], puts its files under [into] and gives back the manifest.
/// Throws a [BackupProblem] if it can't, and then nothing in [into] should be used.
Future<Map<String, Object?>> readBackup({
  required String path,
  required String password,
  required String into,
}) async {
  final source = File(path).openSync();
  final reader = _Unpacker(into);
  try {
    final header = source.readSync(_headerLength);
    if (header.length < _headerLength || !_same(header.sublist(0, 4), _magic)) {
      throw const BackupProblem(BackupFault.notBackup);
    }
    if (header[4] != _version) throw const BackupProblem(BackupFault.newer);
    final rounds = ByteData.sublistView(header, 5, 9).getUint32(0);
    // a made-up number here must not keep the phone busy for hours
    if (rounds < 1 || rounds > 2000000) throw const BackupProblem(BackupFault.damaged);
    final key = await _key(password, header.sublist(9), rounds);

    var number = 0;
    var last = false;
    while (!last) {
      final start = source.readSync(5);
      if (start.length < 5 || start[0] > 1) throw const BackupProblem(BackupFault.damaged);
      last = start[0] == 1;
      final length = ByteData.sublistView(start, 1).getUint32(0);
      if (length > _piece) throw const BackupProblem(BackupFault.damaged);
      final text = source.readSync(length);
      final mac = source.readSync(16);
      if (text.length < length || mac.length < 16) throw const BackupProblem(BackupFault.damaged);
      final List<int> clear;
      try {
        clear = await _cipher.decrypt(
          SecretBox(text, nonce: _nonce(number), mac: Mac(mac)),
          secretKey: key,
          aad: [...header, last ? 1 : 0],
        );
      } on SecretBoxAuthenticationError {
        // if even the first piece won't open, it is nearly always the password
        throw BackupProblem(number == 0 ? BackupFault.wrongPassword : BackupFault.damaged);
      }
      number++;
      reader.add(clear);
    }
    if (source.readSync(1).isNotEmpty) throw const BackupProblem(BackupFault.damaged);
    return reader.finish();
  } finally {
    reader.close();
    source.closeSync();
  }
}

bool _same(List<int> a, List<int> b) {
  for (var i = 0; i < b.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// Takes the opened stream apart as it arrives.
class _Unpacker {
  _Unpacker(this.into);
  final String into;

  final _pending = BytesBuilder();
  Map<String, Object?>? _manifest;
  int? _headLength;
  List<(String, int)> _files = const [];
  int _file = 0;
  int _left = 0;
  RandomAccessFile? _out;

  void add(List<int> bytes) {
    var data = bytes is Uint8List ? bytes : Uint8List.fromList(bytes);
    if (_manifest == null) {
      _pending.add(data);
      if (_headLength == null) {
        if (_pending.length < 4) return;
        _headLength = ByteData.sublistView(_pending.toBytes(), 0, 4).getUint32(0);
        if (_headLength! > 64 << 20) throw const BackupProblem(BackupFault.damaged);
      }
      if (_pending.length < 4 + _headLength!) return;
      final all = _pending.takeBytes();
      _readManifest(Uint8List.sublistView(all, 4, 4 + _headLength!));
      data = Uint8List.sublistView(all, 4 + _headLength!);
      _next();
    }
    var at = 0;
    while (at < data.length) {
      if (_out == null) throw const BackupProblem(BackupFault.damaged);
      final n = min(_left, data.length - at);
      _out!.writeFromSync(data, at, at + n);
      at += n;
      _left -= n;
      if (_left == 0) _next();
    }
  }

  void _readManifest(Uint8List bytes) {
    try {
      final manifest = jsonDecode(utf8.decode(bytes)) as Map<String, Object?>;
      _files = [
        for (final f in (manifest['files']! as List).cast<Map<String, Object?>>())
          (_checked(f['name']! as String), f['bytes']! as int),
      ];
      _manifest = manifest;
    } on BackupProblem {
      rethrow;
    } catch (_) {
      throw const BackupProblem(BackupFault.damaged);
    }
  }

  /// Only a plain file in one of the two folders may be written, whatever the file says.
  String _checked(String name) {
    final parts = name.split('/');
    if (parts.length != 2 ||
        !_folders.contains(parts[0]) ||
        parts[1].isEmpty ||
        parts[1] == '.' ||
        parts[1] == '..' ||
        parts[1].contains('\\')) {
      throw const BackupProblem(BackupFault.damaged);
    }
    return name;
  }

  /// Opens the next file that has something in it, making any empty ones on the way.
  void _next() {
    _out?.closeSync();
    _out = null;
    while (_file < _files.length) {
      final (name, size) = _files[_file++];
      if (size < 0) throw const BackupProblem(BackupFault.damaged);
      final target = File(p.join(into, name))..parent.createSync(recursive: true);
      final out = target.openSync(mode: FileMode.write);
      if (size == 0) {
        out.closeSync();
        continue;
      }
      _out = out;
      _left = size;
      return;
    }
  }

  Map<String, Object?> finish() {
    if (_manifest == null || _out != null || _file < _files.length) throw const BackupProblem(BackupFault.damaged);
    return _manifest!;
  }

  void close() {
    _out?.closeSync();
    _out = null;
  }
}
