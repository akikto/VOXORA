import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:material_ui/material_ui.dart';

import '../call/call_audio.dart';
import '../crash/crash_reports.dart';
import '../data/backend.dart';
import '../l10n/l10n.dart';
import '../models.dart';
import '../phone/phone.dart';
import '../phone/phone_keeper.dart';
import '../push/push_service.dart';
import 'app_state.dart';

/// The server the app talks to. main.dart replaces this with the real server
/// when it has been given an address; otherwise the offline preview is used.
final backendProvider = Provider<Backend>((ref) => const DemoBackend());

/// Wakes the phone for incoming calls. Null when push is not set up, as in the
/// offline preview and the tests.
final pushProvider = Provider<PushService?>((ref) => null);

/// Makes the sound for one call. Null in the offline preview and the tests.
final callAudioProvider = Provider<CallAudioFactory?>((ref) => null);

/// Sends crash reports. Null without Firebase, in the preview and the tests.
final crashReportsProvider = Provider<CrashReports?>((ref) => null);

/// Rings and keeps a call awake. Null in the tests.
final phoneProvider = Provider<Phone?>((ref) => null);

/// The app's state. It will be split into smaller providers when each
/// part gets its own server endpoint.
final appStateProvider = ChangeNotifierProvider<AppState>((ref) {
  final state = AppState(
    backend: ref.watch(backendProvider),
    audioFactory: ref.watch(callAudioProvider),
  );
  state.onLanguageRestored = (language) =>
      ref.read(appLanguageProvider.notifier).restore(language);
  final push = ref.watch(pushProvider);
  if (push != null) {
    state.pushToken = push.askForToken;
    push.onIncoming = state.wake;
  }
  final phone = ref.watch(phoneProvider);
  if (phone != null) {
    final keeper = PhoneKeeper(
      state: state,
      phone: phone,
      words: () {
        final l10n = lookupAppLocalizations(
          ref.read(appLanguageProvider).locale,
        );
        return (l10n.callOngoing, l10n.callOngoingHint);
      },
    );
    state.addListener(keeper.update);
  }
  unawaited(state.start());
  return state;
});

/// Language of the app. Changing it redraws every screen without a restart.
final appLanguageProvider =
    NotifierProvider<AppLanguageController, AppLanguage>(
      AppLanguageController.new,
    );

class AppLanguageController extends Notifier<AppLanguage> {
  @override
  AppLanguage build() =>
      AppLanguage.fromLocale(WidgetsBinding.instance.platformDispatcher.locale);

  /// The person's choice. With a real server it is saved there as well.
  void choose(AppLanguage language) {
    state = language;
    if (ref.read(backendProvider).isRemote) {
      ref.read(appStateProvider).saveAppLanguage(language);
    }
  }

  /// Shows the language the server has saved, without saving it again.
  void restore(AppLanguage language) => state = language;
}
