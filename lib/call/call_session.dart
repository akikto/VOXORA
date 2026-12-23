import 'dart:async';

import '../data/backend.dart' show BackendException;
import '../data/calling.dart';
import '../models.dart' show BackendProblem;
import 'call_audio.dart';

/// Runs the sound of one call: fetches the TURN servers, starts [audio], hands
/// the messages between the two phones, and tells the server what this phone
/// hears. It has no timers of its own. [tick] is called once a second.
///
/// Anything that fails because of the network is tried again on the next tick.
class CallSession {
  CallSession({
    required this.callId,
    required this.isCaller,
    required this.line,
    required this.audio,
    this.onState,
    this.onProblem,
    this.onMicrophone,
  }) {
    audio
      ..onState = _heard
      ..onSignal = _queue
      ..onMicrophone = () {
        if (!_closed) onMicrophone?.call();
      }
      ..onProblem = (problem) {
        _broken = true;
        if (!_closed) onProblem?.call(problem);
      };
  }

  final String callId;
  final bool isCaller;
  final CallLineApi line;
  final CallAudio audio;
  final void Function(MediaState state)? onState;
  final void Function(VoiceProblem problem)? onProblem;
  final void Function()? onMicrophone;

  /// A lost sound often comes back by itself within a moment, so the first
  /// repair waits a little. The server gives up after 20 seconds.
  static const _firstRepair = 2;
  static const _repairEvery = 6;

  MediaState state = MediaState.connecting;

  bool _closed = false;

  /// The sound itself cannot work here, for example without a microphone.
  bool _broken = false;

  /// There has been sound in this call.
  bool _heardOnce = false;
  int _silentSeconds = 0;
  bool _repairing = false;
  bool _ready = false;
  bool _polling = false;
  bool _sending = false;
  bool _reporting = false;
  MediaState? _reported;
  int _lastSignal = 0;
  int _ticks = 0;
  bool _audioReporting = false;

  /// The server may not know report_audio yet (migration 0014 not run).
  bool _audioRefused = false;

  /// How often the packet counts go to the server.
  static const _audioEvery = 5;
  final List<OutgoingSignal> _outbox = [];

  Future<void> start() async {
    try {
      final ice = await line.iceServers(callId);
      if (_closed) return;
      await audio.start(isCaller: isCaller, ice: ice);
    } on BackendException {
      _fail();
      return;
    } catch (_) {
      _fail();
      return;
    }
    _ready = true;
    unawaited(_report());
  }

  void _fail() {
    onProblem?.call(VoiceProblem.other);
    _heard(MediaState.failed);
  }

  void _heard(MediaState heard) {
    if (heard == MediaState.connected) {
      _heardOnce = true;
      _silentSeconds = 0;
    }
    // After there has been sound, anything else means: trying to get it back.
    final next = _heardOnce && heard != MediaState.connected
        ? MediaState.reconnecting
        : heard;
    if (_closed || next == state) return;
    state = next;
    onState?.call(next);
    unawaited(_report());
  }

  /// Tells the server what this phone hears, until it has the latest.
  Future<void> _report() async {
    if (_reporting || _closed) return;
    _reporting = true;
    try {
      while (!_closed && _reported != state) {
        final sending = state;
        try {
          await line.reportMedia(callId, sending);
          _reported = sending;
        } on BackendException {
          return; // Tried again on a later tick.
        }
      }
    } finally {
      _reporting = false;
    }
  }

  Future<void> _reportAudio() async {
    final counts = audio.packetCounts;
    if (counts == null || _audioReporting || _audioRefused || _closed) return;
    _audioReporting = true;
    try {
      await line.reportAudio(
        callId,
        sent: counts.sent,
        received: counts.received,
      );
    } on BackendException catch (e) {
      if (e.problem == BackendProblem.rejected) _audioRefused = true;
    } finally {
      _audioReporting = false;
    }
  }

  void _queue(OutgoingSignal signal) {
    if (_closed) return;
    _outbox.add(signal);
    unawaited(_flush());
  }

  /// Sends the waiting messages in order. A message the network could not
  /// carry stays; one the server refused is dropped, since it never will take it.
  Future<void> _flush() async {
    if (_sending) return;
    _sending = true;
    try {
      while (!_closed && _outbox.isNotEmpty) {
        try {
          await line.sendSignal(callId, _outbox.first);
        } on BackendException catch (e) {
          if (e.problem == BackendProblem.offline) return;
        }
        if (_outbox.isNotEmpty) _outbox.removeAt(0);
      }
    } finally {
      _sending = false;
    }
  }

  /// Once a second: gives the other phone's messages to the sound, and sends
  /// whatever could not be sent before.
  Future<void> tick() async {
    if (_closed || !_ready) return;
    unawaited(_flush());
    if (_reported != state) unawaited(_report());
    _repairWhenSilent();
    if (++_ticks % _audioEvery == 0) unawaited(_reportAudio());
    if (_polling) return;
    _polling = true;
    try {
      final signals = await line.pollSignals(callId, after: _lastSignal);
      for (final signal in signals) {
        if (_closed) return;
        if (signal.id > _lastSignal) _lastSignal = signal.id;
        try {
          await audio.receive(signal);
        } catch (_) {
          // A message the sound cannot use is skipped.
        }
      }
    } on BackendException {
      // Asked again on the next second.
    } finally {
      _polling = false;
    }
  }

  /// Only the caller repairs, so the two phones never do it at the same time.
  /// When either phone changes network, both stop hearing each other.
  void _repairWhenSilent() {
    final lost =
        state == MediaState.failed || state == MediaState.reconnecting;
    if (!isCaller || _broken || !lost) return;
    _silentSeconds++;
    if (_silentSeconds % _repairEvery == _firstRepair) unawaited(_repair());
  }

  Future<void> _repair() async {
    if (_repairing) return;
    _repairing = true;
    try {
      // Asked again: in a long call the first TURN password has run out.
      final ice = await line.iceServers(callId);
      if (!_closed) await audio.restart(ice);
    } catch (_) {
      // No network yet, most likely. Tried again in a few seconds.
    } finally {
      _repairing = false;
    }
  }

  void setMuted(bool muted) {
    if (!_closed) audio.setMuted(muted);
  }

  Future<Set<SoundOutput>> outputs() async {
    const always = {SoundOutput.phone, SoundOutput.speaker};
    if (_closed) return always;
    try {
      return {...always, ...await audio.outputs()};
    } catch (_) {
      return always;
    }
  }

  Future<void> setOutput(SoundOutput output) async {
    if (_closed) return;
    try {
      await audio.setOutput(output);
    } catch (_) {
      // The phone refused to move the sound. The call goes on.
    }
  }

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    _outbox.clear();
    try {
      await audio.close();
    } catch (_) {
      // Nothing more can be done for a sound that will not close.
    }
  }
}
