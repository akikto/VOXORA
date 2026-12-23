import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:voxora/data/demo_server.dart';
import 'package:voxora/models.dart';
import 'package:voxora/state/app_state.dart';

// Acceptance checks from docs/VOXORA_MASTER.md, sections 04 and 09, for the
// parts of safety that the app itself decides.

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

/// Turns on only sad calls, goes online and waits for the sample call.
AppState onlyTenderCalls(AppState state) {
  state
    ..toggleAcceptedMood(Mood.sad)
    ..toggleAcceptedMood(Mood.fun)
    ..toggleAcceptedMood(Mood.adda)
    ..toggleAcceptedMood(Mood.heart)
    ..toggleOnline();
  tickFor(state, DemoServer.incomingDelaySeconds + 5);
  return state;
}

void main() {
  group('blocked people', () {
    test('the sample call from this person does arrive when not blocked', () {
      final state = onlyTenderCalls(readyState());
      expect(state.screen, AppScreen.incoming);
      expect(state.incoming?.peer, DemoServer.asha);
    });

    test('a blocked person never rings the user', () {
      final state = readyState()..toggleBlock(DemoServer.asha);
      onlyTenderCalls(state);
      expect(state.incoming, isNull);
      expect(state.screen, AppScreen.home);
    });

    test('a blocked favourite is removed and cannot be called', () {
      final state = readyState();
      expect(state.isFavourite(DemoServer.neel), isTrue);
      state.toggleBlock(DemoServer.neel);
      expect(state.isFavourite(DemoServer.neel), isFalse);
      state.callFavourite(DemoServer.neel);
      expect(state.screen, AppScreen.home);
    });

    test('a blocked person cannot be made a favourite', () {
      final state = readyState()..toggleBlock(DemoServer.asha);
      state.toggleFavourite(DemoServer.asha);
      expect(state.isFavourite(DemoServer.asha), isFalse);
    });

    test('unblocking lets the person match again', () {
      final state = readyState()
        ..setMood(Mood.sad)
        ..toggleBlock(DemoServer.asha);
      state.findByMood();
      tickFor(state, 60);
      expect(state.nobodyFound, isTrue);
      expect(state.screen, AppScreen.search);

      state
        ..cancelSearch()
        ..toggleBlock(DemoServer.asha);
      connect(state);
      expect(state.peer, DemoServer.asha);
    });
  });

  group('reports', () {
    test('every report reason has a matching category in the database', () {
      // The newest list of categories: 0015 added 'underage' to 0001's.
      final sql = File(
        'supabase/migrations/0015_adults_and_deletion.sql',
      ).readAsStringSync();
      String snake(String name) => name.replaceAllMapped(
        RegExp('[A-Z]'),
        (match) => '_${match[0]!.toLowerCase()}',
      );
      for (final reason in ReportReason.values) {
        expect(
          sql,
          contains("'${snake(reason.name)}'"),
          reason: '${reason.name} is missing from the reports table',
        );
      }
    });

    test('the reason cannot change after the report is sent', () {
      final state = readyState();
      connect(state);
      state
        ..setReportReason(ReportReason.money)
        ..sendReport()
        ..setReportReason(ReportReason.abuse);
      expect(state.reportReason, ReportReason.money);
    });

    test('one tap keeps the reason the user already chose', () {
      final state = readyState();
      connect(state);
      state
        ..openProblem()
        ..setReportReason(ReportReason.fraud)
        ..endBlockReport();
      expect(state.reportReason, ReportReason.fraud);
    });

    test('one tap without a reason reports it as abuse', () {
      final state = readyState();
      connect(state);
      state
        ..openProblem()
        ..endBlockReport();
      expect(state.reportReason, ReportReason.abuse);
    });

    test('a call cannot be reported once nobody is on it', () {
      final state = readyState();
      state.openProblem();
      expect(state.screen, AppScreen.home);
    });
  });

  group('help', () {
    test('opens with no money in the wallet', () {
      final state = readyState()..balancePaise = 0;
      state.openHelp();
      expect(state.screen, AppScreen.help);
      state.goBack();
      expect(state.screen, AppScreen.home);
    });

    test('opens when the daily limit is reached', () {
      final state = readyState();
      state.spentTodayPaise = state.dailyLimitRupees * 100;
      state.openHelp();
      expect(state.screen, AppScreen.help);
    });
  });

  group('consent', () {
    test('deleting the account turns every tender call off again', () {
      final state = readyState()
        ..toggleAcceptedMood(Mood.sad)
        ..toggleAcceptsAdvice()
        ..toggleBlock(DemoServer.asha)
        ..toggleOnline();
      state.deleteAccount();
      expect(state.acceptedMoods, isNot(contains(Mood.sad)));
      expect(state.acceptedMoods, isNot(contains(Mood.lonely)));
      expect(state.acceptsAdvice, isFalse);
      expect(state.online, isFalse);
      expect(state.blocked, isEmpty);
    });
  });

  group('paused accounts', () {
    const paused = [
      AccountStatus.restricted,
      AccountStatus.suspended,
      AccountStatus.closed,
    ];

    test('nobody on a paused account can search', () {
      for (final status in paused) {
        final state = readyState()..setAccountStatus(status);
        state.findByMood();
        expect(state.screen, AppScreen.home, reason: status.name);
        state.findByAdvice();
        expect(state.screen, AppScreen.home, reason: status.name);
      }
    });

    test('nobody on a paused account can go online', () {
      for (final status in paused) {
        final state = readyState()
          ..setAccountStatus(status)
          ..toggleOnline();
        expect(state.online, isFalse, reason: status.name);
        state.waitForAdviceCalls();
        expect(state.online, isFalse, reason: status.name);
      }
    });

    test('pausing turns the user offline and no call arrives', () {
      final state = readyState()..toggleOnline();
      expect(state.online, isTrue);
      state.setAccountStatus(AccountStatus.suspended);
      tickFor(state, 60);
      expect(state.online, isFalse);
      expect(state.screen, AppScreen.home);
      expect(state.incoming, isNull);
    });

    test('pausing ends a search that is still going', () {
      final state = readyState()..findByMood();
      state.tick();
      state.setAccountStatus(AccountStatus.suspended);
      expect(state.screen, AppScreen.home);
      expect(state.peer, isNull);
      tickFor(state, 30);
      expect(state.screen, AppScreen.home);
    });

    test('pausing drops a call that is ringing', () {
      final state = readyState()..toggleOnline();
      tickFor(state, DemoServer.incomingDelaySeconds);
      expect(state.screen, AppScreen.incoming);
      state.setAccountStatus(AccountStatus.restricted);
      expect(state.screen, AppScreen.home);
      expect(state.incoming, isNull);
      state.accept();
      expect(state.inCall, isFalse);
    });

    test('a favourite cannot be called from a paused account', () {
      final state = readyState()..setAccountStatus(AccountStatus.suspended);
      state.callFavourite(DemoServer.neel);
      expect(state.screen, AppScreen.home);
    });

    test('help and the wallet still open', () {
      final state = readyState()..setAccountStatus(AccountStatus.suspended);
      state.openHelp();
      expect(state.screen, AppScreen.help);
      state.goBack();
      state.openTab(AppScreen.wallet);
      expect(state.screen, AppScreen.wallet);
    });

    test('reinstating allows calls again', () {
      final state = readyState()..setAccountStatus(AccountStatus.suspended);
      state.setAccountStatus(AccountStatus.active);
      expect(state.callsAllowed, isTrue);
      state.findByMood();
      expect(state.screen, AppScreen.search);
    });
  });

  group('long calls', () {
    test('a break is suggested after thirty minutes', () {
      final state = readyState();
      connect(state);
      tickFor(state, AppState.breakReminderSeconds - 1);
      expect(state.breakReminderDue, isFalse);
      state.tick();
      expect(state.breakReminderDue, isTrue);
      state.endCall();
      expect(state.breakReminderDue, isFalse);
    });

    test('the next call starts without a reminder', () {
      final state = readyState();
      connect(state);
      tickFor(state, AppState.breakReminderSeconds);
      state
        ..endCall()
        ..goBack();
      connect(state);
      expect(state.breakReminderDue, isFalse);
    });
  });

  group('privacy', () {
    test('the app asks for no contacts, call log, phone state or location', () {
      final manifest = File(
        'android/app/src/main/AndroidManifest.xml',
      ).readAsStringSync();
      for (final permission in [
        'READ_CONTACTS',
        'WRITE_CONTACTS',
        'READ_CALL_LOG',
        'WRITE_CALL_LOG',
        'READ_PHONE_STATE',
        'READ_PHONE_NUMBERS',
        'ACCESS_FINE_LOCATION',
        'ACCESS_COARSE_LOCATION',
        'READ_SMS',
        'RECEIVE_SMS',
      ]) {
        expect(manifest, isNot(contains(permission)), reason: permission);
      }
    });

    test('no code keeps a phone number for a person', () {
      final pattern = RegExp(
        r'phoneNumber|phone_number|mobileNumber|msisdn',
        caseSensitive: false,
      );
      final files = Directory('lib')
          .listSync(recursive: true)
          .whereType<File>()
          .where((file) => file.path.endsWith('.dart'));
      for (final file in files) {
        expect(
          pattern.hasMatch(file.readAsStringSync()),
          isFalse,
          reason: file.path,
        );
      }
    });
  });
}
