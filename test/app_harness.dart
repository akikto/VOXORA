import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:voxora/app.dart';
import 'package:voxora/data/demo_server.dart';
import 'package:voxora/models.dart';
import 'package:voxora/state/app_state.dart';
import 'package:voxora/state/providers.dart';

/// Without the real fonts every letter would be measured as a wide square.
Future<void> loadAppFonts() async {
  for (final family in ['AnekBangla', 'AnekDevanagari']) {
    final loader = FontLoader(family);
    for (final weight in [300, 400, 500, 600, 700, 800]) {
      loader.addFont(rootBundle.load('assets/fonts/$family-$weight.ttf'));
    }
    await loader.load();
  }
}

/// Opens the app with the clock stopped and returns its state.
Future<AppState> startApp(
  WidgetTester tester, {
  AppLanguage language = AppLanguage.bangla,
  Size size = const Size(390, 844),
  double textScale = 1,
}) async {
  tester.view
    ..devicePixelRatio = 1
    ..physicalSize = size;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

  final container = ProviderContainer();
  addTearDown(container.dispose);
  container.read(appLanguageProvider.notifier).choose(language);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: const VoxoraApp(runClock: false),
    ),
  );
  await settle(tester);
  return container.read(appStateProvider);
}

/// The glow never stops moving, so pumpAndSettle cannot be used.
Future<void> settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pump();
}

Future<void> tickApp(WidgetTester tester, AppState state, int seconds) async {
  for (var i = 0; i < seconds; i++) {
    state.tick();
  }
  await settle(tester);
}

/// Opens every screen once and calls [onScreen] with a name for each.
Future<void> visitEveryScreen(
  WidgetTester tester,
  AppState state,
  Future<void> Function(String name) onScreen,
) async {
  Future<void> show(String name) async {
    await settle(tester);
    await onScreen(name);
  }

  await show('01_welcome');
  state.openSetup();
  await show('02_setup');
  state
    ..setName('নদী')
    ..toggleAdult()
    ..toggleTerms()
    ..finishSetup();
  await show('03_home');
  state.openFilter();
  await show('04_filter');
  state
    ..goBack()
    ..openAdvice();
  await show('05_advice_take');
  state.setAdviceSide(AdviceSide.give);
  await show('06_advice_give');

  state
    ..goBack()
    ..setMood(Mood.sad)
    ..setRole(TalkRole.listen)
    ..findByMood();
  await show('07_search');
  await tickApp(tester, state, DemoServer.lookingSeconds);
  expect(state.nobodyFound, isTrue);
  await show('08_search_nobody');
  state
    ..cancelSearch()
    ..setRole(TalkRole.talk)
    ..findByMood();
  await tickApp(tester, state, DemoServer.lookingSeconds);
  expect(state.screen, AppScreen.outgoing);
  await show('09_outgoing');
  await tickApp(tester, state, DemoServer.ringingSeconds);
  expect(state.screen, AppScreen.call);
  await tickApp(tester, state, 2890);
  expect(state.callWarning, CallWarning.twoMinutes);
  await show('10_call');
  state
    ..openProblem()
    ..setReportReason(ReportReason.selfHarm);
  await show('11_problem');
  state.openHelp();
  await show('12_help');
  state
    ..goBack()
    ..goBack()
    ..endCall();
  expect(state.calls.first.subject.isTender, isTrue);
  await show('13_receipt');

  state.goBack();
  state
    ..waitForAdviceCalls()
    ..cycleDailyLimit();
  await tickApp(tester, state, DemoServer.incomingDelaySeconds);
  expect(state.screen, AppScreen.incoming);
  await show('14_incoming');
  state.decline();

  state.openTab(AppScreen.history);
  await show('15_history');
  state.openTab(AppScreen.favourites);
  await show('16_favourites');
  state.openTab(AppScreen.settings);
  await show('17_settings');
  state
    ..toggleBlock(DemoServer.riya)
    ..openBlocked();
  await show('18_blocked');
  state
    ..balancePaise = 0
    ..goBack()
    ..openTab(AppScreen.home)
    ..findByMood();
  expect(state.walletNotice, WalletNotice.needMoney);
  await show('19_wallet');
}
