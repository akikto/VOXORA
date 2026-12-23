import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app.dart';
import 'call/call_audio.dart';
import 'call/webrtc_audio.dart';
import 'crash/crash_reports.dart';
import 'crash/firebase_crash_reports.dart';
import 'data/backend.dart';
import 'data/supabase_backend.dart';
import 'phone/phone.dart';
import 'push/firebase_push.dart';
import 'push/push_service.dart';
import 'state/providers.dart';
import 'widgets/app_navigator.dart';
import 'widgets/turnstile_check.dart';

// Given at build time, for example:
//   flutter run --dart-define=SUPABASE_URL=https://xxxx.supabase.co \
//               --dart-define=SUPABASE_ANON_KEY=eyJ...
// The anon key is meant to be public. Never put the service_role key here.
// Without both values the app runs as an offline preview with sample data.
const _supabaseUrl = String.fromEnvironment('SUPABASE_URL');
const _supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

// Cloudflare Turnstile, the check that a person is making an account. The
// site key is public. Without it the app asks for no check, so CAPTCHA
// protection in Supabase must stay off for such a build. The host must be in
// the widget's hostname list in Cloudflare; nothing is served from it.
const _turnstileSiteKey = String.fromEnvironment('TURNSTILE_SITE_KEY');
const _turnstileHost = String.fromEnvironment(
  'TURNSTILE_HOST',
  defaultValue: 'akikto.github.io',
);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    final text = await rootBundle.loadString('assets/fonts/OFL.txt');
    yield LicenseEntryWithLineBreaks(const ['Anek Bangla'], text);
    final hindi = await rootBundle.loadString(
      'assets/fonts/OFL-Devanagari.txt',
    );
    yield LicenseEntryWithLineBreaks(const ['Anek Devanagari'], hindi);
  });
  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);

  Backend backend = const DemoBackend();
  PushService? push;
  CallAudioFactory? audio;
  CrashReports? crash;
  if (_supabaseUrl.isNotEmpty && _supabaseAnonKey.isNotEmpty) {
    await Supabase.initialize(
      url: _supabaseUrl,
      publishableKey: _supabaseAnonKey,
    );
    backend = SupabaseBackend(
      Supabase.instance.client,
      humanCheck: _turnstileSiteKey.isEmpty
          ? null
          : TurnstileCheck(
              siteKey: _turnstileSiteKey,
              host: _turnstileHost,
              navigator: appNavigatorKey,
            ),
    );
    audio = WebRtcCallAudio.new;
    push = await FirebasePush.start();
    crash = FirebaseCrashReports.start();
  }

  runApp(
    ProviderScope(
      overrides: [
        backendProvider.overrideWithValue(backend),
        pushProvider.overrideWithValue(push),
        callAudioProvider.overrideWithValue(audio),
        crashReportsProvider.overrideWithValue(crash),
        phoneProvider.overrideWithValue(const AndroidPhone()),
      ],
      child: const VoxoraApp(),
    ),
  );
}
