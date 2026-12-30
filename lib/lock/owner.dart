/// Asking the phone whether this is its owner: fingerprint, face, or the PIN and pattern.
library;

import 'package:local_auth/local_auth.dart';

enum Proof { yes, no, noScreenLock }

/// Whether the phone has anything to ask for.
Future<bool> Function() canLock = () => LocalAuthentication().isDeviceSupported();

Future<Proof> Function(String reason) askOwner = (reason) async {
  try {
    final ok = await LocalAuthentication().authenticate(localizedReason: reason, persistAcrossBackgrounding: true);
    return ok ? Proof.yes : Proof.no;
  } on LocalAuthException catch (e) {
    return e.code == LocalAuthExceptionCode.noCredentialsSet ? Proof.noScreenLock : Proof.no;
  }
};
