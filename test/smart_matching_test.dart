import 'package:flutter_test/flutter_test.dart';
import 'package:voxora/data/demo_server.dart';
import 'package:voxora/models.dart';
import 'package:voxora/state/app_state.dart';

// Master document 02.4 and 09: Smart Matching widens only what the user
// allowed and says so. Continuous Search can be stopped and ends when the
// money runs out.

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

/// Someone who wants an 18 to 25 year old for an emotional talk. Nobody in
/// the sample data fits, but two people would if the age were widened.
AppState youngSeeker() => readyState()
  ..setMood(Mood.heart)
  ..setAge(AgeRange.from18);

/// Someone who speaks only Hindi and wants an emotional talk. Nobody in the
/// sample data fits, but two people would if other languages were included.
AppState hindiSeeker() => readyState()
  ..setMood(Mood.heart)
  ..toggleLanguage(SpokenLanguage.hindi)
  ..toggleLanguage(SpokenLanguage.bangla);

void main() {
  group('Smart Matching', () {
    test('is off at first, so the search stays exact', () {
      final state = youngSeeker();
      expect(state.smartMatching, isFalse);
      state.findByMood();
      tickFor(state, 60);
      expect(state.nobodyFound, isTrue);
      expect(state.activeExpansions, isEmpty);
      expect(state.screen, AppScreen.search);
    });

    test('widens the age range first and shows it', () {
      final state = youngSeeker()..setSmartMatching(true);
      state.findByMood();
      tickFor(state, DemoServer.lookingSeconds);
      expect(state.activeExpansions, {Expansion.age});
      expect(state.nobodyFound, isFalse);
      expect(state.screen, AppScreen.search);

      tickFor(state, DemoServer.lookingSeconds);
      expect(state.peer, DemoServer.riya);
      expect(state.screen, AppScreen.outgoing);
    });

    test('widens other languages only when they are allowed', () {
      final state = hindiSeeker()..setSmartMatching(true);
      state.findByMood();
      tickFor(state, DemoServer.lookingSeconds);
      // The age is already "all", so only the language is widened.
      expect(state.activeExpansions, {Expansion.language});
      tickFor(state, DemoServer.lookingSeconds);
      expect(state.peer, DemoServer.riya);

      final strict = hindiSeeker()
        ..setSmartMatching(true)
        ..toggleExpansion(Expansion.language);
      strict.findByMood();
      tickFor(strict, 120);
      expect(strict.activeExpansions, isEmpty);
      expect(strict.nobodyFound, isTrue);
      expect(strict.peer, isNull);
    });

    test('does nothing when the user allowed nothing', () {
      final state = youngSeeker()
        ..setSmartMatching(true)
        ..toggleExpansion(Expansion.age)
        ..toggleExpansion(Expansion.language);
      expect(state.allowedExpansions, isEmpty);
      state.findByMood();
      tickFor(state, 120);
      expect(state.activeExpansions, isEmpty);
      expect(state.peer, isNull);
    });

    test('never changes the mood, the role or an excluded gender', () {
      final state = readyState()
        ..setMood(Mood.heart)
        ..setPartner(PartnerGender.male)
        ..setSmartMatching(true);
      state.findByMood();
      tickFor(state, 120);
      expect(state.peer, isNull);
      expect(state.mood, Mood.heart);
      expect(state.role, TalkRole.talk);
      expect(state.partner, PartnerGender.male);
      expect(state.nobodyFound, isTrue);
    });

    test('never matches a blocked person', () {
      final state = hindiSeeker()
        ..setSmartMatching(true)
        ..toggleBlock(DemoServer.riya)
        ..toggleBlock(DemoServer.asha);
      state.findByMood();
      tickFor(state, 120);
      expect(state.peer, isNull);
      expect(state.screen, AppScreen.search);
    });

    test('every new search starts exact again', () {
      final state = youngSeeker()..setSmartMatching(true);
      state.findByMood();
      tickFor(state, DemoServer.lookingSeconds);
      expect(state.activeExpansions, isNotEmpty);
      state
        ..cancelSearch()
        ..findByMood();
      expect(state.activeExpansions, isEmpty);
    });

    test('deleting the account turns it off again', () {
      final state = readyState()
        ..setSmartMatching(true)
        ..toggleExpansion(Expansion.age)
        ..setContinuousSearch(false);
      state.deleteAccount();
      expect(state.smartMatching, isFalse);
      expect(state.allowedExpansions, {Expansion.age, Expansion.language});
      expect(state.continuousSearch, isTrue);
    });
  });

  group('Continuous Search', () {
    AppState nobodyFree() => readyState()
      ..setMood(Mood.sad)
      ..setRole(TalkRole.listen);

    test('keeps looking until the user stops it', () {
      final state = nobodyFree()..findByMood();
      tickFor(state, 300);
      expect(state.nobodyFound, isTrue);
      expect(state.searchStopped, isFalse);
      expect(state.screen, AppScreen.search);
      state.cancelSearch();
      tickFor(state, 30);
      expect(state.screen, AppScreen.home);
    });

    test('a search that is not continuous stops after one round', () {
      final state = nobodyFree()..setContinuousSearch(false);
      state.findByMood();
      tickFor(state, DemoServer.lookingSeconds);
      expect(state.nobodyFound, isTrue);
      expect(state.searchStopped, isTrue);
      tickFor(state, 60);
      expect(state.screen, AppScreen.search);
      expect(state.peer, isNull);
    });

    test('searching again after it stopped starts a fresh search', () {
      final state = nobodyFree()..setContinuousSearch(false);
      state.findByMood();
      tickFor(state, DemoServer.lookingSeconds);
      state.searchAgain();
      expect(state.searchStopped, isFalse);
      expect(state.nobodyFound, isFalse);
      expect(state.screen, AppScreen.search);
    });

    test('ends when the wallet can no longer pay for a call', () {
      final state = nobodyFree()..findByMood();
      tickFor(state, DemoServer.lookingSeconds);
      expect(state.nobodyFound, isTrue);
      state.balancePaise = 0;
      state.tick();
      expect(state.screen, AppScreen.wallet);
      expect(state.walletNotice, WalletNotice.needMoney);
    });

    test('ends when the daily limit is reached', () {
      final state = nobodyFree()..findByMood();
      tickFor(state, DemoServer.lookingSeconds);
      state.spentTodayPaise = state.dailyLimitRupees * 100;
      state.tick();
      expect(state.screen, AppScreen.wallet);
      expect(state.walletNotice, WalletNotice.limitReached);
    });

    test('ends when the account is paused', () {
      final state = nobodyFree()..findByMood();
      tickFor(state, DemoServer.lookingSeconds);
      state.setAccountStatus(AccountStatus.suspended);
      expect(state.screen, AppScreen.home);
    });
  });
}
