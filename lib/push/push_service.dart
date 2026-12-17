/// Wakes the phone when a call comes in while the app is closed.
abstract interface class PushService {
  /// Called when a message arrives or is tapped. The message itself says only
  /// that there is a call; who it is comes from the server afterwards.
  set onIncoming(void Function() callback);

  /// Asks for permission to show notifications, once, and returns this phone's
  /// push address. Null when the person said no or push is not available.
  Future<String?> askForToken();
}
