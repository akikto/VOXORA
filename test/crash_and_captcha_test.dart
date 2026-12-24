import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:voxora/app.dart';
import 'package:voxora/crash/crash_reports.dart';
import 'package:voxora/models.dart';
import 'package:voxora/state/providers.dart';
import 'package:voxora/widgets/turnstile_check.dart';

import 'app_harness.dart';

class FakeCrashReports implements CrashReports {
  @override
  bool enabled = true;

  @override
  Future<void> setEnabled(bool on) async => enabled = on;

  int testReports = 0;

  @override
  Future<void> sendTestReport() async {
    if (enabled) testReports++;
  }
}

Future<void> openSettings(WidgetTester tester, {CrashReports? crash}) async {
  tester.view
    ..devicePixelRatio = 1
    ..physicalSize = const Size(390, 4000);
  addTearDown(tester.view.reset);
  final container = ProviderContainer(
    overrides: [crashReportsProvider.overrideWithValue(crash)],
  );
  addTearDown(container.dispose);
  container.read(appLanguageProvider.notifier).choose(AppLanguage.english);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: const VoxoraApp(runClock: false),
    ),
  );
  await settle(tester);
  final state = container.read(appStateProvider);
  state
    ..openSetup()
    ..setName('Nadi')
    ..toggleAdult()
    ..toggleTerms()
    ..finishSetup()
    ..openTab(AppScreen.settings);
  await settle(tester);
}

void main() {
  group('crash reports switch', () {
    testWidgets('is on at first and can be turned off', (tester) async {
      final crash = FakeCrashReports();
      await openSettings(tester, crash: crash);
      expect(find.text('Send crash reports'), findsOneWidget);
      await tester.ensureVisible(find.text('Send crash reports'));
      await tester.tap(find.text('Send crash reports'));
      await settle(tester);
      expect(crash.enabled, isFalse);
      await tester.tap(find.text('Send crash reports'));
      await settle(tester);
      expect(crash.enabled, isTrue);
    });

    testWidgets('a long press shows the hidden test report button', (
      tester,
    ) async {
      final crash = FakeCrashReports();
      await openSettings(tester, crash: crash);
      expect(find.text('Send a test crash report'), findsNothing);
      await tester.ensureVisible(find.text('Send crash reports'));
      await tester.longPress(find.text('Send crash reports'));
      await settle(tester);
      expect(crash.enabled, isTrue, reason: 'a long press is not a tap');
      expect(find.text('Send a test crash report'), findsOneWidget);
      await tester.tap(find.text('Send a test crash report'));
      await settle(tester);
      expect(crash.testReports, 1);
      expect(
        find.text(
          'Test report sent. It shows in Firebase Crashlytics in a few minutes.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('the test button sends nothing while reports are off', (
      tester,
    ) async {
      final crash = FakeCrashReports()..enabled = false;
      await openSettings(tester, crash: crash);
      await tester.ensureVisible(find.text('Send crash reports'));
      await tester.longPress(find.text('Send crash reports'));
      await settle(tester);
      expect(find.text('Turn crash reports on first.'), findsOneWidget);
      await tester.tap(find.text('Send a test crash report'));
      await settle(tester);
      expect(crash.testReports, 0);
    });

    testWidgets('is not shown without crash reports', (tester) async {
      await openSettings(tester);
      expect(find.text('Send crash reports'), findsNothing);
    });
  });

  group('Turnstile page', () {
    test('a token, an error and anything else are read apart', () {
      final token = TurnstileMessage.read('token:abc.DEF-1');
      expect(token, isA<TurnstileToken>());
      expect((token! as TurnstileToken).token, 'abc.DEF-1');
      expect(TurnstileMessage.read('token:'), isNull);
      expect(TurnstileMessage.read('error:110200'), isA<TurnstileFailed>());
      expect(TurnstileMessage.read('expired'), isA<TurnstileFailed>());
      expect(TurnstileMessage.read('hello'), isNull);
    });

    test('the site key is written as a safe string and the box hides until needed', () {
      final page = turnstilePage("0x4AAA'</script>");
      expect(page, contains(r'sitekey: "0x4AAA'));
      expect(page, isNot(contains("0x4AAA'</script>")));
      expect(page, contains("appearance: 'interaction-only'"));
      expect(page, contains('challenges.cloudflare.com/turnstile/v0/api.js'));
    });
  });
}
