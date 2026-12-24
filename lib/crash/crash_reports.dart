/// Sends a short report when the app crashes, so problems on phones we never
/// see can be found. Null when the build has no Firebase settings, in the
/// offline preview and in the tests.
abstract interface class CrashReports {
  /// Whether reports are sent. The choice is kept on the phone.
  bool get enabled;

  Future<void> setEnabled(bool on);

  /// Sends one report that is marked as a test, without closing the app, so
  /// the owner can see that reports reach Firebase. Sends nothing when
  /// reports are turned off.
  Future<void> sendTestReport();
}
