import 'account_parser.dart';

// What the two phones need to put sound between them, as the server sees it.
// The types and the parsing have no network code, so they can be tested
// without a server. The server side is supabase/migrations/0005_voice_calls.sql.

/// What one phone hears of the other one. The server counts a call as
/// connected only when both phones say [connected].
enum MediaState { connecting, connected, reconnecting, failed }

/// The three small messages two WebRTC phones pass to each other.
enum SignalKind { offer, answer, candidate }

/// A message from the other phone.
class Signal {
  const Signal({required this.id, required this.kind, required this.payload});

  /// Numbered by the server, in the order the messages were sent.
  final int id;
  final SignalKind kind;
  final Map<String, dynamic> payload;
}

/// A message to the other phone.
class OutgoingSignal {
  const OutgoingSignal(this.kind, this.payload);

  final SignalKind kind;
  final Map<String, dynamic> payload;
}

class IceServer {
  const IceServer({required this.urls, this.username, this.credential});

  final List<String> urls;

  /// Short-lived. The server makes a new pair for every call.
  final String? username;
  final String? credential;
}

class IceConfig {
  const IceConfig({required this.servers, required this.relayOnly});

  final List<IceServer> servers;

  /// True when the two people must never see each other's IP address, so all
  /// sound goes through the relay.
  final bool relayOnly;
}

/// Everything a phone asks of the server to set up the sound of one call.
/// Each call throws a BackendException when it does not work.
abstract interface class CallLineApi {
  /// TURN and STUN servers with a password that stops working after some hours.
  Future<IceConfig> iceServers(String callId);

  Future<void> sendSignal(String callId, OutgoingSignal signal);

  /// Messages from the other phone with a number above [after].
  Future<List<Signal>> pollSignals(String callId, {required int after});

  /// Says whether this phone hears the other one.
  Future<void> reportMedia(String callId, MediaState state);

  /// The audio packets this phone has sent and received so far in the call.
  Future<void> reportAudio(
    String callId, {
    required int sent,
    required int received,
  });
}

// ---------------------------------------------------------------- Parsing

IceConfig parseIceConfig(Map<String, dynamic> json) {
  final servers = <IceServer>[];
  for (final row in (json['servers'] as List<dynamic>? ?? const [])) {
    final map = Map<String, dynamic>.from(row as Map);
    final urls = [
      for (final url in (map['urls'] as List<dynamic>? ?? const []))
        url as String,
    ];
    if (urls.isEmpty) continue;
    servers.add(
      IceServer(
        urls: urls,
        username: map['username'] as String?,
        credential: map['credential'] as String?,
      ),
    );
  }
  // When the server does not say, hide the addresses: that is the safe side.
  return IceConfig(servers: servers, relayOnly: json['relay_only'] != false);
}

/// Asks the database first. When the relay is run by someone else, the answer
/// says so, and [askRelay] gets the password from there.
Future<IceConfig> loadIceConfig(
  Future<dynamic> Function() ask,
  Future<dynamic> Function() askRelay,
) async {
  var reply = Map<String, dynamic>.from(await ask() as Map);
  if (reply['managed'] == true) {
    reply = Map<String, dynamic>.from(await askRelay() as Map);
  }
  return parseIceConfig(reply);
}

/// Messages of a kind this app does not know are skipped.
List<Signal> parseSignals(List<dynamic> rows) {
  final signals = <Signal>[];
  for (final row in rows.cast<Map<String, dynamic>>()) {
    final kind = enumByName(SignalKind.values, row['kind']);
    final payload = row['payload'];
    if (kind == null || payload is! Map) continue;
    signals.add(
      Signal(
        id: (row['id'] as num).toInt(),
        kind: kind,
        payload: Map<String, dynamic>.from(payload),
      ),
    );
  }
  return signals;
}
