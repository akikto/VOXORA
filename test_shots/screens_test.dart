import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:voxora/models.dart';

import '../test/app_harness.dart';

/// Saves a picture of every screen in every language to test_shots/shots.
///
/// Run with: flutter test --update-goldens test_shots
void main() {
  setUpAll(loadAppFonts);

  for (final language in AppLanguage.values) {
    testWidgets('pictures in ${language.name}', (tester) async {
      final state = await startApp(tester, language: language);
      await visitEveryScreen(tester, state, (name) async {
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('shots/${language.locale.languageCode}/$name.png'),
        );
      });
    });
  }
}
