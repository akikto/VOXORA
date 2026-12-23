import 'package:flutter_test/flutter_test.dart';
import 'package:voxora/call/call_audio.dart';
import 'package:voxora/call/call_session.dart';
import 'package:voxora/data/backend.dart';
import 'package:voxora/data/calling.dart';
import 'package:voxora/data/matching.dart';
import 'package:voxora/models.dart';
import 'package:voxora/state/app_state.dart';

import 'backend_test.dart' show FakeBackend;
import 'matching_test.dart' show FakeMatching, heart, mira, pass;

// P4: the sound of a call. The real WebRTC engine cannot run in a test, so a
// fake stands in for it. What is tested is everything around the sound: who
// makes the offer, what is sent and when, what the server is told, and when
// the clock runs.

/// A server with the voice functions in memory.
class FakeVoiceServer extends FakeMatching implements CallLineApi {
  final ice = const IceConfig(
    servers: [
      IceServer(
        urls: ['turn:t.example.org:443?transport=tcp'],
        username: '1900000000:p1',
        credential: 'secret',
      ),
    ],
    relayOnly: true,
  );
  final sent = <OutgoingSignal>[];
  final reported = <MediaState>[];
  List<Signal> waiting = [];
  int? lastAfter;
  bool iceFails = false;
  bool sendOffline = false;
  bool reportOffline = false;
  BackendProblem? sendRefused;

  @override
  Future<IceConfig> iceServers(String callId) async {
    if (iceFails) throw const BackendException(BackendProblem.rejected);
    return ice;
  }

  @override
  Future<void> sendSignal(String callId, OutgoingSignal signal) async {
    if (sendOffline) throw const BackendException(BackendProblem.offline);
    final refused = sendRefused;
    if (refused != null) throw BackendException(refused);
    sent.add(signal);
  }

  @override
  Future<List<Signal>> pollSignals(String callId, {required int after}) async {
    lastAfter = after;
    return [
      for (final signal in waiting)
        if (signal.id > after) signal,
    ];
  }

  @override
  Future<void> reportMedia(String callId, MediaState state) async {
    if (reportOffline) throw const BackendException(BackendProblem.offline);
    reported.add(state);
  }

  final audioReports = <(int, int)>[];
  BackendProblem? audioFails;

  @override
  Future<void> reportAudio(
    String callId, {
    required int sent,
    required int received,
  }) async {
    final problem = audioFails;
    if (problem != null) throw BackendException(problem);
    audioReports.add((sent, received));
  }
}

/// A sound engine that does nothing but remember what it was told.
class FakeAudio extends CallAudio {
  bool started = false;
  bool? asCaller;
  IceConfig? ice;
  Object? startError;
  final received = <Signal>[];
  bool? muted;
  SoundOutput? output;
  Set<SoundOutput> available = {SoundOutput.phone, SoundOutput.speaker};
  ({int sent, int received})? counts;

  @override
  ({int sent, int received})? get packetCounts => counts;
  bool? get speaker => output == null ? null : output == SoundOutput.speaker;
  bool closed = false;

  @override
  Future<void> start({required bool isCaller, required IceConfig ice}) async {
    final error = startError;
    if (error != null) throw error;
    started = true;
    asCaller = isCaller;
    this.ice = ice;
    onMicrophone?.call();
  }

  int restarts = 0;

  @override
  Future<void> restart(IceConfig ice) async => restarts++;

  @override
  Future<void> receive(Signal signal) async => received.add(signal);

  @override
  void setMuted(bool value) => muted = value;

  @override
  Future<Set<SoundOutput>> outputs() async => available;

  @override
  Future<void> setOutput(SoundOutput value) async => output = value;

  @override
  Future<void> close() async => closed = true;

  // What the real engine would do by itself.
  void hear(MediaState state) => onState?.call(state);
  void say(OutgoingSignal signal) => onSignal?.call(signal);
  void complain(VoiceProblem problem) => onProblem?.call(problem);
}

const offer = OutgoingSignal(SignalKind.offer, {'sdp': 'v=0'});

LiveCall talkingWith({
  String id = 'c1',
  bool caller = true,
  bool connected = false,
  int connectedSeconds = 0,
}) => LiveCall(
  id: id,
  peer: mira,
  subject: heart,
  seconds: 0,
  isCaller: caller,
  connected: connected,
  connectedSeconds: connectedSeconds,
);

/// [made] collects every sound engine the app asks for, one per call.
Future<(AppState, FakeVoiceServer, FakeAudio)> inAVoiceCall({
  bool caller = true,
  bool iceFails = false,
  List<FakeAudio>? made,
  Set<SoundOutput>? outputs,
}) async {
  final server = FakeVoiceServer()..iceFails = iceFails;
  final engines = made ?? <FakeAudio>[];
  final backend = FakeBackend(
    saved: const AccountSnapshot(name: 'নদী', balancePaise: 10000),
    matching: server,
  );
  final state = AppState(
    backend: backend,
    audioFactory: () {
      final audio = FakeAudio();
      if (outputs != null) audio.available = outputs;
      engines.add(audio);
      return audio;
    },
  );
  await state.start();
  await pumpEventQueue();
  state.findByMood();
  server.now = LiveState(call: talkingWith(caller: caller));
  await pumpEventQueue();
  expect(state.screen, AppScreen.call);
  return (state, server, engines.first);
}

void main() {
  group('reading what the server says', () {
    test('the TURN servers and the relay-only choice', () {
      final ice = parseIceConfig({
        'relay_only': true,
        'servers': [
          {
            'urls': ['turn:a.example:443', 'turns:a.example:5349'],
            'username': 'u',
            'credential': 'c',
          },
          {
            'urls': ['stun:s.example:3478'],
          },
          {'urls': <String>[]},
        ],
      });
      expect(ice.relayOnly, isTrue);
      expect(ice.servers, hasLength(2));
      expect(ice.servers.first.urls, hasLength(2));
      expect(ice.servers.first.username, 'u');
      expect(ice.servers.last.username, isNull);
    });

    test('the managed relay is asked only when the server says so', () async {
      var asked = 0;
      Future<dynamic> relay() async {
        asked++;
        return {
          'relay_only': true,
          'servers': [
            {
              'urls': ['turn:relay.example:3478'],
              'username': 'u',
              'credential': 'c',
            },
          ],
        };
      }

      final own = await loadIceConfig(
        () async => {
          'relay_only': false,
          'servers': [
            {
              'urls': ['stun:s.example:3478'],
            },
          ],
        },
        relay,
      );
      expect(own.servers.single.urls.single, 'stun:s.example:3478');
      expect(asked, 0);

      final managed = await loadIceConfig(
        () async => {'managed': true, 'relay_only': true, 'servers': <dynamic>[]},
        relay,
      );
      expect(managed.servers.single.credential, 'c');
      expect(managed.relayOnly, isTrue);
      expect(asked, 1);
    });

    test('a missing relay-only choice means relay only', () {
      expect(parseIceConfig({'servers': <dynamic>[]}).relayOnly, isTrue);
      expect(
        parseIceConfig({'servers': <dynamic>[], 'relay_only': false}).relayOnly,
        isFalse,
      );
    });

    test('messages from the other phone, unknown kinds skipped', () {
      final signals = parseSignals([
        {
          'id': 4,
          'kind': 'offer',
          'payload': {'sdp': 'x'},
        },
        {'id': 5, 'kind': 'bye', 'payload': <String, dynamic>{}},
        {
          'id': 6,
          'kind': 'candidate',
          'payload': {'candidate': 'c'},
        },
        {'id': 7, 'kind': 'answer', 'payload': 'not a map'},
      ]);
      expect(signals.map((s) => s.id), [4, 6]);
      expect(signals.first.kind, SignalKind.offer);
      expect(signals.first.payload['sdp'], 'x');
    });

    test('a running call says who started it and whether it has sound', () {
      final live = parseLive({
        'account_status': 'active',
        'online': true,
        'call': {
          'id': 'c1',
          'peer_id': 'p9',
          'peer_name': 'Mira',
          'subject_kind': 'mood',
          'subject': 'heart',
          'seconds': 70,
          'caller': true,
          'connected': true,
          'connected_seconds': 61,
        },
      });
      expect(live.call?.isCaller, isTrue);
      expect(live.call?.connected, isTrue);
      expect(live.call?.connectedSeconds, 61);
      expect(live.call?.seconds, 70);
    });

    test('an older server that does not say defaults to no sound yet', () {
      final live = parseLive({
        'account_status': 'active',
        'online': true,
        'call': {
          'id': 'c1',
          'peer_id': 'p9',
          'peer_name': 'Mira',
          'subject_kind': 'mood',
          'subject': 'heart',
          'seconds': 3,
        },
      });
      expect(live.call?.isCaller, isFalse);
      expect(live.call?.connected, isFalse);
      expect(live.call?.connectedSeconds, 0);
    });
  });

  group('CallSession', () {
    late FakeVoiceServer line;
    late FakeAudio audio;
    late CallSession session;

    setUp(() {
      line = FakeVoiceServer();
      audio = FakeAudio();
      session = CallSession(
        callId: 'c1',
        isCaller: true,
        line: line,
        audio: audio,
      );
    });

    test('gets the TURN servers, starts the sound, says it is connecting', () async {
      await session.start();
      await pumpEventQueue();
      expect(audio.started, isTrue);
      expect(audio.asCaller, isTrue);
      expect(audio.ice, same(line.ice));
      expect(line.reported, [MediaState.connecting]);
    });

    test('the receiver does not make the offer', () async {
      final answerer = CallSession(
        callId: 'c1',
        isCaller: false,
        line: line,
        audio: audio,
      );
      await answerer.start();
      expect(audio.asCaller, isFalse);
    });

    test('a server that gives no TURN servers means the sound failed', () async {
      line.iceFails = true;
      VoiceProblem? problem;
      final failing = CallSession(
        callId: 'c1',
        isCaller: true,
        line: line,
        audio: audio,
        onProblem: (p) => problem = p,
      );
      await failing.start();
      await pumpEventQueue();
      expect(audio.started, isFalse);
      expect(failing.state, MediaState.failed);
      expect(problem, VoiceProblem.other);
      expect(line.reported, [MediaState.failed]);
    });

    test('a sound engine that throws means the sound failed', () async {
      audio.startError = StateError('no microphone');
      await session.start();
      await pumpEventQueue();
      expect(session.state, MediaState.failed);
    });

    test('each change of the sound is reported once, in order', () async {
      await session.start();
      audio.hear(MediaState.connecting); // Same as before: nothing to say.
      audio.hear(MediaState.connected);
      audio.hear(MediaState.connected);
      audio.hear(MediaState.reconnecting);
      audio.hear(MediaState.connected);
      await pumpEventQueue();
      expect(line.reported.last, MediaState.connected);
      expect(
        line.reported.where((s) => s == MediaState.connected).length,
        lessThanOrEqualTo(2),
      );
      expect(line.reported.first, MediaState.connecting);
    });

    test('a report the network lost is sent again on the next tick', () async {
      await session.start();
      await pumpEventQueue();
      line.reportOffline = true;
      audio.hear(MediaState.connected);
      await pumpEventQueue();
      expect(line.reported, [MediaState.connecting]);
      line.reportOffline = false;
      await session.tick();
      await pumpEventQueue();
      expect(line.reported.last, MediaState.connected);
    });

    test('messages from the sound go to the server in order', () async {
      await session.start();
      audio.say(offer);
      audio.say(const OutgoingSignal(SignalKind.candidate, {'candidate': 'a'}));
      await pumpEventQueue();
      expect(line.sent.map((s) => s.kind), [
        SignalKind.offer,
        SignalKind.candidate,
      ]);
    });

    test('a message the network lost is kept and sent on the next tick', () async {
      await session.start();
      line.sendOffline = true;
      audio.say(offer);
      await pumpEventQueue();
      expect(line.sent, isEmpty);
      line.sendOffline = false;
      await session.tick();
      await pumpEventQueue();
      expect(line.sent, hasLength(1));
    });

    test('a message the server refuses is dropped, not repeated', () async {
      await session.start();
      line.sendRefused = BackendProblem.rejected;
      audio.say(offer);
      await pumpEventQueue();
      line.sendRefused = null;
      await session.tick();
      await pumpEventQueue();
      expect(line.sent, isEmpty);
    });

    test('messages from the other phone reach the sound once, in order', () async {
      await session.start();
      line.waiting = [
        const Signal(id: 3, kind: SignalKind.answer, payload: {'sdp': 'a'}),
        const Signal(id: 4, kind: SignalKind.candidate, payload: {'c': 1}),
      ];
      await session.tick();
      expect(audio.received.map((s) => s.id), [3, 4]);
      await session.tick();
      expect(line.lastAfter, 4);
      expect(audio.received, hasLength(2));
    });

    test('a failed poll is simply asked again', () async {
      line.waiting = [
        const Signal(id: 1, kind: SignalKind.offer, payload: {'sdp': 'a'}),
      ];
      var fail = true;
      final flaky = CallSession(
        callId: 'c1',
        isCaller: false,
        line: _Flaky(line, () => fail),
        audio: audio,
      );
      await flaky.start();
      await flaky.tick();
      expect(audio.received, isEmpty);
      fail = false;
      await flaky.tick();
      expect(audio.received, hasLength(1));
    });

    test('the audio packet counts go to the server every five seconds', () async {
      await session.start();
      audio.counts = (sent: 250, received: 240);
      for (var i = 0; i < 4; i++) {
        await session.tick();
      }
      await pumpEventQueue();
      expect(line.audioReports, isEmpty);
      await session.tick();
      await pumpEventQueue();
      expect(line.audioReports, [(250, 240)]);
      audio.counts = (sent: 500, received: 490);
      for (var i = 0; i < 5; i++) {
        await session.tick();
      }
      await pumpEventQueue();
      expect(line.audioReports.last, (500, 490));
    });

    test('no counts yet: nothing is sent', () async {
      await session.start();
      for (var i = 0; i < 10; i++) {
        await session.tick();
      }
      await pumpEventQueue();
      expect(line.audioReports, isEmpty);
    });

    test('a server without report_audio is not asked again in this call', () async {
      await session.start();
      audio.counts = (sent: 1, received: 1);
      line.audioFails = BackendProblem.rejected;
      for (var i = 0; i < 5; i++) {
        await session.tick();
      }
      await pumpEventQueue();
      line.audioFails = null;
      for (var i = 0; i < 10; i++) {
        await session.tick();
      }
      await pumpEventQueue();
      expect(line.audioReports, isEmpty);
    });

    test('no network: the counts are simply sent again later', () async {
      await session.start();
      audio.counts = (sent: 1, received: 1);
      line.audioFails = BackendProblem.offline;
      for (var i = 0; i < 5; i++) {
        await session.tick();
      }
      await pumpEventQueue();
      line.audioFails = null;
      for (var i = 0; i < 5; i++) {
        await session.tick();
      }
      await pumpEventQueue();
      expect(line.audioReports, [(1, 1)]);
    });

    test('nothing happens before the sound has started', () async {
      await session.tick();
      expect(line.lastAfter, isNull);
    });

    test('mute and speaker go to the sound', () async {
      await session.start();
      session.setMuted(true);
      await session.setOutput(SoundOutput.speaker);
      expect(audio.muted, isTrue);
      expect(audio.speaker, isTrue);
    });

    test('after closing, nothing more is sent, read or reported', () async {
      await session.start();
      await pumpEventQueue();
      await session.close();
      await session.close();
      expect(audio.closed, isTrue);
      audio.hear(MediaState.failed);
      audio.say(offer);
      await session.tick();
      await pumpEventQueue();
      expect(line.reported, [MediaState.connecting]);
      expect(line.sent, isEmpty);
      expect(line.lastAfter, isNull);
    });
  });

  group('a real call with sound', () {
    test('the sound starts with the call, and the caller makes the offer', () async {
      final (state, _, audio) = await inAVoiceCall();
      expect(state.hasVoice, isTrue);
      expect(state.voiceReady, isTrue);
      expect(audio.started, isTrue);
      expect(audio.asCaller, isTrue);
    });

    test('the person who answered does not make the offer', () async {
      final (_, _, audio) = await inAVoiceCall(caller: false);
      expect(audio.asCaller, isFalse);
    });

    test('without a sound engine a real call stays silent as before', () async {
      final server = FakeVoiceServer();
      final backend = FakeBackend(
        saved: const AccountSnapshot(name: 'নদী', balancePaise: 10000),
        matching: server,
      );
      final state = AppState(backend: backend);
      await state.start();
      expect(state.hasVoice, isFalse);
      expect(state.voiceReady, isFalse);
      expect(state.voiceNotice, VoiceNotice.none);
    });

    test('the clock waits until both phones have sound', () async {
      final (state, server, audio) = await inAVoiceCall();
      await pass(state, 5);
      expect(state.callSeconds, 0);
      expect(state.voiceNotice, VoiceNotice.connecting);

      // This phone hears, but the server does not yet say both do.
      audio.hear(MediaState.connected);
      await pass(state, 4);
      expect(state.callSeconds, 0);

      server.now = LiveState(call: talkingWith(connected: true));
      await pass(state, 6);
      expect(state.callSeconds, greaterThanOrEqualTo(2));
      expect(state.voiceNotice, VoiceNotice.none);
    });

    test('the server counts the seconds that had sound', () async {
      final (state, server, _) = await inAVoiceCall();
      server.now = LiveState(
        call: talkingWith(connected: true, connectedSeconds: 100),
      );
      await pass(state, 4);
      // This phone does not hear yet, so its own clock stands still.
      expect(state.callSeconds, 100);
    });

    test('lost sound stops the clock and says so', () async {
      final (state, server, audio) = await inAVoiceCall();
      server.now = LiveState(
        call: talkingWith(connected: true, connectedSeconds: 40),
      );
      audio.hear(MediaState.connected);
      await pass(state, 6);
      expect(state.callSeconds, greaterThanOrEqualTo(40));

      // The server stops counting the moment the sound is lost.
      final before = state.callSeconds;
      server.now = LiveState(
        call: talkingWith(connectedSeconds: before),
      );
      audio.hear(MediaState.reconnecting);
      await pass(state, 5);
      expect(state.callSeconds, before);
      expect(state.voiceNotice, VoiceNotice.reconnecting);

      // The engine gave up, but the caller keeps repairing the connection, so
      // the person is not told to hang up yet.
      audio.hear(MediaState.failed);
      expect(state.voiceNotice, VoiceNotice.reconnecting);
    });

    test('a refused microphone is said plainly', () async {
      final (state, _, audio) = await inAVoiceCall();
      audio.complain(VoiceProblem.microphone);
      audio.hear(MediaState.failed);
      expect(state.voiceNotice, VoiceNotice.microphone);
    });

    test('a server without TURN servers shows that the sound failed', () async {
      final (state, _, _) = await inAVoiceCall(iceFails: true);
      await pumpEventQueue();
      expect(state.voiceNotice, VoiceNotice.failed);
    });

    test('mute and speaker reach the sound', () async {
      final (state, _, audio) = await inAVoiceCall();
      state.toggleMute();
      state.toggleSpeaker();
      await pumpEventQueue();
      expect(audio.muted, isTrue);
      expect(audio.speaker, isTrue);
      state.toggleMute();
      expect(audio.muted, isFalse);
    });

    test('without earbuds the button goes between the ear and the speaker', () async {
      final (state, _, audio) = await inAVoiceCall();
      await pumpEventQueue();
      expect(state.soundOutput, SoundOutput.phone);
      state.toggleSpeaker();
      expect(state.soundOutput, SoundOutput.speaker);
      state.toggleSpeaker();
      await pumpEventQueue();
      expect(state.soundOutput, SoundOutput.phone);
      expect(audio.output, SoundOutput.phone);
    });

    test('with earbuds the call starts there and the speaker is still reached', () async {
      final (state, _, audio) = await inAVoiceCall(
        outputs: {SoundOutput.phone, SoundOutput.speaker, SoundOutput.bluetooth},
      );
      await pumpEventQueue();
      expect(state.soundOutput, SoundOutput.bluetooth);
      final seen = <SoundOutput>[];
      for (var i = 0; i < 3; i++) {
        state.toggleSpeaker();
        await pumpEventQueue();
        seen.add(audio.output!);
      }
      expect(seen, [SoundOutput.phone, SoundOutput.speaker, SoundOutput.bluetooth]);
    });

    test('when the earbuds go away the sound is shown at the ear', () async {
      final (state, _, audio) = await inAVoiceCall(
        outputs: {SoundOutput.phone, SoundOutput.speaker, SoundOutput.bluetooth},
      );
      await pumpEventQueue();
      audio.available = {SoundOutput.phone, SoundOutput.speaker};
      state.toggleSpeaker(); // to the ear
      state.toggleSpeaker(); // to the speaker
      await pumpEventQueue();
      expect(state.soundOutput, SoundOutput.speaker);
      expect(state.soundOutputs, isNot(contains(SoundOutput.bluetooth)));
    });

    test('hanging up closes the sound', () async {
      final (state, server, audio) = await inAVoiceCall();
      state.endCall();
      server.now = const LiveState();
      await pumpEventQueue();
      expect(audio.closed, isTrue);
      expect(state.voiceNotice, VoiceNotice.none);
    });

    test('the other person hanging up closes the sound', () async {
      final (state, server, audio) = await inAVoiceCall();
      server.now = const LiveState();
      await pass(state, 4);
      expect(state.screen, AppScreen.receipt);
      expect(audio.closed, isTrue);
    });

    test('the next call gets a new sound, unmuted', () async {
      final made = <FakeAudio>[];
      final (state, server, first) = await inAVoiceCall(made: made);
      state.toggleMute();
      state.endCall();
      server.now = const LiveState();
      await pumpEventQueue();
      expect(first.closed, isTrue);
      expect(state.muted, isTrue);

      state.goBack();
      state.findByMood();
      server.now = LiveState(call: talkingWith(id: 'c2'));
      await pumpEventQueue();
      expect(state.screen, AppScreen.call);
      expect(state.muted, isFalse);
      expect(made, hasLength(2));
      expect(made.last.started, isTrue);
      expect(made.last.closed, isFalse);
    });
  });
}

/// Fails the poll while told to.
class _Flaky implements CallLineApi {
  _Flaky(this._inner, this._failing);

  final CallLineApi _inner;
  final bool Function() _failing;

  @override
  Future<IceConfig> iceServers(String callId) => _inner.iceServers(callId);

  @override
  Future<void> sendSignal(String callId, OutgoingSignal signal) =>
      _inner.sendSignal(callId, signal);

  @override
  Future<List<Signal>> pollSignals(String callId, {required int after}) async {
    if (_failing()) throw const BackendException(BackendProblem.offline);
    return _inner.pollSignals(callId, after: after);
  }

  @override
  Future<void> reportMedia(String callId, MediaState state) =>
      _inner.reportMedia(callId, state);

  @override
  Future<void> reportAudio(
    String callId, {
    required int sent,
    required int received,
  }) => _inner.reportAudio(callId, sent: sent, received: received);
}
