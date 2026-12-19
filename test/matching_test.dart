import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:voxora/data/backend.dart';
import 'package:voxora/data/matching.dart';
import 'package:voxora/models.dart';
import 'package:voxora/state/app_state.dart';

import 'backend_test.dart' show FakeBackend;

/// A matching server in memory. The test decides what it says next.
class FakeMatching implements MatchingApi {
  LiveState now = const LiveState();
  final log = <String>[];

  /// When set, everything except a poll fails like this.
  BackendProblem? failWith;
  bool offline = false;
  bool favouriteFree = true;
  bool ringStillThere = true;
  Map<String, PeerState> states = {};
  MatchRequest? lastRequest;

  /// When set, polls wait for it. Used to make replies cross with taps.
  Completer<void>? hold;

  void _call(String what) {
    if (offline) throw const BackendException(BackendProblem.offline);
    final problem = failWith;
    if (problem != null) throw BackendException(problem);
    log.add(what);
  }

  @override
  Future<LiveState> sync() async {
    if (offline) throw const BackendException(BackendProblem.offline);
    log.add('sync');
    final answer = now;
    await hold?.future;
    return answer;
  }

  @override
  Future<void> setOnline(bool online) async => _call('online:$online');

  @override
  Future<void> startSearch(MatchRequest request) async {
    _call('search');
    lastRequest = request;
  }

  @override
  Future<void> cancelSearch() async => _call('cancel');

  @override
  Future<bool> callFavourite(Peer peer) async {
    _call('favourite:${peer.id}');
    return favouriteFree;
  }

  @override
  Future<bool> respond(String requestId, {required bool accept}) async {
    _call('respond:$requestId:$accept');
    return accept && ringStillThere;
  }

  @override
  Future<void> endCall(String callId) async => _call('end:$callId');

  @override
  Future<Map<String, PeerState>> favouriteStates() async {
    _call('states');
    return states;
  }

  @override
  Future<void> registerPush(String token) async => _call('push:$token');

  List<String> get taps => log.where((l) => l != 'sync').toList();
}

const mira = Peer(id: 'p9', name: 'Mira');
const heart = CallSubject.mood(Mood.heart);

LiveSearch search(SearchStatus status, {bool nobody = false, Peer? peer}) =>
    LiveSearch(
      id: 's1',
      status: status,
      subject: heart,
      nobody: nobody,
      peer: peer,
    );

const ring = IncomingCall(
  peer: mira,
  subject: CallSubject.mood(Mood.adda),
  callerRole: TalkRole.talk,
  requestId: 'r1',
  secondsLeft: 18,
);

const talking = LiveCall(id: 'c1', peer: mira, subject: heart, seconds: 0);

Future<void> pass(AppState state, int seconds) async {
  for (var i = 0; i < seconds; i++) {
    state.tick();
    await pumpEventQueue();
  }
}

Future<(AppState, FakeMatching, FakeBackend)> opened({
  AccountSnapshot account = const AccountSnapshot(
    name: 'নদী',
    balancePaise: 10000,
    favourites: [FavouriteEntry(mira, mutual: true)],
  ),
  LiveState? now,
}) async {
  final server = FakeMatching();
  if (now != null) server.now = now;
  final backend = FakeBackend(saved: account, matching: server);
  final state = AppState(backend: backend);
  await state.start();
  await pumpEventQueue();
  server.log.clear();
  return (state, server, backend);
}

Future<(AppState, FakeMatching, FakeBackend)> inACall() async {
  final all = await opened();
  all.$1.findByMood();
  all.$2.now = const LiveState(call: talking);
  await pumpEventQueue();
  expect(all.$1.screen, AppScreen.call);
  all.$2.log.clear();
  return all;
}

void main() {
  group('searching', () {
    test('search, ring, talk, as the server says', () async {
      final (state, server, _) = await opened();
      state
        ..setMood(Mood.heart)
        ..setRole(TalkRole.talk);
      server.now = LiveState(search: search(SearchStatus.searching));
      state.findByMood();
      expect(state.screen, AppScreen.search);
      await pumpEventQueue();
      expect(server.taps, ['search']);
      expect(server.lastRequest?.subject, heart);

      server.now = LiveState(search: search(SearchStatus.ringing, peer: mira));
      await pass(state, 2);
      expect(state.screen, AppScreen.outgoing);
      expect(state.peer, mira);

      server.now = const LiveState(call: talking);
      await pass(state, 2);
      expect(state.screen, AppScreen.call);
      expect(state.inCall, isTrue);
      expect(state.peer, mira);
    });

    test('no sample person ever appears', () async {
      final (state, server, _) = await opened();
      server.now = LiveState(search: search(SearchStatus.searching));
      state.findByMood();
      await pass(state, 120);
      expect(state.screen, AppScreen.search);
      server.now = const LiveState(online: true);
      state
        ..cancelSearch()
        ..toggleOnline();
      await pass(state, 120);
      expect(state.screen, AppScreen.home);
      expect(state.incoming, isNull);
    });

    test('a decline goes back to searching', () async {
      final (state, server, _) = await opened();
      server.now = LiveState(search: search(SearchStatus.ringing, peer: mira));
      state.findByMood();
      await pumpEventQueue();
      expect(state.screen, AppScreen.outgoing);
      server.now = LiveState(
        search: search(SearchStatus.searching, nobody: true),
      );
      await pass(state, 2);
      expect(state.screen, AppScreen.search);
      expect(state.nobodyFound, isTrue);
      expect(state.searchStopped, isFalse);
      expect(state.peer, isNull);
    });

    test('what is being widened is shown', () async {
      final (state, server, _) = await opened();
      server.now = const LiveState(
        search: LiveSearch(
          id: 's1',
          status: SearchStatus.searching,
          subject: heart,
          widened: {Expansion.age},
        ),
      );
      state.findByMood();
      await pumpEventQueue();
      expect(state.activeExpansions, {Expansion.age});
    });

    test('a search that has ended offers to search again', () async {
      final (state, server, _) = await opened();
      server.now = LiveState(search: search(SearchStatus.stopped));
      state.findByMood();
      await pumpEventQueue();
      expect(state.screen, AppScreen.search);
      expect(state.searchStopped, isTrue);
      state.searchAgain();
      expect(state.searchStopped, isFalse);
    });

    test('cancel wins over a reply that was already on its way', () async {
      final (state, server, _) = await opened();
      server.now = LiveState(search: search(SearchStatus.searching));
      state.findByMood();
      await pumpEventQueue();

      // A poll leaves, and its answer "ringing" is slow to arrive.
      server
        ..now = LiveState(search: search(SearchStatus.ringing, peer: mira))
        ..hold = Completer<void>();
      state
        ..tick()
        ..tick();
      await pumpEventQueue();
      state.cancelSearch();
      server.now = LiveState(search: search(SearchStatus.cancelled));
      server.hold!.complete();
      server.hold = null;
      await pumpEventQueue();
      expect(state.screen, AppScreen.home);
      expect(server.taps, ['search', 'cancel']);
      await pass(state, 30);
      expect(state.screen, AppScreen.home);
    });

    test('taps reach the server in the order they were made', () async {
      final (state, server, _) = await opened();
      state
        ..findByMood()
        ..cancelSearch()
        ..findByMood()
        ..cancelSearch();
      await pumpEventQueue();
      expect(server.taps, ['search', 'cancel', 'search', 'cancel']);
      expect(state.screen, AppScreen.home);
    });

    test('without internet the search does not pretend to run', () async {
      final (state, server, _) = await opened();
      server.offline = true;
      state.findByMood();
      await pumpEventQueue();
      expect(state.screen, AppScreen.home);
      expect(state.notice, MatchNotice.noConnection);
      server.offline = false;
      await pass(state, 30);
      expect(state.notice, isNull);
    });

    test('refused for money: the wallet opens', () async {
      final (state, server, backend) = await opened();
      server.failWith = BackendProblem.rejected;
      backend.saved = const AccountSnapshot(name: 'নদী', balancePaise: 40);
      state.findByMood();
      await pumpEventQueue();
      expect(state.screen, AppScreen.wallet);
      expect(state.walletNotice, WalletNotice.needMoney);
      expect(state.balancePaise, 40);
    });

    test('a paused account goes home', () async {
      final (state, server, _) = await opened();
      server.now = LiveState(search: search(SearchStatus.searching));
      state.findByMood();
      await pumpEventQueue();
      server.now = LiveState(
        status: AccountStatus.suspended,
        search: search(SearchStatus.cancelled),
      );
      await pass(state, 2);
      expect(state.screen, AppScreen.home);
      expect(state.callsAllowed, isFalse);
    });

    test('a search still running on the server is picked up again', () async {
      final (state, _, _) = await opened(
        now: LiveState(search: search(SearchStatus.searching)),
      );
      expect(state.screen, AppScreen.search);
      expect(state.subject, heart);
    });

    test('an old finished search is not shown', () async {
      final (state, _, _) = await opened(
        now: LiveState(search: search(SearchStatus.stopped)),
      );
      expect(state.screen, AppScreen.home);
    });
  });

  group('incoming calls', () {
    test('online is sent, and a ring opens the incoming screen', () async {
      final (state, server, _) = await opened();
      state.toggleOnline();
      server.now = const LiveState(online: true, incoming: ring);
      await pumpEventQueue();
      expect(server.taps, ['online:true']);
      expect(state.screen, AppScreen.incoming);
      expect(state.peer, mira);
      expect(state.secondsToAnswer, 18);
      state.tick();
      expect(state.secondsToAnswer, 17);
    });

    test('answering opens the call the server made', () async {
      final (state, server, _) = await opened(
        now: const LiveState(online: true, incoming: ring),
      );
      expect(state.screen, AppScreen.incoming);
      state
        ..accept()
        ..accept();
      server.now = const LiveState(online: true, call: talking);
      await pumpEventQueue();
      expect(server.taps, ['respond:r1:true']);
      expect(state.screen, AppScreen.call);
    });

    test('answering too late says the call is gone', () async {
      final (state, server, _) = await opened(
        now: const LiveState(online: true, incoming: ring),
      );
      server
        ..ringStillThere = false
        ..now = const LiveState(online: true);
      state.accept();
      await pumpEventQueue();
      expect(state.screen, AppScreen.home);
      expect(state.notice, MatchNotice.callGone);
      expect(state.inCall, isFalse);
    });

    test('the caller gives up: the ring stops', () async {
      final (state, server, _) = await opened(
        now: const LiveState(online: true, incoming: ring),
      );
      server.now = const LiveState(online: true);
      await pass(state, 2);
      expect(state.screen, AppScreen.home);
      expect(state.notice, MatchNotice.callGone);
    });

    test('a declined call does not come back, the next one does', () async {
      final (state, server, _) = await opened(
        now: const LiveState(online: true, incoming: ring),
      );
      state.decline();
      await pumpEventQueue();
      expect(server.taps, ['respond:r1:false']);
      await pass(state, 6);
      expect(state.screen, AppScreen.home);
      server.now = const LiveState(
        online: true,
        incoming: IncomingCall(peer: mira, subject: heart, requestId: 'r2'),
      );
      await pass(state, 3);
      expect(state.screen, AppScreen.incoming);
    });

    test('the switch goes back when the server cannot be reached', () async {
      final (state, server, _) = await opened();
      server.offline = true;
      state.toggleOnline();
      expect(state.online, isTrue);
      await pumpEventQueue();
      expect(state.online, isFalse);
      expect(state.notice, MatchNotice.noConnection);
    });

    test('the server takes someone offline', () async {
      final (state, server, _) = await opened(
        now: const LiveState(online: true),
      );
      expect(state.online, isTrue);
      server.now = const LiveState();
      await pass(state, 3);
      expect(state.online, isFalse);
    });
  });

  group('during a call', () {
    test('hanging up is sent once and shows the receipt', () async {
      final (state, server, _) = await inACall();
      await pass(state, 2);
      state.endCall();
      server.now = const LiveState();
      state.endCall();
      await pumpEventQueue();
      expect(state.screen, AppScreen.receipt);
      expect(server.taps, ['end:c1']);
      expect(state.calls.first.peer, mira);
      expect(state.calls.first.seconds, 2);
    });

    test('a silent test call is free', () async {
      final (state, server, _) = await inACall();
      expect(state.voiceReady, isFalse);
      await pass(state, 700);
      expect(state.inCall, isTrue);
      expect(state.callChargePaise, 0);
      state.endCall();
      server.now = const LiveState();
      await pumpEventQueue();
      expect(state.balancePaise, 10000);
      expect(state.walletEntries, isEmpty);
    });

    test('the other person hangs up', () async {
      final (state, server, _) = await inACall();
      server.now = const LiveState();
      await pass(state, 3);
      expect(state.inCall, isFalse);
      expect(state.screen, AppScreen.receipt);
      expect(server.taps, isEmpty);
    });

    test('a report being written is not taken away', () async {
      final (state, server, backend) = await inACall();
      state
        ..openProblem()
        ..setReportReason(ReportReason.abuse);
      server.now = const LiveState();
      await pass(state, 3);
      expect(state.inCall, isFalse);
      expect(state.screen, AppScreen.problem);
      state.sendReport();
      await pumpEventQueue();
      expect(backend.log, contains('report:p9:abuse:c1'));
      state.goBack();
      expect(state.screen, AppScreen.receipt);
    });

    test('a hang-up that did not arrive is sent again', () async {
      final (state, server, _) = await inACall();
      server.failWith = BackendProblem.offline;
      state.endCall();
      await pumpEventQueue();
      expect(state.screen, AppScreen.receipt);
      server.failWith = null;
      await pass(state, 31);
      expect(server.taps, ['end:c1']);
      expect(state.inCall, isFalse);
      expect(state.screen, AppScreen.receipt);
    });

    test('the clock follows the server', () async {
      final (state, server, _) = await inACall();
      server.now = const LiveState(
        call: LiveCall(id: 'c1', peer: mira, subject: heart, seconds: 90),
      );
      await pass(state, 3);
      expect(state.callSeconds, 90);
    });

    test('the app was closed during a call: it comes back', () async {
      final (state, _, _) = await opened(
        now: const LiveState(
          call: LiveCall(id: 'c1', peer: mira, subject: heart, seconds: 42),
        ),
      );
      expect(state.screen, AppScreen.call);
      expect(state.callSeconds, 42);
    });

    test('end, block and report reaches the server with the call', () async {
      final (state, server, backend) = await inACall();
      state.endBlockReport();
      server.now = const LiveState();
      await pumpEventQueue();
      expect(backend.log, containsAll(['report:p9:abuse:c1', 'block:p9:true']));
      expect(server.taps, ['end:c1']);
    });
  });

  group('changes the network lost', () {
    test('a block is sent again when the server answers', () async {
      final (state, server, backend) = await opened();
      backend.failWith = BackendProblem.offline;
      server.offline = true;
      state.toggleBlock(mira);
      await pumpEventQueue();
      expect(state.isBlocked(mira), isTrue);
      expect(state.saveNotice, MatchNotice.savedLater);

      backend.failWith = null;
      server.offline = false;
      state.wake();
      await pumpEventQueue();
      expect(backend.log, contains('block:p9:true'));
      expect(state.saveNotice, isNull);
    });

    test('only the newest change is sent', () async {
      final (state, server, backend) = await opened();
      backend.failWith = BackendProblem.offline;
      state
        ..toggleBlock(mira)
        ..toggleBlock(mira);
      await pumpEventQueue();
      backend.failWith = null;
      state.wake();
      await pumpEventQueue();
      expect(backend.log.where((l) => l.startsWith('block:')), [
        'block:p9:false',
      ]);
      expect(server.offline, isFalse);
    });

    test('what the server refused is said and not sent again', () async {
      final (state, _, backend) = await opened();
      backend.failWith = BackendProblem.rejected;
      state.toggleBlock(mira);
      await pumpEventQueue();
      expect(state.saveNotice, MatchNotice.notSaved);
      backend.failWith = null;
      state.wake();
      await pumpEventQueue();
      expect(backend.log, isNot(contains('block:p9:true')));
    });

    test('a saved account is found once the internet is back', () async {
      final backend = FakeBackend(
        saved: const AccountSnapshot(name: 'নদী', balancePaise: 10000),
        matching: FakeMatching(),
      )..failWith = BackendProblem.offline;
      final state = AppState(backend: backend);
      await state.start();
      expect(state.screen, AppScreen.welcome);
      expect(state.notice, MatchNotice.noConnection);
      backend.failWith = null;
      for (var i = 0; i < 5; i++) {
        state.tick();
      }
      await pumpEventQueue();
      expect(state.screen, AppScreen.home);
      expect(state.name, 'নদী');
    });

    test('one call is reported once', () async {
      final (state, _, backend) = await inACall();
      state
        ..openProblem()
        ..setReportReason(ReportReason.fraud)
        ..sendReport()
        ..endBlockReport();
      await pumpEventQueue();
      expect(backend.log.where((l) => l.startsWith('report:')), [
        'report:p9:fraud:c1',
      ]);
    });
  });

  group('favourites', () {
    test('free, busy and offline come from the server', () async {
      final (state, server, _) = await opened();
      expect(state.stateOf(mira), PeerState.offline);
      server.states = {'p9': PeerState.busy};
      state.openTab(AppScreen.favourites);
      await pumpEventQueue();
      expect(state.stateOf(mira), PeerState.busy);
      server.states = {'p9': PeerState.free};
      await pass(state, 8);
      expect(state.stateOf(mira), PeerState.free);
    });

    test('someone who is not free is said so kindly', () async {
      final (state, server, _) = await opened();
      server.favouriteFree = false;
      state
        ..openTab(AppScreen.favourites)
        ..callFavourite(mira);
      expect(state.screen, AppScreen.outgoing);
      await pumpEventQueue();
      expect(state.screen, AppScreen.favourites);
      expect(state.notice, MatchNotice.favouriteNotFree);
    });

    test('a declined favourite call returns to favourites', () async {
      final (state, server, _) = await opened();
      server.now = LiveState(search: search(SearchStatus.ringing, peer: mira));
      state.callFavourite(mira);
      await pumpEventQueue();
      expect(state.screen, AppScreen.outgoing);
      server.now = const LiveState(
        search: LiveSearch(
          id: 's1',
          status: SearchStatus.stopped,
          subject: heart,
          direct: true,
        ),
      );
      await pass(state, 2);
      expect(state.screen, AppScreen.favourites);
      expect(state.notice, MatchNotice.favouriteNotFree);
    });
  });

  group('background and push', () {
    test('a closed app stops polling, so the server uses push', () async {
      final (state, server, _) = await opened(
        now: const LiveState(online: true),
      );
      state.setForeground(false);
      await pass(state, 60);
      expect(server.log, isEmpty);
      server.now = const LiveState(online: true, incoming: ring);
      state.setForeground(true);
      await pumpEventQueue();
      expect(state.screen, AppScreen.incoming);
    });

    test('a call keeps the line open in the background', () async {
      final (state, server, _) = await inACall();
      state.setForeground(false);
      await pass(state, 6);
      expect(server.log, contains('sync'));
    });

    test('the push address is asked for only when going online', () async {
      final (state, server, _) = await opened();
      var asked = 0;
      state.pushToken = () async {
        asked++;
        return 'abc';
      };
      await pass(state, 60);
      expect(asked, 0);
      server.now = const LiveState(online: true);
      state.toggleOnline();
      await pumpEventQueue();
      expect(asked, 1);
      expect(server.taps, ['online:true', 'push:abc']);
    });

    test('saying no to notifications changes nothing else', () async {
      final (state, server, _) = await opened();
      state.pushToken = () async => null;
      server.now = const LiveState(online: true);
      state.toggleOnline();
      await pumpEventQueue();
      expect(server.taps, ['online:true']);
      expect(state.online, isTrue);
    });
  });

  test('a lost connection is noticed, and forgotten when it is back', () async {
    final (state, server, _) = await opened(now: const LiveState(online: true));
    server.offline = true;
    await pass(state, 3);
    expect(state.connectionLost, isFalse);
    await pass(state, 3);
    expect(state.connectionLost, isTrue);
    server.offline = false;
    await pass(state, 3);
    expect(state.connectionLost, isFalse);
  });

  test('leaving the receipt brings the server\'s records', () async {
    final (state, server, backend) = await inACall();
    state.endCall();
    server.now = const LiveState();
    await pumpEventQueue();
    backend.saved = const AccountSnapshot(name: 'নদী', balancePaise: 9000);
    state.goBack();
    await pumpEventQueue();
    expect(state.balancePaise, 9000);
  });

  test('after deleting the account the app is silent', () async {
    final (state, server, _) = await opened(now: const LiveState(online: true));
    state.deleteAccount();
    await pumpEventQueue();
    server.log.clear();
    await pass(state, 60);
    expect(server.log, isEmpty);
    expect(state.screen, AppScreen.welcome);
    expect(state.ownGender, OwnGender.unspecified);
  });

  group('reading what the server sends', () {
    test('a quiet poll', () {
      final live = parseLive({
        'account_status': 'active',
        'online': false,
        'search': null,
        'incoming': null,
        'call': null,
      });
      expect(live.status, AccountStatus.active);
      expect(live.search, isNull);
      expect(live.incoming, isNull);
      expect(live.call, isNull);
    });

    test('search, ring and call', () {
      final live = parseLive({
        'account_status': 'restricted',
        'online': true,
        'search': {
          'id': 's1',
          'status': 'ringing',
          'direct': true,
          'widened': ['age'],
          'nobody': false,
          'peer_id': 'p9',
          'peer_name': 'Mira',
          'mood': null,
          'advice_topic': 'family',
          'advice_side': 'take',
        },
        'incoming': {
          'request_id': 'r1',
          'peer_id': 'p9',
          'peer_name': 'Mira',
          'mood': null,
          'advice_topic': 'social',
          'advice_side': 'give',
          'caller_role': 'listen',
          'seconds_left': -1,
        },
        'call': {
          'id': 'c1',
          'peer_id': 'p9',
          'peer_name': 'Mira',
          'subject_kind': 'mood',
          'subject': 'lonely',
          'seconds': 12,
        },
      });
      expect(live.status, AccountStatus.restricted);
      expect(live.search!.status, SearchStatus.ringing);
      expect(live.search!.direct, isTrue);
      expect(live.search!.widened, {Expansion.age});
      expect(live.search!.peer!.name, 'Mira');
      expect(
        live.search!.subject,
        const CallSubject.advice(AdviceTopic.family),
      );
      expect(live.incoming!.adviceSide, AdviceSide.give);
      expect(live.incoming!.callerRole, TalkRole.listen);
      expect(live.incoming!.secondsLeft, 0);
      expect(live.call!.subject, const CallSubject.mood(Mood.lonely));
      expect(live.call!.seconds, 12);
    });

    test('a status this version does not know counts as paused', () {
      expect(
        parseLive({'account_status': 'new-thing'}).status,
        AccountStatus.suspended,
      );
    });
  });

  test('a search is sent the way start_search() expects it', () {
    MatchRequest request(CallSubject subject) => MatchRequest(
      subject: subject,
      role: TalkRole.talk,
      adviceSide: AdviceSide.give,
      languages: {SpokenLanguage.bangla},
      age: AgeRange.from36,
      partner: PartnerGender.female,
      blockedIds: {'never sent'},
      smart: true,
      mayWiden: {Expansion.language},
      continuous: false,
    );
    expect(searchParams(request(heart)), {
      'p_mood': 'heart',
      'p_advice_topic': null,
      'p_advice_side': null,
      'p_role': 'talk',
      'p_languages': ['bangla'],
      'p_age': '36+',
      'p_partner': 'female',
      'p_smart': true,
      'p_expansions': ['language'],
      'p_continuous': false,
    });
    final advice = searchParams(
      request(const CallSubject.advice(AdviceTopic.social)),
    );
    expect(advice['p_mood'], isNull);
    expect(advice['p_advice_topic'], 'social');
    expect(advice['p_advice_side'], 'give');
  });
}
