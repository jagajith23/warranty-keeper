/// The camera, the file browser and the share sheet cover the app while it is still being
/// used. Anything run through here isn't counted as leaving, so the lock stays open.
library;

int _open = 0;

/// Whether a screen of the phone's, opened by the app, is in front.
bool get onOwnScreen => _open > 0;

Future<T> whileAway<T>(Future<T> Function() job) async {
  _open++;
  try {
    return await job();
  } finally {
    _open--;
  }
}
