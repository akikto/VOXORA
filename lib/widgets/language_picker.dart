import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../state/providers.dart';
import '../theme.dart';
import 'controls.dart';

/// The three app languages, each written in its own script.
class LanguagePicker extends ConsumerWidget {
  const LanguagePicker({super.key, this.onDark = false});

  final bool onDark;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = ref.watch(appLanguageProvider);
    final choose = ref.read(appLanguageProvider.notifier).choose;
    return EvenGrid(
      columns: 3,
      children: [
        for (final language in AppLanguage.values)
          onDark
              ? VoxPressable(
                  onTap: () => choose(language),
                  height: 50,
                  radius: 25,
                  color: VoxColors.tile,
                  gradient: current == language ? VoxGradients.tileOn : null,
                  borderColor: current == language
                      ? VoxColors.tileLineOn
                      : VoxColors.tileLine,
                  borderWidth: 1.5,
                  selected: current == language,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Center(
                    heightFactor: 1,
                    child: FitText(
                      language.endonym,
                      style: voxText(
                        18,
                        weight: FontWeight.w600,
                        color: VoxColors.onDark,
                      ),
                    ),
                  ),
                )
              : ChoicePill(
                  label: language.endonym,
                  selected: current == language,
                  onTap: () => choose(language),
                ),
      ],
    );
  }
}
