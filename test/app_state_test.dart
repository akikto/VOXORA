import 'package:flutter_test/flutter_test.dart';
import 'package:voxora/data/demo_server.dart';
import 'package:voxora/models.dart';
import 'package:voxora/state/app_state.dart';

void tickFor(AppState state, int seconds) {
  for (var i = 0; i < seconds; i++) {
    state.tick();
  }
}

AppState readyState() => AppState()
  ..setName('নদী')
  ..toggleAdult()
  ..toggleTerms()
  ..finishSetup();

/// Starts a search and waits until the call is connected.
void connect(AppState state) {
  state.findByMood();
  tickFor(state, DemoServer.lookingSeconds + DemoServer.ringingSeconds);
}

void main() {
  group('billing', () {
    const server = DemoServer();

    test('charges match the master document', () {
      expect(server.chargePaise(270), 450);
      expect(server.chargePaise(300), 500);
      expect(server.chargePaise(600), 1000);
      expect(server.chargePaise(0), 0);
    });

    test('a 4:30 call costs 4.50 once', () {
      final state = readyState();
      connect(state);
      expect(state.screen, AppScreen.call);
      tickFor(state, 270);
      expect(formatRupees(state.callChargePaise), '₹4.50');

      state
        ..endCall()
        ..endCall();
      expect(state.screen, AppScreen.receipt);
      expect(state.balancePaise, 8000);
      expect(state.calls.first.seconds, 270);
      expect(state.walletEntries.first.paise, -450);
    });

    test('the call stops at the daily limit and never goes negative', () {
      final state = readyState();
      connect(state);
      tickFor(state, 5000);
      expect(state.screen, AppScreen.receipt);
      expect(state.spentTodayPaise, 5000);
      expect(state.balancePaise, 3450);

      state.goBack();
      state.findByMood();
      expect(state.screen, AppScreen.wallet);
      expect(state.walletNotice, WalletNotice.limitReached);
    });

    test('a call needs 100 paise to connect', () {
      final state = readyState()..balancePaise = 99;
      state.findByMood();
      expect(state.screen, AppScreen.wallet);
      expect(state.walletNotice, WalletNotice.needMoney);
      state.addMoney();
      expect(state.walletNotice, isNull);
      state.findByMood();
      expect(state.screen, AppScreen.search);
    });

    test('warnings come at two minutes and thirty seconds', () {
      final state = readyState();
      connect(state);
      // The daily limit of 50 rupees allows 3000 seconds.
      tickFor(state, 2879);
      expect(state.callWarning, CallWarning.none);
      tickFor(state, 1);
      expect(state.callWarning, CallWarning.twoMinutes);
      tickFor(state, 90);
      expect(state.callWarning, CallWarning.thirtySeconds);
    });
  });

  test('setup needs a name, 18+ and accepted terms', () {
    final state = AppState()..openSetup();
    state
      ..toggleAdult()
      ..toggleTerms()
      ..finishSetup();
    expect(state.screen, AppScreen.setup);
    state
      ..setName('নদী')
      ..toggleAdult()
      ..finishSetup();
    expect(state.screen, AppScreen.setup);
    state
      ..toggleAdult()
      ..finishSetup();
    expect(state.screen, AppScreen.home);
  });

  group('matching', () {
    test('roles must complement each other', () {
      expect(TalkRole.talk.matches(TalkRole.talk), isFalse);
      expect(TalkRole.listen.matches(TalkRole.listen), isFalse);
      expect(TalkRole.talk.matches(TalkRole.listen), isTrue);
      expect(TalkRole.both.matches(TalkRole.both), isTrue);
    });

    test('a sad call only reaches someone who agreed to it', () {
      final state = readyState()..setMood(Mood.sad);
      connect(state);
      // Of the sample people, only this one takes sad calls.
      expect(state.peer, DemoServer.asha);
    });

    test('nobody found keeps every choice as it was', () {
      final state = readyState()
        ..setMood(Mood.sad)
        ..setRole(TalkRole.listen);
      state.findByMood();
      tickFor(state, 60);
      expect(state.screen, AppScreen.search);
      expect(state.nobodyFound, isTrue);
      expect(state.mood, Mood.sad);
      expect(state.role, TalkRole.listen);

      state.searchAddaInstead();
      expect(state.mood, Mood.adda);
      expect(state.nobodyFound, isFalse);
    });

    test('spoken language decides the match', () {
      final state = readyState()
        ..toggleLanguage(SpokenLanguage.hindi)
        ..toggleLanguage(SpokenLanguage.bangla)
        ..setMood(Mood.adda);
      connect(state);
      expect(state.peer, DemoServer.neel);
    });

    test('a blocked person is never matched again', () {
      final state = readyState();
      connect(state);
      state.endCall();
      final person = state.calls.first.peer;
      state
        ..toggleFavourite(person)
        ..toggleBlock(person);
      expect(state.isFavourite(person), isFalse);
      state.goBack();
      connect(state);
      expect(state.peer, isNot(person));
    });

    test('at least one language stays selected', () {
      final state = readyState()..toggleLanguage(SpokenLanguage.bangla);
      expect(state.languages, {SpokenLanguage.bangla});
    });
  });

  group('consent for incoming calls', () {
    /// Goes online and returns what the next call is about.
    CallSubject? nextCall(AppState state) {
      state.toggleOnline();
      tickFor(state, DemoServer.incomingDelaySeconds);
      return state.incoming?.subject;
    }

    test('sad, lonely and advice calls are off at first', () {
      final state = readyState();
      expect(state.acceptedMoods, isNot(contains(Mood.sad)));
      expect(state.acceptedMoods, isNot(contains(Mood.lonely)));
      expect(state.acceptsAdvice, isFalse);
      final subject = nextCall(state);
      expect(subject, const CallSubject.mood(Mood.heart));
    });

    test('sad calls come only after the user agrees', () {
      final state = readyState()..toggleAcceptedMood(Mood.sad);
      expect(nextCall(state), const CallSubject.mood(Mood.sad));
    });

    test('lonely calls come only after the user agrees', () {
      final state = readyState()..toggleAcceptedMood(Mood.lonely);
      expect(nextCall(state), const CallSubject.mood(Mood.lonely));
    });

    test('no accepted calls means no calls', () {
      final state = readyState()
        ..toggleAcceptedMood(Mood.fun)
        ..toggleAcceptedMood(Mood.adda)
        ..toggleAcceptedMood(Mood.heart);
      expect(nextCall(state), isNull);
      expect(state.screen, AppScreen.home);
    });

    test('nobody can call while offline', () {
      final state = readyState();
      tickFor(state, 60);
      expect(state.screen, AppScreen.home);
    });

    test('an unanswered call ends by itself without a charge', () {
      final state = readyState();
      nextCall(state);
      expect(state.screen, AppScreen.incoming);
      tickFor(state, DemoServer.answerSeconds);
      expect(state.screen, AppScreen.home);
      expect(state.balancePaise, DemoServer.startingBalancePaise);
    });
  });

  group('advice', () {
    test('only social and family topics exist', () {
      expect(AdviceTopic.values, [AdviceTopic.social, AdviceTopic.family]);
    });

    test('the giver gets calls on the chosen topic and also pays', () {
      final state = readyState()
        ..openAdvice()
        ..setAdviceSide(AdviceSide.give)
        ..setAdviceTopic(AdviceTopic.family)
        ..waitForAdviceCalls();
      tickFor(state, DemoServer.incomingDelaySeconds);
      const family = CallSubject.advice(AdviceTopic.family);
      expect(state.subject, family);
      state.accept();
      tickFor(state, 600);
      state.endCall();
      expect(state.calls.first.subject, family);
      expect(state.calls.first.chargePaise, 1000);
    });
  });

  group('during a call', () {
    test('cancel stops the search at once', () {
      final state = readyState()..findByMood();
      state.tick();
      state.cancelSearch();
      tickFor(state, 30);
      expect(state.screen, AppScreen.home);
      expect(state.inCall, isFalse);
    });

    test('time keeps counting while help is open', () {
      final state = readyState();
      connect(state);
      state
        ..openProblem()
        ..openHelp();
      tickFor(state, 10);
      expect(state.callSeconds, 10);
      state.goBack();
      expect(state.screen, AppScreen.problem);
      state.goBack();
      expect(state.screen, AppScreen.call);
    });

    test('back never hangs up', () {
      final state = readyState();
      connect(state);
      expect(state.goBack(), isTrue);
      expect(state.inCall, isTrue);
    });

    test('one tap ends, blocks and reports', () {
      final state = readyState();
      connect(state);
      final person = state.peer!;
      state
        ..openProblem()
        ..endBlockReport();
      expect(state.inCall, isFalse);
      expect(state.isBlocked(person), isTrue);
      expect(state.reported, isTrue);
      expect(state.screen, AppScreen.receipt);
    });

    test('blocking during a call ends it, without a report', () {
      final state = readyState();
      connect(state);
      final person = state.peer!;
      state
        ..openProblem()
        ..toggleBlock(person);
      expect(state.inCall, isFalse);
      expect(state.isBlocked(person), isTrue);
      expect(state.reported, isFalse);
    });

    test('a report needs a reason', () {
      final state = readyState();
      connect(state);
      state.sendReport();
      expect(state.reported, isFalse);
      state
        ..setReportReason(ReportReason.money)
        ..sendReport();
      expect(state.reported, isTrue);
    });
  });

  test('deleting the account forgets everything', () {
    final state = readyState();
    connect(state);
    state
      ..endCall()
      ..deleteAccount();
    expect(state.screen, AppScreen.welcome);
    expect(state.name, isEmpty);
    expect(state.calls, isEmpty);
    expect(state.walletEntries, isEmpty);
    expect(state.favourites, isEmpty);
    expect(state.balancePaise, 0);
    expect(state.isAdult, isFalse);
  });

  test('money and clock formats', () {
    expect(formatClock(65), '1:05');
    expect(formatSignedRupees(-500), '−₹5.00');
    expect(formatSignedRupees(5000), '+₹50.00');
  });
}
