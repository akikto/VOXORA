import 'package:flutter_test/flutter_test.dart';
import 'package:voxora/call/call_audio.dart';
import 'package:voxora/call/call_session.dart';
import 'package:voxora/data/backend.dart';
import 'package:voxora/data/calling.dart';
import 'package:voxora/data/matching.dart';
import 'package:voxora/models.dart';
import 'package:voxora/phone/phone.dart';
import 'package:voxora/phone/phone_keeper.dart';
import 'package:voxora/state/app_state.dart';

import 'backend_test.dart' show FakeBackend;
import 'matching_test.dart' show heart, mira, pass;
import 'voice_test.dart' show FakeAudio, FakeVoiceServer;

// Ringing, staying awake during a call, and finding the way back to the other
// phone after a change of network.

class FakePhone implements Phone {
  final log = <String>[];

  @override
  Future<void> startRinging() async => log.add('ring');

  @override
  Future<void> stopRinging() async => log.add('quiet');

  @override
  Future<void> callStarted({required String title, required String text}) async =>
      log.add('call: $title');

  @override
  Future<void> callEnded() async => log.add('over');

  @override
  Future<void> askForBluetooth() async => bluetoothAsked++;
  int bluetoothAsked = 0;
}

LiveCall talking() => LiveCall(
  id: 'c1',
  peer: mira,
  subject: heart,
  seconds: 0,
  isCaller: true,
);

Future<(AppState, FakeVoiceServer, FakeAudio, FakePhone)> open() async {
  final server = FakeVoiceServer();
  final audio = FakeAudio();
  final phone = FakePhone();
  final state = AppState(
    backend: FakeBackend(
      saved: const AccountSnapshot(name: 'নদী', balancePaise: 10000),
      matching: server,
    ),
    audioFactory: () => audio,
  );
  final keeper = PhoneKeeper(
    state: state,
    phone: phone,
    words: () => ('Call', 'Tap'),
  );
  state.addListener(keeper.update);
  await state.start();
  await pumpEventQueue();
  return (state, server, audio, phone);
}

void main() {
  group('the phone', () {
    test('rings in the offline preview until the call is declined', () {
      final phone = FakePhone();
      final state = AppState()
        ..setName('নদী')
        ..toggleAdult()
        ..toggleTerms()
        ..finishSetup();
      final keeper = PhoneKeeper(
        state: state,
        phone: phone,
        words: () => ('', ''),
      );
      state
        ..addListener(keeper.update)
        ..waitForAdviceCalls();
      for (var i = 0; i < 60 && state.screen != AppScreen.incoming; i++) {
        state.tick();
      }
      expect(state.screen, AppScreen.incoming);
      state.tick();
      expect(phone.log, ['ring'], reason: 'asked once, not every second');
      expect(phone.bluetoothAsked, 1, reason: 'asked when calls were wanted');

      // Hidden: the notification takes over. Back again: the app rings.
      state
        ..setForeground(false)
        ..setForeground(true);
      expect(phone.log, ['ring', 'quiet', 'ring']);
      state.decline();
      expect(phone.log.last, 'quiet');
    });

    test('stays awake while the call has the microphone', () async {
      final (state, server, _, phone) = await open();
      expect(phone.bluetoothAsked, 0, reason: 'not before anything is done');
      state.findByMood();
      expect(phone.log, isEmpty);
      expect(phone.bluetoothAsked, 1, reason: 'asked before the first call');
      server.now = LiveState(call: talking());
      await pumpEventQueue();
      expect(state.screen, AppScreen.call);
      expect(phone.log, ['call: Call']);
      await pass(state, 5);
      expect(phone.log, hasLength(1));
      state.endCall();
      await pumpEventQueue();
      expect(phone.log, ['call: Call', 'over']);
      expect(state.microphoneOpen, isFalse);
      expect(phone.bluetoothAsked, 1, reason: 'asked only once');
    });
  });

  group('after the network changed', () {
    late FakeVoiceServer line;
    late FakeAudio audio;

    Future<CallSession> started({bool caller = true}) async {
      line = FakeVoiceServer();
      audio = FakeAudio();
      final session = CallSession(
        callId: 'c1',
        isCaller: caller,
        line: line,
        audio: audio,
      );
      await session.start();
      await pumpEventQueue();
      return session;
    }

    Future<void> seconds(CallSession session, int count) async {
      for (var i = 0; i < count; i++) {
        await session.tick();
        await pumpEventQueue();
      }
    }

    test('the caller looks for a new way, again and again', () async {
      final session = await started();
      audio.hear(MediaState.connected);
      await seconds(session, 5);
      expect(audio.restarts, 0);

      audio.hear(MediaState.reconnecting);
      await seconds(session, 1);
      expect(audio.restarts, 0, reason: 'it may come back by itself');
      await seconds(session, 1);
      expect(audio.restarts, 1);
      await seconds(session, 5);
      expect(audio.restarts, 1);
      await seconds(session, 1);
      expect(audio.restarts, 2);

      audio.hear(MediaState.connected);
      await seconds(session, 10);
      expect(audio.restarts, 2);
    });

    test('a repair that is starting is still called reconnecting', () async {
      final session = await started();
      audio
        ..hear(MediaState.connected)
        ..hear(MediaState.failed);
      expect(session.state, MediaState.reconnecting);
      audio.hear(MediaState.connecting);
      expect(session.state, MediaState.reconnecting);
      audio.hear(MediaState.connected);
      expect(session.state, MediaState.connected);
    });

    test('only the caller does it', () async {
      final session = await started(caller: false);
      audio
        ..hear(MediaState.connected)
        ..hear(MediaState.reconnecting);
      await seconds(session, 20);
      expect(audio.restarts, 0);
    });

    test('nothing is tried without a microphone', () async {
      final session = await started();
      audio
        ..complain(VoiceProblem.microphone)
        ..hear(MediaState.failed);
      await seconds(session, 20);
      expect(audio.restarts, 0);
    });

    test('without any network it simply tries later', () async {
      final session = await started();
      audio
        ..hear(MediaState.connected)
        ..hear(MediaState.reconnecting);
      line.iceFails = true;
      await seconds(session, 4);
      expect(audio.restarts, 0);
      line.iceFails = false;
      await seconds(session, 6);
      expect(audio.restarts, 1);
    });
  });
}
