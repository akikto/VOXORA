import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import 'push_service.dart';

/// Push through Firebase Cloud Messaging. Firebase is used for nothing else:
/// no analytics, no accounts, no data.
///
/// Android shows the notification by itself while the app is closed, on the
/// "incoming_calls" channel made in MainActivity.kt. While the app is open
/// nothing is shown; the app only looks at the server sooner.
class FirebasePush implements PushService {
  FirebasePush._();

  /// Null when the build has no Firebase settings (see README). The app then
  /// works as before, but rings only while it is open.
  static Future<FirebasePush?> start() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return null;
    try {
      await Firebase.initializeApp();
    } catch (_) {
      return null;
    }
    final push = FirebasePush._();
    FirebaseMessaging.onMessage.listen((_) => push._arrived());
    FirebaseMessaging.onMessageOpenedApp.listen((_) => push._arrived());
    return push;
  }

  void Function()? _onIncoming;

  @override
  set onIncoming(void Function() callback) => _onIncoming = callback;

  void _arrived() => _onIncoming?.call();

  @override
  Future<String?> askForToken() async {
    try {
      final answer = await FirebaseMessaging.instance.requestPermission();
      if (answer.authorizationStatus == AuthorizationStatus.denied) return null;
      // The newer register() needs an opt-in in the manifest and a different
      // address format on the server. The token still works everywhere.
      // ignore: deprecated_member_use
      return await FirebaseMessaging.instance.getToken();
    } catch (_) {
      // For example a phone without Google Play services.
      return null;
    }
  }
}
