import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:voxora/data/account_parser.dart';
import 'package:voxora/data/backend.dart';
import 'package:voxora/data/matching.dart';
import 'package:voxora/models.dart';
import 'package:voxora/state/app_state.dart';

/// A server that lives in memory. It records what the app asked for and can be
/// told to fail, so the app's reaction can be tested without a network.
class FakeBackend implements Backend {
  FakeBackend({this.saved, this.matching});

  @override
  final MatchingApi? matching;

  /// What restore() finds. Null means a new person.
  AccountSnapshot? saved;

  /// When set, every call fails with this problem.
  BackendProblem? failWith;

  final log = <String>[];
  SetupRequest? lastSetup;

  @override
  bool get isRemote => true;

  @override
  AccountSnapshot? get preview => null;

  void _call(String what) {
    final problem = failWith;
    if (problem != null) throw BackendException(problem);
    log.add(what);
  }

  @override
  Future<AccountSnapshot?> restore() async {
    _call('restore');
    return saved;
  }

  @override
  Future<AccountSnapshot> createAccount(SetupRequest request) async {
    _call('create');
    lastSetup = request;
    return AccountSnapshot(
      name: request.name,
      age: request.age,
      language: request.language,
      balancePaise: 10000,
    );
  }

  @override
  Future<void> updateProfile({required String name, AgeRange? age}) async =>
      _call('profile:$name:${age?.band}');

  @override
  Future<void> savePreferences(ServerPreferences preferences) async => _call(
    'prefs:${preferences.role.name}:'
    '${(preferences.languages.map((l) => l.name).toList()..sort()).join(',')}:'
    '${(preferences.acceptedMoods.map((m) => m.name).toList()..sort()).join(',')}:'
    '${preferences.adviceGives.map((t) => t.name).join(',')}',
  );

  @override
  Future<void> saveAppLanguage(AppLanguage language) async =>
      _call('language:${language.name}');

  @override
  Future<void> setFavourite(Peer peer, {required bool on}) async =>
      _call('favourite:${peer.id}:$on');

  @override
  Future<void> setBlocked(Peer peer, {required bool blocked}) async =>
      _call('block:${peer.id}:$blocked');

  @override
  Future<void> report(Peer peer, ReportReason reason, {String? callId}) async =>
      _call('report:${peer.id}:${reason.name}:${callId ?? 'no call'}');

  @override
  Future<void> setDailyLimit(int paise) async => _call('limit:$paise');

  /// The ids of the top ups that were asked for, in order.
  final creditIds = <String>[];

  /// When set, only adding test credit fails, with this error.
  BackendException? creditError;

  @override
  Future<void> addTestCredit(int paise, {required String requestId}) async {
    creditIds.add(requestId);
    final error = creditError;
    if (error != null) throw error;
    _call('credit:$paise');
  }

  @override
  Future<void> deleteAccount() async => _call('delete');

  /// Tells the app that the server ended its sign-in.
  final lost = StreamController<void>.broadcast();

  @override
  Stream<void> get signInLost => lost.stream;

  /// What recoverAccount() brings back, or the problem it throws.
  AccountSnapshot? recovered;
  RecoveryProblem? recoverFails;

  @override
  Future<String> makeRecoveryCode() async {
    _call('code');
    return 'VOX-7K3M-Q9PD-2XRT';
  }

  @override
  Future<AccountSnapshot> recoverAccount(String code) async {
    log.add('recover:$code');
    final problem = recoverFails;
    if (problem != null) throw RecoveryException(problem);
    return recovered!;
  }
}

const arjun = Peer(id: 'p1', name: 'Arjun');

Future<AppState> signedUp(FakeBackend backend) async {
  final state = AppState(backend: backend)
    ..openSetup()
    ..setName('  নদী ')
    ..toggleAdult()
    ..toggleTerms()
    ..setOwnAge(AgeRange.from26)
    ..finishSetup(language: AppLanguage.hindi);
  await pumpEventQueue();
  return state;
}

void main() {
  group('setup with a real server', () {
    test('an age range is needed as well', () {
      final state = AppState(backend: FakeBackend())
        ..setName('নদী')
        ..toggleAdult()
        ..toggleTerms();
      expect(state.needsOwnAge, isTrue);
      expect(state.canFinishSetup, isFalse);
      state.setOwnAge(AgeRange.from18);
      expect(state.canFinishSetup, isTrue);
    });

    test('"all ages" is a search choice, not a person\'s age', () {
      final state = AppState(backend: FakeBackend())..setOwnAge(AgeRange.all);
      expect(state.ownAge, isNull);
    });

    test('the offline preview does not ask for an age', () {
      final state = AppState()
        ..setName('নদী')
        ..toggleAdult()
        ..toggleTerms();
      expect(state.needsOwnAge, isFalse);
      expect(state.canFinishSetup, isTrue);
    });

    test('the account is made on the server, then Home opens', () async {
      final backend = FakeBackend();
      final state = await signedUp(backend);
      expect(backend.log, ['create']);
      expect(backend.lastSetup?.name, 'নদী');
      expect(backend.lastSetup?.age.band, '26-35');
      expect(backend.lastSetup?.language, AppLanguage.hindi);
      expect(backend.lastSetup?.terms, termsVersion);
      expect(state.screen, AppScreen.home);
      expect(state.balancePaise, 10000);
      expect(state.setupBusy, isFalse);
    });

    test('Home does not open until the server has answered', () async {
      final backend = FakeBackend();
      final state = AppState(backend: backend)
        ..openSetup()
        ..setName('নদী')
        ..toggleAdult()
        ..toggleTerms()
        ..setOwnAge(AgeRange.from26)
        ..finishSetup();
      expect(state.setupBusy, isTrue);
      expect(state.screen, AppScreen.setup);
      // A second tap while waiting does nothing.
      state.finishSetup();
      await pumpEventQueue();
      expect(backend.log, ['create']);
      expect(state.screen, AppScreen.home);
    });

    test('with no internet the person stays on setup and can retry', () async {
      final backend = FakeBackend()..failWith = BackendProblem.offline;
      final state = await signedUp(backend);
      expect(state.screen, AppScreen.setup);
      expect(state.setupProblem, BackendProblem.offline);
      expect(state.setupBusy, isFalse);
      expect(state.name, 'নদী');

      backend.failWith = null;
      state.finishSetup();
      await pumpEventQueue();
      expect(state.setupProblem, isNull);
      expect(state.screen, AppScreen.home);
    });
  });

  test('a phone number is not a nickname', () {
    final state = AppState(backend: FakeBackend())
      ..toggleAdult()
      ..toggleTerms()
      ..setOwnAge(AgeRange.from26);
    for (final bad in ['98765 43210', '৯৮৭৬৫৪৩২১০', '९८७६५४३२१०']) {
      state.setName(bad);
      expect(state.canFinishSetup, isFalse, reason: bad);
    }
    state.setName('Riya 2001');
    expect(state.canFinishSetup, isTrue);
  });

  test('a call late last night was yesterday', () {
    final snapshot = parseAccount(
      account: {'exists': true},
      calls: [
        {
          'call_id': 'c1',
          'peer_id': 'p1',
          'peer_name': 'Arjun',
          'started_at': '2026-12-16T23:00:00+00:00',
        },
      ],
      walletEntries: const [],
      blocked: const [],
      favourites: const [],
      now: DateTime.utc(2026, 12, 17, 9),
    )!;
    expect(snapshot.calls.single.daysAgo, 1);
  });

  group('opening the app', () {
    test('a saved account goes straight to Home', () async {
      final backend = FakeBackend(
        saved: const AccountSnapshot(
          name: 'নদী',
          age: AgeRange.from26,
          balancePaise: 4200,
          favourites: [FavouriteEntry(arjun, mutual: true)],
          blocked: [Peer(id: 'p2', name: 'Mira')],
        ),
      );
      final state = AppState(backend: backend);
      final starting = state.start();
      expect(state.starting, isTrue);
      state.openSetup();
      expect(state.screen, AppScreen.welcome, reason: 'ignored while starting');
      await starting;
      expect(state.screen, AppScreen.home);
      expect(state.name, 'নদী');
      expect(state.balancePaise, 4200);
      expect(state.mutualFavourites, [arjun]);
      expect(state.isBlocked(const Peer(id: 'p2', name: 'Mira')), isTrue);
    });

    test('a new person stays on the welcome screen', () async {
      final state = AppState(backend: FakeBackend());
      await state.start();
      expect(state.screen, AppScreen.welcome);
      expect(state.starting, isFalse);
    });

    test('a server that cannot be reached leaves the welcome screen', () async {
      final backend = FakeBackend()..failWith = BackendProblem.offline;
      final state = AppState(backend: backend);
      await state.start();
      expect(state.screen, AppScreen.welcome);
      expect(state.starting, isFalse);
    });

    test('the saved choices and language come back', () async {
      AppLanguage? shown;
      final backend = FakeBackend(
        saved: const AccountSnapshot(
          balancePaise: 0,
          language: AppLanguage.english,
          preferences: ServerPreferences(
            languages: {SpokenLanguage.hindi},
            role: TalkRole.listen,
            acceptedMoods: {Mood.fun, Mood.sad},
            adviceGives: {AdviceTopic.family},
          ),
        ),
      );
      final state = AppState(backend: backend)
        ..onLanguageRestored = (l) => shown = l;
      await state.start();
      expect(shown, AppLanguage.english);
      expect(state.languages, {SpokenLanguage.hindi});
      expect(state.role, TalkRole.listen);
      expect(state.acceptedMoods, {Mood.fun, Mood.sad});
      expect(state.acceptsAdvice, isTrue);
      expect(state.adviceTopic, AdviceTopic.family);
    });
  });

  group('saving to the server', () {
    test('choices are sent as they change', () async {
      final backend = FakeBackend();
      final state = await signedUp(backend);
      backend.log.clear();
      state.setRole(TalkRole.listen);
      await pumpEventQueue();
      expect(backend.log.single, startsWith('prefs:listen:bangla:'));
      state.toggleAcceptedMood(Mood.sad);
      await pumpEventQueue();
      expect(backend.log.last, contains('adda,fun,heart,sad'));
    });

    test('agreeing to advice sends the topic', () async {
      final backend = FakeBackend();
      final state = await signedUp(backend);
      backend.log.clear();
      state
        ..setAdviceTopic(AdviceTopic.family)
        ..toggleAcceptsAdvice();
      await pumpEventQueue();
      expect(backend.log.last, endsWith(':family'));
    });

    test('favourites, blocks and reports go to the server', () async {
      final backend = FakeBackend();
      final state = await signedUp(backend);
      backend.log.clear();
      state.toggleFavourite(arjun);
      state.toggleFavourite(arjun);
      state.toggleBlock(arjun);
      state.toggleBlock(arjun);
      await pumpEventQueue();
      expect(backend.log, [
        'favourite:p1:true',
        'favourite:p1:false',
        'block:p1:true',
        'block:p1:false',
      ]);
    });

    test('a blocked person is not added as a favourite', () async {
      final backend = FakeBackend();
      final state = await signedUp(backend);
      state.toggleBlock(arjun);
      backend.log.clear();
      state.toggleFavourite(arjun);
      await pumpEventQueue();
      expect(backend.log, isEmpty);
      expect(state.isFavourite(arjun), isFalse);
    });

    test('a daily limit change is sent in paise', () async {
      final backend = FakeBackend();
      final state = await signedUp(backend);
      backend.log.clear();
      state.cycleDailyLimit();
      await pumpEventQueue();
      expect(backend.log.single, 'limit:10000');
    });

    test('the language is saved too', () async {
      final backend = FakeBackend();
      final state = await signedUp(backend);
      backend.log.clear();
      state.saveAppLanguage(AppLanguage.english);
      await pumpEventQueue();
      expect(backend.log.single, 'language:english');
    });

    test('changing the name later changes it on the server', () async {
      final backend = FakeBackend();
      final state = await signedUp(backend);
      backend.log.clear();
      state
        ..openTab(AppScreen.settings)
        ..openSetup()
        ..setName('Megh')
        ..finishSetup();
      await pumpEventQueue();
      expect(backend.log, contains('profile:Megh:26-35'));
      expect(backend.log, isNot(contains('create')));
      expect(state.screen, AppScreen.settings);
      expect(state.name, 'Megh');
    });

    test(
      'a failed save is remembered and the screen keeps the change',
      () async {
        final backend = FakeBackend();
        final state = await signedUp(backend);
        backend.failWith = BackendProblem.offline;
        state.toggleFavourite(arjun);
        await pumpEventQueue();
        expect(state.isFavourite(arjun), isTrue);
        expect(state.syncProblem, isTrue);

        backend.failWith = null;
        state.toggleFavourite(arjun);
        await pumpEventQueue();
        expect(state.syncProblem, isFalse);
      },
    );

    test('nothing is sent in the offline preview', () async {
      final state = AppState()
        ..toggleFavourite(arjun)
        ..setRole(TalkRole.listen);
      await pumpEventQueue();
      expect(state.syncProblem, isFalse);
    });
  });

  group('money with a real server', () {
    test('no money can be added while test credit is off', () async {
      final state = await signedUp(FakeBackend());
      final before = state.balancePaise;
      expect(state.canAddMoney, isFalse);
      state.addMoney();
      expect(state.balancePaise, before);
      expect(state.walletEntries, isEmpty);
    });

    test('the offline preview still adds sample money', () {
      final state = AppState();
      expect(state.canAddMoney, isTrue);
      final before = state.balancePaise;
      state.addMoney();
      expect(state.balancePaise, before + state.topUpRupees * 100);
    });
  });

  group('recovery code', () {
    test('a code is made only for an account, and forgotten after', () async {
      final none = AppState(backend: FakeBackend());
      await none.makeRecoveryCode();
      expect(none.recoveryCode, isNull);

      final backend = FakeBackend();
      final state = await signedUp(backend);
      await state.makeRecoveryCode();
      expect(state.recoveryCode, 'VOX-7K3M-Q9PD-2XRT');
      expect(backend.log, contains('code'));
      state.forgetRecoveryCode();
      expect(state.recoveryCode, isNull);
    });

    test('a code that cannot be made says so', () async {
      final backend = FakeBackend();
      final state = await signedUp(backend);
      backend.failWith = BackendProblem.offline;
      await state.makeRecoveryCode();
      expect(state.recoveryCode, isNull);
      expect(state.recoveryCodeFailed, isTrue);
      expect(state.recoveryCodeBusy, isFalse);
    });

    test('the right code brings the account to Home', () async {
      final backend = FakeBackend()
        ..recovered = const AccountSnapshot(
          name: 'নদী',
          age: AgeRange.from26,
          balancePaise: 4200,
          blocked: [Peer(id: 'p2', name: 'Mira')],
        );
      final state = AppState(backend: backend);
      await state.start();
      expect(await state.recoverAccount(' vox-7k3m-q9pd-2xrt '), isTrue);
      expect(backend.log.last, 'recover:vox-7k3m-q9pd-2xrt');
      expect(state.screen, AppScreen.home);
      expect(state.name, 'নদী');
      expect(state.balancePaise, 4200);
      expect(state.isBlocked(const Peer(id: 'p2', name: 'Mira')), isTrue);
      expect(state.recoveryBusy, isFalse);
    });

    test('a badly shaped code never reaches the server', () async {
      final backend = FakeBackend();
      final state = AppState(backend: backend);
      expect(await state.recoverAccount('VOX-1234'), isFalse);
      expect(state.recoveryProblem, RecoveryProblem.wrongCode);
      expect(backend.log.where((l) => l.startsWith('recover')), isEmpty);
      state.clearRecoveryProblem();
      expect(state.recoveryProblem, isNull);
    });

    test('a refused code keeps the welcome screen and says why', () async {
      final backend = FakeBackend()
        ..recoverFails = RecoveryProblem.tooManyTries;
      final state = AppState(backend: backend);
      await state.start();
      expect(await state.recoverAccount('VOX-7K3M-Q9PD-2XRT'), isFalse);
      expect(state.screen, AppScreen.welcome);
      expect(state.recoveryProblem, RecoveryProblem.tooManyTries);
      expect(state.recoveryBusy, isFalse);
    });

    test('a phone whose account moved goes back to Welcome and says why', () async {
      final backend = FakeBackend(
        saved: const AccountSnapshot(name: 'নদী', balancePaise: 4200),
      );
      final state = AppState(backend: backend);
      await state.start();
      expect(state.screen, AppScreen.home);
      backend.lost.add(null);
      await pumpEventQueue();
      expect(state.screen, AppScreen.welcome);
      expect(state.notice, MatchNotice.accountMoved);
      expect(state.name, isEmpty);
      expect(state.balancePaise, 0);
      expect(backend.log, isNot(contains('delete')), reason: 'nothing is closed on the server');
    });

    test('a lost sign-in without an account changes nothing', () async {
      final backend = FakeBackend();
      final state = AppState(backend: backend);
      await state.start();
      backend.lost.add(null);
      await pumpEventQueue();
      expect(state.screen, AppScreen.welcome);
      expect(state.notice, isNull);
    });

    test('nothing to recover in the offline preview', () async {
      expect(await AppState().recoverAccount('VOX-7K3M-Q9PD-2XRT'), isFalse);
    });

    test('the server answer and the code shape are read the same way', () {
      expect(recoveryProblemFor(404), RecoveryProblem.wrongCode);
      expect(recoveryProblemFor(400), RecoveryProblem.wrongCode);
      expect(recoveryProblemFor(429), RecoveryProblem.tooManyTries);
      expect(recoveryProblemFor(502), RecoveryProblem.failed);
      expect(looksLikeRecoveryCode('VOX-7K3M-Q9PD-2XRT'), isTrue);
      expect(looksLikeRecoveryCode('7k3m q9pd 2xrt'), isTrue);
      expect(looksLikeRecoveryCode('VOX-0O1I-Q9PD-2XRT'), isFalse);
      expect(looksLikeRecoveryCode(''), isFalse);
    });
  });

  group('deleting the account with a real server', () {
    test('nothing changes on the phone when the server says no', () async {
      final backend = FakeBackend();
      final state = await signedUp(backend);
      backend.failWith = BackendProblem.rejected;
      state.deleteAccount();
      await pumpEventQueue();
      expect(state.deleteFailed, isTrue);
      expect(state.name, 'নদী');
      expect(state.screen, AppScreen.home);
    });

    test('the phone is cleared once the server has closed it', () async {
      final backend = FakeBackend();
      final state = await signedUp(backend);
      backend.log.clear();
      state.deleteAccount();
      await pumpEventQueue();
      expect(backend.log, ['delete']);
      expect(state.screen, AppScreen.welcome);
      expect(state.name, isEmpty);
      expect(state.ownAge, isNull);
      expect(state.balancePaise, 0);
      expect(state.deleteFailed, isFalse);
    });
  });

  group('reading what the server sends', () {
    final account = {
      'exists': true,
      'display_name': 'Nadi',
      'age_band': '26-35',
      'status': 'active',
      'app_language': 'hi',
      'preferences': {
        'languages': ['bangla', 'english'],
        'gender': 'unspecified',
        'talk_role': 'listen',
        'accepted_moods': ['fun', 'sad', 'any'],
        'advice_gives': ['family'],
        'advice_takes': <String>[],
      },
      'wallet': {
        'balance_paise': 9550,
        'daily_limit_paise': 10000,
        'spent_today_paise': 450,
      },
    };

    AccountSnapshot parse(Map<String, dynamic> account) => parseAccount(
      account: account,
      calls: [
        {
          'call_id': 'c1',
          'peer_id': 'p1',
          'peer_name': 'Arjun',
          'subject_kind': 'mood',
          'subject': 'adda',
          'started_at': '2026-12-15T10:00:00+00:00',
          'connected_seconds': 270,
          'charge_paise': 450,
        },
        {
          'call_id': 'c2',
          'peer_id': 'p1',
          'peer_name': 'Arjun',
          'subject_kind': 'advice',
          'subject': 'family',
          'started_at': '2026-12-17T09:00:00+00:00',
          'connected_seconds': 60,
          'charge_paise': 100,
        },
      ],
      walletEntries: [
        {
          'id': 5,
          'kind': 'call_debit',
          'amount_paise': -450,
          'created_at': '2026-12-15T10:05:00+00:00',
          'peer_name': 'Arjun',
        },
        {
          'id': 1,
          'kind': 'test_credit',
          'amount_paise': 10000,
          'created_at': '2026-12-10T10:00:00+00:00',
          'peer_name': null,
        },
      ],
      blocked: [
        {'peer_id': 'p2', 'peer_name': 'Mira'},
      ],
      favourites: [
        {'peer_id': 'p1', 'peer_name': 'Arjun', 'mutual': true},
        {'peer_id': 'p3', 'peer_name': 'Dev', 'mutual': false},
      ],
      now: DateTime.utc(2026, 12, 17, 10),
    )!;

    test('the profile, choices and wallet', () {
      final snapshot = parse(account);
      expect(snapshot.name, 'Nadi');
      expect(snapshot.age, AgeRange.from26);
      expect(snapshot.status, AccountStatus.active);
      expect(snapshot.language, AppLanguage.hindi);
      expect(snapshot.balancePaise, 9550);
      expect(snapshot.dailyLimitPaise, 10000);
      expect(snapshot.spentTodayPaise, 450);
      final prefs = snapshot.preferences!;
      expect(prefs.languages, {SpokenLanguage.bangla, SpokenLanguage.english});
      expect(prefs.role, TalkRole.listen);
      expect(prefs.acceptedMoods, {Mood.fun, Mood.sad});
      expect(prefs.adviceGives, {AdviceTopic.family});
    });

    test('calls, wallet entries, blocks and favourites', () {
      final snapshot = parse(account);
      expect(snapshot.calls.first.subject, const CallSubject.mood(Mood.adda));
      expect(snapshot.calls.first.seconds, 270);
      expect(snapshot.calls.first.chargePaise, 450);
      expect(snapshot.calls.first.daysAgo, 2);
      expect(
        snapshot.calls.last.subject,
        CallSubject.advice(AdviceTopic.family),
      );
      expect(snapshot.calls.last.daysAgo, 0);
      expect(snapshot.walletEntries.first.paise, -450);
      expect(snapshot.walletEntries.first.peer?.name, 'Arjun');
      expect(snapshot.walletEntries.last.peer, isNull);
      expect(snapshot.blocked.single.name, 'Mira');
      expect(snapshot.favourites.map((f) => f.mutual), [true, false]);
    });

    test('no profile yet means no account', () {
      expect(
        parseAccount(
          account: {'exists': false},
          calls: [],
          walletEntries: [],
          blocked: [],
          favourites: [],
        ),
        isNull,
      );
    });

    test('an unknown status is treated as paused, never as active', () {
      final snapshot = parse({...account, 'status': 'something-new'});
      expect(snapshot.status, AccountStatus.suspended);
    });

    test('a person always keeps at least one language', () {
      final snapshot = parse({
        ...account,
        'preferences': {'languages': <String>[], 'talk_role': 'both'},
      });
      expect(snapshot.preferences!.languages, {SpokenLanguage.bangla});
    });

    test('every report reason has a category the database accepts', () {
      const allowed = {
        'abuse',
        'money',
        'fraud',
        'private_info',
        'harmful_advice',
        'fake_expert',
        'self_harm',
        'underage',
      };
      for (final reason in ReportReason.values) {
        expect(allowed, contains(reportCategory(reason)));
      }
    });

    test('age ranges map to what the database stores', () {
      expect(AgeRange.all.band, isNull);
      for (final age in AgeRange.values.where((a) => a != AgeRange.all)) {
        expect(ageFromBand(age.band), age);
      }
      expect(ageFromBand('10-12'), isNull);
    });

    test('app languages map to the codes the database accepts', () {
      expect(
        [for (final l in AppLanguage.values) appLanguageCode(l)],
        ['bn', 'hi', 'en'],
      );
    });
  });
}
