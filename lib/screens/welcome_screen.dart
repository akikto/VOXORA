import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../state/providers.dart';
import '../theme.dart';
import '../widgets/brand.dart';
import '../widgets/controls.dart';
import '../widgets/language_picker.dart';
import '../widgets/layout.dart';
import '../widgets/motion.dart';
import '../widgets/notice_line.dart';
import '../widgets/vox_icon_data.dart';
import 'recovery_dialogs.dart';

class WelcomeScreen extends ConsumerWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(appStateProvider);
    final l10n = context.l10n;
    const sides = EdgeInsets.symmetric(horizontal: 24);
    return DarkBackdrop(
      decorations: const [
        BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(0, 0.24),
            radius: 1.2,
            colors: [Color(0xFF2A2FC4), Color(0xFF101A6B), VoxColors.night],
            stops: [0, 0.45, 1],
          ),
        ),
      ],
      child: ScreenBody(
        padding: const EdgeInsets.symmetric(vertical: 20),
        children: [
          const BrandHeader(logoWidth: 92, size: 38),
          const SizedBox(height: 8),
          const Stack(
            alignment: Alignment.center,
            children: [VoiceWaves(), TalkingPair()],
          ),
          const SizedBox(height: 16),
          Padding(
            padding: sides,
            child: Column(
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    l10n.welcomeTitle,
                    textAlign: TextAlign.center,
                    style: voxText(34, weight: FontWeight.w700, line: 44),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  l10n.welcomePrivacy,
                  textAlign: TextAlign.center,
                  style: voxText(18, color: VoxColors.onDarkSoft),
                ),
              ],
            ),
          ),
          const Spacer(),
          Padding(
            padding: sides,
            child: NoticeLine(state: state, onDark: true),
          ),
          const SizedBox(height: 20),
          const Padding(padding: sides, child: LanguagePicker(onDark: true)),
          const SizedBox(height: 14),
          Padding(
            padding: sides,
            child: VoxButton(label: l10n.start, onTap: state.openSetup),
          ),
          if (state.backend.isRemote && !state.starting)
            VoxTextButton(
              label: l10n.haveRecoveryCode,
              icon: VoxIcon.lock,
              color: VoxColors.onDark,
              onTap: () => showRecoveryEntry(context, state),
            ),
          const SizedBox(height: 4),
          VoxTextButton(
            label: l10n.needHelp,
            icon: VoxIcon.help,
            color: VoxColors.onDark,
            onTap: state.openHelp,
          ),
        ],
      ),
    );
  }
}
