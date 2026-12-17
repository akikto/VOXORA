import '../data/calling.dart';

/// Why the sound could not start.
enum VoiceProblem { microphone, other }

/// The sound of one call. The real one is [WebRtcCallAudio]; the tests use a
/// fake. It has no idea about the server: it only hands its messages to
/// [onSignal] and says what it hears through [onState].
abstract class CallAudio {
  /// Called each time the sound changes between connecting, connected,
  /// reconnecting and failed.
  void Function(MediaState state)? onState;

  /// A message for the other phone.
  void Function(OutgoingSignal signal)? onSignal;

  void Function(VoiceProblem problem)? onProblem;

  /// Opens the microphone and, for the caller, makes the offer.
  Future<void> start({required bool isCaller, required IceConfig ice});

  /// A message from the other phone.
  Future<void> receive(Signal signal);

  void setMuted(bool muted);

  Future<void> setSpeaker({required bool on});

  /// Closes the microphone and the connection. Safe to call twice.
  Future<void> close();
}

typedef CallAudioFactory = CallAudio Function();
