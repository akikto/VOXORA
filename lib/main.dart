import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app.dart';
import 'call/call_audio.dart';
import 'call/webrtc_audio.dart';
import 'data/backend.dart';
import 'data/supabase_backend.dart';
import 'phone/phone.dart';
import 'push/firebase_push.dart';
import 'push/push_service.dart';
import 'state/providers.dart';

// Given at build time, for example:
//   flutter run --dart-define=SUPABASE_URL=https://xxxx.supabase.co \
//               --dart-define=SUPABASE_ANON_KEY=eyJ...
// The anon key is meant to be public. Never put the service_role key here.
// Without both values the app runs as an offline preview with sample data.
const _supabaseUrl = String.fromEnvironment('SUPABASE_URL');
const _supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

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
  if (_supabaseUrl.isNotEmpty && _supabaseAnonKey.isNotEmpty) {
    await Supabase.initialize(
      url: _supabaseUrl,
      publishableKey: _supabaseAnonKey,
    );
    backend = SupabaseBackend(Supabase.instance.client);
    audio = WebRtcCallAudio.new;
    push = await FirebasePush.start();
  }

  runApp(
    ProviderScope(
      overrides: [
        backendProvider.overrideWithValue(backend),
        pushProvider.overrideWithValue(push),
        callAudioProvider.overrideWithValue(audio),
        phoneProvider.overrideWithValue(const AndroidPhone()),
      ],
      child: const VoxoraApp(),
    ),
  );
}
