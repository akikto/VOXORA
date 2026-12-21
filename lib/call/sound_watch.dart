import '../data/calling.dart';

/// Decides whether this phone really hears the other one. A WebRTC connection
/// alone is not enough: it can be up while no sound arrives. The server counts
/// and charges a call only while both phones say "connected", so this says it
/// only while sound packets keep coming in.
///
/// It cannot know whether a person listens: sound sent to earbuds nobody wears
/// still arrives. The sound button shows where it goes.
class SoundWatch {
  /// Looks at the packet count this many times without growth before the sound
  /// counts as lost. Looks happen about once a second. A muted phone still
  /// sends quiet packets, so muting does not stop the other one's count.
  static const quietLooks = 3;

  /// Phones that give no packet count at all fall back to the connection
  /// after this many looks.
  static const looksWithoutCount = 3;

  bool _linked = false;
  bool _hearing = false;
  bool _sawCount = false;
  int? _last;
  int _quiet = 0;
  int _looks = 0;

  /// The connection changed. Returns what to report: anything but a working
  /// connection goes on as it is; a working one waits for sound.
  MediaState? link(MediaState state) {
    if (state == MediaState.connected) {
      _linked = true;
      _quiet = 0;
      return null;
    }
    _linked = false;
    _hearing = false;
    return state;
  }

  /// One look at the number of sound packets received so far, or null when
  /// the phone does not say. Returns a change to report, or null.
  MediaState? look(int? packets) {
    if (!_linked) return null;
    _looks++;
    if (packets == null) {
      if (_sawCount || _hearing || _looks < looksWithoutCount) return null;
      _hearing = true;
      return MediaState.connected;
    }
    _sawCount = true;
    final grew = packets > 0 && packets != _last;
    _last = packets;
    if (grew) {
      _quiet = 0;
      if (_hearing) return null;
      _hearing = true;
      return MediaState.connected;
    }
    _quiet++;
    if (_hearing && _quiet >= quietLooks) {
      _hearing = false;
      return MediaState.reconnecting;
    }
    return null;
  }
}
