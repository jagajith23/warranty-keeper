import 'package:flutter/services.dart';

/// The click of the dial. Android plays it (see MainActivity), so it needs no plugin.
/// It follows the phone: nothing is heard on silent or vibrate.
const tickChannel = MethodChannel('warranty_keeper/tick');

Future<void> playTick() async {
  try {
    await tickChannel.invokeMethod<void>('play');
  } on MissingPluginException {
    // no sound outside Android, such as in tests
  } on PlatformException {
    // a tick is never worth an error
  }
}
