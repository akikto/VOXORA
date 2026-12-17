import '../models.dart';
import 'account_parser.dart';
import 'backend.dart';

// Finding people, ringing and the state of a call, as the server sees it.
// The types and the parsing have no network code, so they can be tested
// without a server.

/// Where a search stands on the server.
enum SearchStatus {
  searching,
  ringing,
  matched,
  cancelled,
  expired,
  stopped;

  bool get isActive => this == searching || this == ringing;
}

/// The person's own latest search.
class LiveSearch {
  const LiveSearch({
    required this.id,
    required this.status,
    required this.subject,
    this.direct = false,
    this.widened = const {},
    this.nobody = false,
    this.peer,
  });

  final String id;
  final SearchStatus status;
  final CallSubject subject;

  /// True for a call to one favourite. It is never passed on to others.
  final bool direct;

  /// What Smart Matching is widening right now.
  final Set<Expansion> widened;

  /// Everyone who fits has been tried. The search still goes on.
  final bool nobody;

  /// Whose phone is ringing.
  final Peer? peer;
}

class LiveCall {
  const LiveCall({
    required this.id,
    required this.peer,
    required this.subject,
    required this.seconds,
    this.isCaller = false,
    this.connected = false,
    this.connectedSeconds = 0,
    this.rate,
    this.moneySecondsLeft,
  });

  final String id;
  final Peer peer;
  final CallSubject subject;

  /// Seconds since the call was answered, by the server's clock.
  final int seconds;

  /// True when this person started the call, so their phone makes the WebRTC
  /// offer and the other phone answers.
  final bool isCaller;

  /// Both phones hear each other now.
  final bool connected;

  /// Seconds with sound on both phones, by the server's clock. Only this time
  /// is ever charged (P5).
  final int connectedSeconds;

  /// What this call costs. Null when it is free.
  final TalkRate? rate;

  /// How much longer this person's own money and daily limit last, by the
  /// server's count. Null when the call is free.
  final int? moneySecondsLeft;
}

/// The answer to one poll.
class LiveState {
  const LiveState({
    this.status = AccountStatus.active,
    this.online = false,
    this.search,
    this.incoming,
    this.call,
    this.rate,
  });

  final AccountStatus status;
  final bool online;
  final LiveSearch? search;
  final IncomingCall? incoming;
  final LiveCall? call;

  /// What a new call costs now. Null when the server did not say.
  final TalkRate? rate;
}

/// Everything the app can ask of the matching server. Each call throws a
/// BackendException when it does not work.
abstract interface class MatchingApi {
  /// Tells the server the app is open and returns what is going on.
  Future<LiveState> sync();

  Future<void> setOnline(bool online);

  Future<void> startSearch(MatchRequest request);

  Future<void> cancelSearch();

  /// Rings one favourite. False means that person cannot be reached now.
  Future<bool> callFavourite(Peer peer);

  /// Answers or declines. False means that no call started.
  Future<bool> respond(String requestId, {required bool accept});

  Future<void> endCall(String callId);

  /// Only people who have added each other are in the answer.
  Future<Map<String, PeerState>> favouriteStates();

  /// Lets the server wake this phone for an incoming call.
  Future<void> registerPush(String token);
}

// ---------------------------------------------------------------- Parsing

Peer? _peer(Map<String, dynamic> row) => row['peer_id'] == null
    ? null
    : Peer(id: row['peer_id'] as String, name: row['peer_name'] as String);

CallSubject _subject(Map<String, dynamic> row) {
  final topic = row['advice_topic'];
  return topic != null
      ? parseSubject('advice', topic)
      : parseSubject('mood', row['mood']);
}

int _seconds(Object? value) {
  final seconds = (value as num?)?.toInt() ?? 0;
  return seconds < 0 ? 0 : seconds;
}

LiveState parseLive(Map<String, dynamic> json) {
  Map<String, dynamic>? part(String name) =>
      (json[name] as Map?)?.cast<String, dynamic>();
  final search = part('search');
  final ring = part('incoming');
  final call = part('call');
  final rate = part('rate');
  return LiveState(
    status:
        enumByName(AccountStatus.values, json['account_status']) ??
        AccountStatus.suspended,
    online: json['online'] == true,
    search: search == null
        ? null
        : LiveSearch(
            id: search['id'] as String,
            status:
                enumByName(SearchStatus.values, search['status']) ??
                SearchStatus.stopped,
            subject: _subject(search),
            direct: search['direct'] == true,
            widened: enumSet(Expansion.values, search['widened']),
            nobody: search['nobody'] == true,
            peer: _peer(search),
          ),
    incoming: ring == null
        ? null
        : IncomingCall(
            requestId: ring['request_id'] as String,
            peer: _peer(ring)!,
            subject: _subject(ring),
            callerRole:
                enumByName(TalkRole.values, ring['caller_role']) ??
                TalkRole.both,
            adviceSide:
                enumByName(AdviceSide.values, ring['advice_side']) ??
                AdviceSide.take,
            secondsLeft: _seconds(ring['seconds_left']),
          ),
    call: call == null
        ? null
        : LiveCall(
            id: call['id'] as String,
            peer: _peer(call)!,
            subject: parseSubject(call['subject_kind'], call['subject']),
            seconds: _seconds(call['seconds']),
            isCaller: call['caller'] == true,
            connected: call['connected'] == true,
            connectedSeconds: _seconds(call['connected_seconds']),
            rate: parseRate(call['rate_paise'], call['rate_seconds']),
            moneySecondsLeft: call['money_seconds_left'] == null
                ? null
                : _seconds(call['money_seconds_left']),
          ),
    rate: rate == null ? null : parseRate(rate['paise'], rate['seconds']),
  );
}

Map<String, PeerState> parsePeerStates(List<dynamic> rows) => {
  for (final row in rows.cast<Map<String, dynamic>>())
    row['peer_id'] as String:
        enumByName(PeerState.values, row['state']) ?? PeerState.offline,
};

/// What start_search() expects. The role and languages are the caller's own
/// choice for this search. Blocks are applied by the server itself.
Map<String, dynamic> searchParams(MatchRequest request) {
  final topic = request.subject.topic;
  return {
    'p_mood': topic == null ? (request.subject.mood ?? Mood.any).name : null,
    'p_advice_topic': topic?.name,
    'p_advice_side': topic == null ? null : request.adviceSide.name,
    'p_role': request.role.name,
    'p_languages': [for (final l in request.languages) l.name],
    'p_age': request.age.band ?? 'all',
    'p_partner': request.partner.name,
    'p_smart': request.smart,
    'p_expansions': [for (final e in request.mayWiden) e.name],
    'p_continuous': request.continuous,
  };
}
