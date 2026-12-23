import 'dart:async';

import 'package:flutter_webrtc/flutter_webrtc.dart';

import '../data/calling.dart';
import 'call_audio.dart';
import 'sound_route.dart';
import 'sound_watch.dart';

/// The real sound: WebRTC, audio only, with DTLS-SRTP encryption. It never
/// touches the network itself except through the servers it is given, and it
/// has no camera.
class WebRtcCallAudio extends CallAudio {
  RTCPeerConnection? _pc;
  MediaStream? _mic;
  final List<RTCIceCandidate> _early = [];
  bool _remoteSet = false;
  bool _muted = false;
  bool _closed = false;
  final _watch = SoundWatch();
  Timer? _looking;

  /// Counts the caller's offers. The answer carries the number back, so an
  /// answer to an offer that has been replaced is thrown away.
  int _round = 0;

  @override
  Future<void> start({required bool isCaller, required IceConfig ice}) async {
    final MediaStream mic;
    try {
      mic = await navigator.mediaDevices.getUserMedia({
        'audio': {
          'echoCancellation': true,
          'noiseSuppression': true,
          'autoGainControl': true,
        },
        'video': false,
      });
    } catch (_) {
      onProblem?.call(VoiceProblem.microphone);
      onState?.call(MediaState.failed);
      return;
    }
    if (_closed) {
      await _stop(mic);
      return;
    }
    _mic = mic;
    onMicrophone?.call();

    final pc = await createPeerConnection(_configuration(ice));
    _pc = pc;

    for (final track in mic.getAudioTracks()) {
      track.enabled = !_muted;
      await pc.addTrack(track, mic);
    }
    pc.onIceCandidate = (candidate) {
      final text = candidate.candidate;
      if (text == null || text.isEmpty) return;
      onSignal?.call(
        OutgoingSignal(SignalKind.candidate, {
          'candidate': text,
          'sdpMid': candidate.sdpMid,
          'sdpMLineIndex': candidate.sdpMLineIndex,
        }),
      );
    };
    pc.onConnectionState = (state) {
      final mapped = _map(state);
      if (mapped == null) return;
      // "Connected" waits until sound actually arrives (SoundWatch).
      final report = _watch.link(mapped);
      if (report != null) onState?.call(report);
    };
    _looking = Timer.periodic(const Duration(seconds: 1), (_) => _look(pc));
    // A call starts at the ear, not on the loudspeaker.
    unawaited(Helper.setSpeakerphoneOn(false));

    if (isCaller) await _offer(pc);
  }

  Map<String, dynamic> _configuration(IceConfig ice) => {
    'iceServers': [
      for (final server in ice.servers)
        {
          'urls': server.urls,
          if (server.username != null) 'username': server.username,
          if (server.credential != null) 'credential': server.credential,
        },
    ],
    // "relay" keeps both people's IP addresses from each other.
    'iceTransportPolicy': ice.relayOnly ? 'relay' : 'all',
    'sdpSemantics': 'unified-plan',
  };

  /// The message goes out before the phone starts to look for its own
  /// addresses, so that those never reach the other phone first.
  Future<void> _offer(RTCPeerConnection pc) async {
    final offer = await pc.createOffer({'offerToReceiveAudio': true});
    _round++;
    onSignal?.call(
      OutgoingSignal(SignalKind.offer, {
        'type': offer.type,
        'sdp': offer.sdp,
        'round': _round,
      }),
    );
    await pc.setLocalDescription(offer);
  }

  @override
  Future<void> restart(IceConfig ice) async {
    final pc = _pc;
    if (pc == null || _closed) return;
    await pc.setConfiguration(_configuration(ice));
    await pc.restartIce();
    await _offer(pc);
  }

  MediaState? _map(RTCPeerConnectionState state) => switch (state) {
    RTCPeerConnectionState.RTCPeerConnectionStateConnected =>
      MediaState.connected,
    RTCPeerConnectionState.RTCPeerConnectionStateDisconnected =>
      MediaState.reconnecting,
    RTCPeerConnectionState.RTCPeerConnectionStateFailed => MediaState.failed,
    RTCPeerConnectionState.RTCPeerConnectionStateNew ||
    RTCPeerConnectionState.RTCPeerConnectionStateConnecting =>
      MediaState.connecting,
    RTCPeerConnectionState.RTCPeerConnectionStateClosed => null,
  };

  @override
  Future<void> receive(Signal signal) async {
    final pc = _pc;
    if (pc == null || _closed) return;
    final payload = signal.payload;
    switch (signal.kind) {
      case SignalKind.offer:
        await pc.setRemoteDescription(
          RTCSessionDescription(payload['sdp'] as String?, 'offer'),
        );
        _remoteSet = true;
        await _drain(pc);
        final answer = await pc.createAnswer({'offerToReceiveAudio': true});
        onSignal?.call(
          OutgoingSignal(SignalKind.answer, {
            'type': answer.type,
            'sdp': answer.sdp,
            'round': ?payload['round'],
          }),
        );
        await pc.setLocalDescription(answer);
      case SignalKind.answer:
        final round = payload['round'];
        if (round != null && round != _round) return;
        await pc.setRemoteDescription(
          RTCSessionDescription(payload['sdp'] as String?, 'answer'),
        );
        _remoteSet = true;
        await _drain(pc);
      case SignalKind.candidate:
        final candidate = RTCIceCandidate(
          payload['candidate'] as String?,
          payload['sdpMid'] as String?,
          (payload['sdpMLineIndex'] as num?)?.toInt(),
        );
        if (_remoteSet) {
          await pc.addCandidate(candidate);
        } else {
          _early.add(candidate); // Kept until the offer or answer is in.
        }
    }
  }

  Future<void> _drain(RTCPeerConnection pc) async {
    final waiting = [..._early];
    _early.clear();
    for (final candidate in waiting) {
      await pc.addCandidate(candidate);
    }
  }

  @override
  void setMuted(bool muted) {
    _muted = muted;
    final mic = _mic;
    if (mic == null) return;
    for (final track in mic.getAudioTracks()) {
      track.enabled = !muted;
    }
  }

  @override
  Future<Set<SoundOutput>> outputs() async {
    final found = {SoundOutput.phone, SoundOutput.speaker};
    // The names are the ones flutter_webrtc gives on Android.
    for (final device in await Helper.audiooutputs) {
      switch (device.deviceId) {
        case 'bluetooth':
          found.add(SoundOutput.bluetooth);
        case 'wired-headset':
          found.add(SoundOutput.headset);
      }
    }
    return found;
  }

  @override
  Future<void> setOutput(SoundOutput output) async {
    switch (output) {
      case SoundOutput.speaker:
        await Helper.setSpeakerphoneOn(true);
      case SoundOutput.phone:
        await Helper.selectAudioOutput('earpiece');
      case SoundOutput.bluetooth:
        await routeSound(SoundOutput.bluetooth);
        await Helper.selectAudioOutput('bluetooth');
      case SoundOutput.headset:
        await routeSound(SoundOutput.headset);
        await Helper.selectAudioOutput('wired-headset');
    }
    // flutter_webrtc puts Bluetooth first even when the loudspeaker is asked
    // for, so Android itself is told last.
    if (output == SoundOutput.speaker || output == SoundOutput.phone) {
      await routeSound(output);
    }
  }

  ({int sent, int received})? _counts;

  @override
  ({int sent, int received})? get packetCounts => _counts;

  /// Counts the sound packets that came in from the other phone, and the ones
  /// this phone sent.
  Future<void> _look(RTCPeerConnection pc) async {
    if (_closed) return;
    int? packets;
    int? sent;
    int? asNumber(Object? value) =>
        value is num ? value.toInt() : int.tryParse('$value');
    try {
      for (final report in await pc.getStats()) {
        final values = report.values;
        if ((values['kind'] ?? values['mediaType']) != 'audio') continue;
        if (report.type == 'inbound-rtp') {
          packets = asNumber(values['packetsReceived']);
        } else if (report.type == 'outbound-rtp') {
          sent = asNumber(values['packetsSent']);
        }
      }
    } catch (_) {
      packets = null;
    }
    if (_closed) return;
    if (packets != null || sent != null) {
      _counts = (sent: sent ?? 0, received: packets ?? 0);
    }
    final report = _watch.look(packets);
    if (report != null) onState?.call(report);
  }

  @override
  Future<void> close() async {
    _closed = true;
    _looking?.cancel();
    _looking = null;
    final pc = _pc;
    final mic = _mic;
    _pc = null;
    _mic = null;
    if (mic != null) await _stop(mic);
    await pc?.close();
    await pc?.dispose();
  }

  Future<void> _stop(MediaStream mic) async {
    for (final track in mic.getTracks()) {
      await track.stop();
    }
    await mic.dispose();
  }
}
