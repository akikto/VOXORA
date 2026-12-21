import 'package:flutter/services.dart';

import 'call_audio.dart';

const _channel = MethodChannel('voxora/phone');

/// Asks Android itself to send the call's sound to [output]. Bluetooth and
/// headphones only undo an earlier choice, so that flutter_webrtc can pick
/// them. The Android side is SoundRoute.kt.
Future<void> routeSound(SoundOutput output) async {
  try {
    await _channel.invokeMethod<void>('routeSound', {
      'to': switch (output) {
        SoundOutput.speaker => 'speaker',
        SoundOutput.phone => 'phone',
        SoundOutput.bluetooth || SoundOutput.headset => 'auto',
      },
    });
  } on PlatformException {
    // The sound stays where it is. The call goes on.
  } on MissingPluginException {
    // Not Android.
  }
}
