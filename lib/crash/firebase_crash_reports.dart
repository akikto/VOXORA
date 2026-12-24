import 'dart:ui';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';

import 'crash_reports.dart';

/// Crash reports through Firebase Crashlytics. A report holds the phone model,
/// the Android version and where in the code the app broke. The app never
/// adds names, calls, numbers or anything else about a person to it.
class FirebaseCrashReports implements CrashReports {
  FirebaseCrashReports._(this._crashlytics);

  final FirebaseCrashlytics _crashlytics;

  /// Call after Firebase has started (FirebasePush.start does that). Null when
  /// it has not, for example in a build without the Firebase settings.
  static FirebaseCrashReports? start() {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return null;
    if (Firebase.apps.isEmpty) return null;
    try {
      final crashlytics = FirebaseCrashlytics.instance;
      FlutterError.onError = crashlytics.recordFlutterFatalError;
      PlatformDispatcher.instance.onError = (error, stack) {
        crashlytics.recordError(error, stack, fatal: true);
        return true;
      };
      return FirebaseCrashReports._(crashlytics);
    } catch (_) {
      return null;
    }
  }

  @override
  bool get enabled => _crashlytics.isCrashlyticsCollectionEnabled;

  @override
  Future<void> setEnabled(bool on) =>
      _crashlytics.setCrashlyticsCollectionEnabled(on);

  @override
  Future<void> sendTestReport() async {
    if (!enabled) return;
    await _crashlytics.recordError(
      StateError('VOXORA test crash report'),
      StackTrace.current,
      reason: 'Test report sent by hand from Settings',
      fatal: false,
    );
    await _crashlytics.sendUnsentReports();
  }
}
