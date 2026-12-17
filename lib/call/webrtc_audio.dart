import 'dart:async';

import 'package:flutter_webrtc/flutter_webrtc.dart';

import '../data/calling.dart';
import 'call_audio.dart';

/// The real sound: WebRTC, audio only, with DTLS-SRTP encryption. It never
/// touches the network itself except through the servers it is given, and it
/// has no camera.
///
/// Not done yet: a new offer when the phone changes network in the middle of
/// a call (ICE restart), and a foreground service so the microphone keeps
/// working with the screen off. See the README.
class WebRtcCallAudio extends CallAudio {
  RTCPeerConnection? _pc;
  MediaStream? _mic;
  final List<RTCIceCandidate> _early = [];
  bool _remoteSet = false;
  bool _muted = false;
  bool _closed = false;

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

    final pc = await createPeerConnection({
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
    });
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
      if (mapped != null) onState?.call(mapped);
    };
    // A call starts at the ear, not on the loudspeaker.
    unawaited(Helper.setSpeakerphoneOn(false));

    if (isCaller) {
      final offer = await pc.createOffer({'offerToReceiveAudio': true});
      await pc.setLocalDescription(offer);
      onSignal?.call(
        OutgoingSignal(SignalKind.offer, {
          'type': offer.type,
          'sdp': offer.sdp,
        }),
      );
    }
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
        await pc.setLocalDescription(answer);
        onSignal?.call(
          OutgoingSignal(SignalKind.answer, {
            'type': answer.type,
            'sdp': answer.sdp,
          }),
        );
      case SignalKind.answer:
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
  Future<void> setSpeaker({required bool on}) =>
      Helper.setSpeakerphoneOn(on);

  @override
  Future<void> close() async {
    _closed = true;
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
