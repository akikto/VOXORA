import 'dart:async';

import '../state/app_state.dart';
import 'phone.dart';

/// Watches the app's state and tells the phone only when something changes:
/// ring while a call is coming in, stay awake while a call has the microphone.
class PhoneKeeper {
  PhoneKeeper({required this.state, required this.phone, required this.words});

  final AppState state;
  final Phone phone;

  /// Title and text of the notification, in the language of the app.
  final (String title, String text) Function() words;

  bool _ringing = false;
  bool _talking = false;

  void update() {
    final ringing = state.isRinging;
    if (ringing != _ringing) {
      _ringing = ringing;
      unawaited(ringing ? phone.startRinging() : phone.stopRinging());
    }
    // Android allows this only once the microphone may be used.
    final talking = state.inCall && state.microphoneOpen;
    if (talking != _talking) {
      _talking = talking;
      if (talking) {
        final (title, text) = words();
        unawaited(phone.callStarted(title: title, text: text));
      } else {
        unawaited(phone.callEnded());
      }
    }
  }
}
