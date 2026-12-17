import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:voxora/data/account_parser.dart';
import 'package:voxora/data/backend.dart';
import 'package:voxora/data/calling.dart';
import 'package:voxora/data/matching.dart';
import 'package:voxora/models.dart';
import 'package:voxora/state/app_state.dart';

import 'backend_test.dart' show FakeBackend;
import 'matching_test.dart' show heart, mira, pass;
import 'voice_test.dart' show FakeAudio, FakeVoiceServer;

// P5: money. The server alone charges for a call. What is tested here is what
// the app shows: an estimate while talking, the server's numbers afterwards,
// warnings about the person's own money, and test credit that is never added
// twice.

const rate = TalkRate.standard;

LiveCall paidCall({
  bool connected = true,
  int connectedSeconds = 0,
  int? moneySecondsLeft = 600,
  TalkRate? price = rate,
}) => LiveCall(
  id: 'c1',
  peer: mira,
  subject: heart,
  seconds: connectedSeconds,
  isCaller: true,
  connected: connected,
  connectedSeconds: connectedSeconds,
  rate: price,
  moneySecondsLeft: price == null ? null : moneySecondsLeft,
);

AccountSnapshot account({
  int balance = 10000,
  List<CallRecord> calls = const [],
  bool testCredit = true,
  TalkRate? price = rate,
}) => AccountSnapshot(
  name: 'নদী',
  balancePaise: balance,
  calls: calls,
  testCredit: testCredit,
  rate: price,
);

CallRecord settled({
  String id = 'c1',
  int seconds = 270,
  int charge = 450,
  bool moneyEnded = false,
}) => CallRecord(
  peer: mira,
  subject: heart,
  daysAgo: 0,
  seconds: seconds,
  chargePaise: charge,
  id: id,
  moneyEnded: moneyEnded,
);

Future<(AppState, FakeVoiceServer, FakeBackend)> talkingFor(
  int seconds, {
  int? moneySecondsLeft = 600,
  TalkRate? price = rate,
}) async {
  final server = FakeVoiceServer();
  final backend = FakeBackend(saved: account(), matching: server);
  final audio = FakeAudio();
  final state = AppState(backend: backend, audioFactory: () => audio);
  await state.start();
  await pumpEventQueue();
  state.findByMood();
  server.now = LiveState(
    call: paidCall(
      connectedSeconds: seconds,
      moneySecondsLeft: moneySecondsLeft,
      price: price,
    ),
  );
  await pumpEventQueue();
  expect(state.screen, AppScreen.call);
  audio.hear(MediaState.connected);
  return (state, server, backend);
}

void main() {
  group('the rate', () {
    test('is worked out in whole paise, rounded down', () {
      expect(rate.chargeFor(270), 450);
      expect(rate.chargeFor(300), 500);
      expect(rate.chargeFor(600), 1000);
      expect(rate.chargeFor(59), 98);
      expect(rate.secondsFor(1000), 600);
      expect(rate.secondsFor(0), 0);
      expect(rate.secondsFor(-100), 0);
      expect(rate.minutes, 10);
    });

    test('prices are written without empty paise', () {
      expect(formatPrice(1000), '₹10');
      expect(formatPrice(1250), '₹12.50');
    });

    test('a new rate from the server is used at once', () async {
      const dearer = TalkRate(paise: 2000, seconds: 600);
      final server = FakeVoiceServer();
      final backend = FakeBackend(saved: account(), matching: server);
      final state = AppState(backend: backend);
      await state.start();
      await pumpEventQueue();
      expect(state.rate, rate);
      expect(state.minutesLeft, 100);
      server.now = const LiveState(rate: dearer);
      state.wake();
      await pumpEventQueue();
      expect(state.rate, dearer);
      expect(state.minutesLeft, 50);
    });

    test('today\'s limit counts in the time a call could last', () async {
      final backend = FakeBackend(
        saved: const AccountSnapshot(
          name: 'নদী',
          balancePaise: 10000,
          spentTodayPaise: 4000,
          rate: rate,
        ),
        matching: FakeVoiceServer(),
      );
      final state = AppState(backend: backend);
      await state.start();
      expect(state.minutesLeft, 100);
      expect(state.spendableMinutes, 10);
    });
  });

  group('during a charged call', () {
    test('the cost follows the seconds that had sound', () async {
      final (state, _, _) = await talkingFor(270);
      expect(state.callIsCharged, isTrue);
      expect(state.callChargePaise, 450);
      expect(state.balancePaise, 10000, reason: 'only the server takes money');
    });

    test('the warnings follow the server\'s count of the money', () async {
      final (state, server, _) = await talkingFor(0, moneySecondsLeft: 400);
      expect(state.callWarning, CallWarning.none);
      server.now = LiveState(
        call: paidCall(connectedSeconds: 290, moneySecondsLeft: 110),
      );
      await pass(state, 3);
      expect(state.callWarning, CallWarning.twoMinutes);
      server.now = LiveState(
        call: paidCall(connectedSeconds: 375, moneySecondsLeft: 25),
      );
      await pass(state, 3);
      expect(state.callWarning, CallWarning.thirtySeconds);
    });

    test('a call without a price is free and never warns', () async {
      final (state, _, _) = await talkingFor(5000, price: null);
      expect(state.callIsCharged, isFalse);
      expect(state.callChargePaise, 0);
      expect(state.callWarning, CallWarning.none);
    });
  });

  group('the receipt', () {
    test('waits for the server, then shows its numbers', () async {
      final (state, server, backend) = await talkingFor(268);
      state.endCall();
      expect(state.screen, AppScreen.receipt);
      expect(state.calls.first.settled, isFalse);
      expect(state.balancePaise, 10000);

      server.now = const LiveState();
      backend.saved = account(balance: 9550, calls: [settled()]);
      await pumpEventQueue();
      expect(state.calls, hasLength(1));
      expect(state.calls.first.settled, isTrue);
      expect(state.calls.first.seconds, 270);
      expect(state.calls.first.chargePaise, 450);
      expect(state.balancePaise, 9550);
    });

    test('an answer without this call does not show an older one', () async {
      final (state, server, backend) = await talkingFor(100);
      final older = settled(id: 'c0', seconds: 60, charge: 100);
      backend.saved = account(calls: [older]);
      server.now = const LiveState();
      state.endCall();
      await pumpEventQueue();
      expect(state.calls.first.id, 'c1');
      expect(state.calls.first.settled, isFalse);
      expect(state.calls.last.id, 'c0');

      // It asks again by itself until the call is settled.
      backend.saved = account(balance: 9834, calls: [settled(), older]);
      await pass(state, 4);
      expect(state.calls.first.settled, isTrue);
      expect(state.calls, hasLength(2));
      expect(state.balancePaise, 9834);

      // And then it stops asking.
      backend.log.clear();
      await pass(state, 20);
      expect(backend.log, isEmpty);
    });

    test('says when the person\'s own money ended the call', () async {
      final (state, server, backend) = await talkingFor(
        599,
        moneySecondsLeft: 1,
      );
      backend.saved = account(
        balance: 0,
        calls: [settled(seconds: 600, charge: 1000, moneyEnded: true)],
      );
      server.now = const LiveState();
      await pass(state, 4);
      expect(state.screen, AppScreen.receipt);
      expect(state.calls.first.moneyEnded, isTrue);
      expect(state.balancePaise, 0);
    });

    test('the offline preview settles on the phone', () {
      final state = AppState()
        ..setName('নদী')
        ..toggleAdult()
        ..toggleTerms()
        ..finishSetup()
        ..findByMood();
      for (var i = 0; i < 5000; i++) {
        state.tick();
      }
      expect(state.screen, AppScreen.receipt);
      expect(state.calls.first.settled, isTrue);
      expect(state.calls.first.moneyEnded, isTrue);
    });
  });

  group('test credit', () {
    Future<(AppState, FakeBackend)> inWallet({bool on = true}) async {
      final backend = FakeBackend(
        saved: account(testCredit: on),
        matching: FakeVoiceServer(),
      );
      final state = AppState(backend: backend);
      await state.start();
      state.openTab(AppScreen.wallet);
      await pumpEventQueue();
      backend.log.clear();
      return (state, backend);
    }

    test('is added by the server and then read back', () async {
      final (state, backend) = await inWallet();
      expect(state.canAddMoney, isTrue);
      backend.saved = account(balance: 20000);
      state
        ..setTopUp(100)
        ..addMoney()
        ..addMoney();
      expect(state.addingMoney, isTrue);
      expect(state.balancePaise, 10000);
      await pumpEventQueue();
      expect(backend.log, ['credit:10000', 'restore']);
      expect(state.balancePaise, 20000);
      expect(state.addingMoney, isFalse);
    });

    test('a retry after a lost answer uses the same id', () async {
      final (state, backend) = await inWallet();
      backend.creditError = const BackendException(BackendProblem.offline);
      state.addMoney();
      await pumpEventQueue();
      expect(state.walletNotice, WalletNotice.addFailed);
      backend.creditError = null;
      state.addMoney();
      await pumpEventQueue();
      expect(state.walletNotice, isNull);
      state.addMoney();
      await pumpEventQueue();
      expect(backend.creditIds, hasLength(3));
      expect(backend.creditIds[0], backend.creditIds[1]);
      expect(backend.creditIds[2], isNot(backend.creditIds[1]));
    });

    test('the daily limit for test credit is said plainly', () async {
      final (state, backend) = await inWallet();
      backend.creditError = const BackendException(
        BackendProblem.rejected,
        'test credit limit for today',
      );
      state.addMoney();
      await pumpEventQueue();
      expect(state.walletNotice, WalletNotice.creditLimit);
    });

    test('the button is off when staff turned test credit off', () async {
      final (state, backend) = await inWallet(on: false);
      expect(state.canAddMoney, isFalse);
      state.addMoney();
      await pumpEventQueue();
      expect(backend.creditIds, isEmpty);
    });

    test('request ids look like UUIDs and differ', () {
      final shape = RegExp(
        r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
      );
      final random = Random(1);
      final ids = {for (var i = 0; i < 200; i++) newRequestId(random)};
      expect(ids, hasLength(200));
      expect(ids.every(shape.hasMatch), isTrue);
    });
  });

  group('reading what the server sends', () {
    test('the price and the time left of a running call', () {
      final live = parseLive({
        'account_status': 'active',
        'online': true,
        'rate': {'paise': 2000, 'seconds': 600},
        'call': {
          'id': 'c1',
          'peer_id': 'p9',
          'peer_name': 'Mira',
          'subject_kind': 'mood',
          'subject': 'heart',
          'seconds': 70,
          'connected_seconds': 61,
          'rate_paise': 1000,
          'rate_seconds': 600,
          'money_seconds_left': 539,
        },
      });
      expect(live.rate, const TalkRate(paise: 2000, seconds: 600));
      expect(live.call?.rate, rate);
      expect(live.call?.moneySecondsLeft, 539);
    });

    test('a free call has no price', () {
      final live = parseLive({
        'account_status': 'active',
        'call': {
          'id': 'c1',
          'peer_id': 'p9',
          'peer_name': 'Mira',
          'seconds': 3,
          'rate_paise': null,
          'rate_seconds': null,
          'money_seconds_left': null,
        },
      });
      expect(live.rate, isNull);
      expect(live.call?.rate, isNull);
      expect(live.call?.moneySecondsLeft, isNull);
    });

    test('the wallet, the calls and the kinds of entries', () {
      final snapshot = parseAccount(
        account: {
          'exists': true,
          'display_name': 'Nadi',
          'status': 'active',
          'wallet': {
            'balance_paise': 9550,
            'daily_limit_paise': 5000,
            'spent_today_paise': 450,
            'rate_paise': 1500,
            'rate_seconds': 600,
            'test_credit': true,
          },
        },
        calls: [
          {
            'call_id': 'c1',
            'peer_id': 'p9',
            'peer_name': 'Mira',
            'subject_kind': 'mood',
            'subject': 'heart',
            'started_at': '2026-12-17T10:00:00Z',
            'connected_seconds': 270,
            'charge_paise': 450,
            'my_money_ended': true,
          },
        ],
        walletEntries: [
          for (final (kind, peer) in [
            ('refund', 'Mira'),
            ('call_debit', 'Mira'),
            ('test_credit', null),
            ('admin_adjustment', null),
          ])
            {
              'id': 1,
              'kind': kind,
              'amount_paise': 450,
              'created_at': '2026-12-17T10:00:00Z',
              'peer_name': peer,
            },
        ],
        blocked: const [],
        favourites: const [],
      )!;
      expect(snapshot.rate, const TalkRate(paise: 1500, seconds: 600));
      expect(snapshot.testCredit, isTrue);
      expect(snapshot.calls.single.id, 'c1');
      expect(snapshot.calls.single.moneyEnded, isTrue);
      expect(snapshot.calls.single.settled, isTrue);
      expect(snapshot.walletEntries.map((e) => e.kind), [
        WalletEntryKind.refund,
        WalletEntryKind.call,
        WalletEntryKind.added,
        WalletEntryKind.adjustment,
      ]);
    });
  });
}
