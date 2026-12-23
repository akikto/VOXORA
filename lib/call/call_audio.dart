import '../data/calling.dart';

/// Where the other person's voice comes out. The order is the order a tap on
/// the sound button goes through.
enum SoundOutput {
  /// Earbuds, a headset or a car, over Bluetooth.
  bluetooth,

  /// Headphones on a cable.
  headset,

  /// The small speaker at the ear.
  phone,

  /// The loudspeaker.
  speaker,
}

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

  /// The microphone may be used and is open.
  void Function()? onMicrophone;

  /// Opens the microphone and, for the caller, makes the offer.
  Future<void> start({required bool isCaller, required IceConfig ice});

  /// Looks for a new way to the other phone, such as after a change from Wi-Fi
  /// to mobile data. Only the caller does this. The sound goes on if it can.
  Future<void> restart(IceConfig ice);

  /// A message from the other phone.
  Future<void> receive(Signal signal);

  void setMuted(bool muted);

  /// Where the sound can go right now. Always holds [SoundOutput.phone] and
  /// [SoundOutput.speaker].
  Future<Set<SoundOutput>> outputs();

  /// Sends the sound there. The loudspeaker always wins, even over Bluetooth.
  Future<void> setOutput(SoundOutput output);

  /// Closes the microphone and the connection. Safe to call twice.
  Future<void> close();

  /// Audio packets this phone has sent and received in this call, from the
  /// sound engine's own counters. Null until they are known. The server
  /// compares the two phones' counts with what they say they hear.
  ({int sent, int received})? get packetCounts => null;
}

typedef CallAudioFactory = CallAudio Function();
