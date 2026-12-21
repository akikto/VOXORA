import 'package:flutter/services.dart';

/// The few things only the phone itself can do for a call. The Android side is
/// MainActivity.kt, Ringer.kt and CallService.kt.
abstract interface class Phone {
  /// The person's own ringtone, over and over. Silent when the phone is silent.
  Future<void> startRinging();

  Future<void> stopRinging();

  /// Keeps the app and its microphone working with the screen off. Android
  /// shows [title] and [text] in a notification for as long as it lasts.
  Future<void> callStarted({required String title, required String text});

  Future<void> callEnded();

  /// Asks once, in one go, for what a call needs: the microphone and, on
  /// Android 12 and later, Bluetooth earbuds. Asked before any call, because
  /// Android drops a second question that comes while one is open, and the
  /// first call would then have no microphone.
  Future<void> askForCallPermissions();
}

class AndroidPhone implements Phone {
  const AndroidPhone();

  static const _channel = MethodChannel('voxora/phone');

  /// A phone that refuses must never stop a call.
  Future<void> _tell(String method, [Map<String, String>? arguments]) async {
    try {
      await _channel.invokeMethod<void>(method, arguments);
    } on PlatformException {
      // The call goes on without it.
    } on MissingPluginException {
      // Not Android.
    }
  }

  @override
  Future<void> startRinging() => _tell('startRinging');

  @override
  Future<void> stopRinging() => _tell('stopRinging');

  @override
  Future<void> callStarted({required String title, required String text}) =>
      _tell('callStarted', {'title': title, 'text': text});

  @override
  Future<void> callEnded() => _tell('callEnded');

  @override
  Future<void> askForCallPermissions() => _tell('askForCallPermissions');
}
