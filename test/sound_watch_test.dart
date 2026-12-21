import 'package:flutter_test/flutter_test.dart';
import 'package:voxora/call/sound_watch.dart';
import 'package:voxora/data/calling.dart';

// A call is charged only while both phones hear sound, not merely while they
// are connected.

void main() {
  late SoundWatch watch;
  setUp(() => watch = SoundWatch());

  List<MediaState?> looks(List<int?> counts) => [for (final c in counts) watch.look(c)];

  test('a connection without sound is not "connected"', () {
    expect(watch.link(MediaState.connected), isNull);
    expect(looks([0, 0, 0, 0, 0, 0]), everyElement(isNull));
  });

  test('sound arriving makes it "connected", once', () {
    watch.link(MediaState.connected);
    expect(looks([0, 12, 60, 110]), [null, MediaState.connected, null, null]);
  });

  test('sound that stops for three looks is lost, and found again', () {
    watch.link(MediaState.connected);
    expect(looks([50, 50, 50, 50]), [MediaState.connected, null, null, MediaState.reconnecting]);
    expect(looks([50, 90]), [null, MediaState.connected]);
  });

  test('one quiet look is not a loss', () {
    watch.link(MediaState.connected);
    expect(looks([50, 50, 51, 51, 52]), [MediaState.connected, null, null, null, null]);
  });

  test('a phone that gives no count falls back to the connection', () {
    watch.link(MediaState.connected);
    expect(looks([null, null, null, null]), [null, null, MediaState.connected, null]);
  });

  test('a lost connection is passed on, and counts stop mattering', () {
    watch.link(MediaState.connected);
    watch.look(40);
    expect(watch.link(MediaState.reconnecting), MediaState.reconnecting);
    expect(watch.look(80), isNull);
    expect(watch.link(MediaState.connected), isNull);
    expect(watch.look(120), MediaState.connected);
  });

  test('a new stream that starts its count again still counts as sound', () {
    watch.link(MediaState.connected);
    expect(looks([300, 5]), [MediaState.connected, null]);
  });
}
