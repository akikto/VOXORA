import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:voxora/models.dart';

import 'app_harness.dart';

/// Any overflow or build error makes these tests fail on its own.
void main() {
  setUpAll(loadAppFonts);

  Future<void> tapText(WidgetTester tester, String text) async {
    final target = find.text(text).last;
    await tester.ensureVisible(target);
    await tester.pump();
    await tester.tap(target);
    await settle(tester);
  }

  testWidgets('a person can set up, talk and see the receipt', (tester) async {
    final state = await startApp(tester);
    await tapText(tester, 'শুরু করুন');
    await tester.enterText(find.byType(TextField), 'নদী');
    await settle(tester);
    await tapText(tester, 'এগিয়ে যান');
    expect(state.screen, AppScreen.setup);

    await tapText(tester, 'আমার বয়স 18 বা তার বেশি');
    await tapText(tester, 'আমি ব্যবহারের শর্ত ও গোপনীয়তা নীতি মেনে নিচ্ছি');
    await tapText(tester, 'এগিয়ে যান');
    expect(find.text('আজ কেমন কথা বলতে চান?'), findsOneWidget);

    await tapText(tester, 'মানুষ খুঁজুন');
    await tickApp(tester, state, 8);
    expect(find.text('কল শেষ করুন'), findsOneWidget);
    await tickApp(tester, state, 270);
    expect(find.text('4:30'), findsOneWidget);

    await tapText(tester, 'কল শেষ করুন');
    expect(find.text('₹4.50'), findsNWidgets(2));
    expect(find.text('₹80.00'), findsOneWidget);
  });

  testWidgets('changing the language redraws the app at once', (tester) async {
    await startApp(tester);
    expect(find.text('শুরু করুন'), findsOneWidget);
    await tapText(tester, 'हिन्दी');
    expect(find.text('शुरू करें'), findsOneWidget);
    await tapText(tester, 'English');
    expect(find.text('Get started'), findsOneWidget);
    await tapText(tester, 'বাংলা');
    expect(find.text('শুরু করুন'), findsOneWidget);
  });

  testWidgets('help opens before setup and without money', (tester) async {
    final state = await startApp(tester);
    state.balancePaise = 0;
    await tapText(tester, 'সাহায্য দরকার?');
    expect(find.text('14416'), findsOneWidget);
    expect(find.text('112'), findsOneWidget);
  });

  // A real phone: 320 x 716 with slightly larger text. The button that ends
  // the call used to be below the edge of the screen.
  for (final (size, scale) in const [
    (Size(320, 716), 1.15),
    (Size(320, 568), 1.0),
    (Size(360, 740), 2.0),
    (Size(390, 844), 1.0),
  ]) {
    testWidgets('call buttons are on the screen at $size x$scale', (
      tester,
    ) async {
      final state = await startApp(tester, size: size, textScale: scale);
      await visitEveryScreen(tester, state, (name) async {
        final labels = switch (name) {
          '07_search' => ['খোঁজা বন্ধ করুন'],
          '10_call' => ['কল শেষ করুন'],
          '14_incoming' => ['ধরুন', 'কেটে দিন'],
          _ => const <String>[],
        };
        for (final label in labels) {
          expect(find.text(label).hitTestable(), findsOneWidget, reason: name);
        }
      });
    });
  }

  const phones = {
    'normal phone': (Size(390, 844), 1.0),
    'small phone': (Size(320, 568), 1.0),
    'large text': (Size(360, 740), 2.0),
    'tablet': (Size(800, 1280), 1.0),
  };
  for (final language in AppLanguage.values) {
    for (final MapEntry(key: phone, value: (size, scale)) in phones.entries) {
      testWidgets('${language.name} fits on a $phone', (tester) async {
        final state = await startApp(
          tester,
          language: language,
          size: size,
          textScale: scale,
        );
        await visitEveryScreen(tester, state, (_) async {});
      });
    }
  }
}
