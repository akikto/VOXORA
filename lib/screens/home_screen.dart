import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../state/providers.dart';
import '../models.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../widgets/brand.dart';
import '../widgets/controls.dart';
import '../widgets/layout.dart';
import '../widgets/motion.dart';
import '../widgets/notice_line.dart';
import '../widgets/vox_icon.dart';
import '../widgets/vox_icon_data.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(appStateProvider);
    final l10n = context.l10n;
    return DarkBackdrop(
      decorations: const [
        BoxDecoration(color: VoxColors.night),
        BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(1, -0.32),
            radius: 0.9,
            colors: [Color(0xFF1638C9), Color(0x001638C9)],
          ),
        ),
        BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(-1, -0.52),
            radius: 0.85,
            colors: [Color(0xFF4A1FA8), Color(0x004A1FA8)],
          ),
        ),
      ],
      child: Stack(
        children: [
          const Positioned(
            left: 0,
            right: 0,
            top: 8,
            child: _EdgeFade(child: VoiceWaves()),
          ),
          ScreenBody(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
            children: [
              Stack(
                children: [
                  const Center(child: BrandHeader(logoWidth: 68, size: 29)),
                  Positioned(
                    right: -8,
                    top: 0,
                    child: VoxRoundButton(
                      icon: VoxIcon.help,
                      label: l10n.help,
                      size: 52,
                      iconSize: 28,
                      color: null,
                      showLabel: false,
                      onTap: state.openHelp,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _StatusRow(state: state),
              NoticeLine(state: state, onDark: true),
              const SizedBox(height: 12),
              Semantics(
                header: true,
                child: FitText(
                  l10n.homeQuestion,
                  style: voxText(
                    27,
                    weight: FontWeight.w700,
                    color: VoxColors.onDark,
                    line: 36,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              EvenGrid(
                columns: 3,
                gap: 9,
                children: [
                  for (final mood in Mood.values)
                    DarkTile(
                      icon: mood.icon,
                      label: l10n.mood(mood),
                      tint: mood.tint,
                      selected: state.mood == mood,
                      onTap: () => state.setMood(mood),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Semantics(
                header: true,
                child: Text(
                  l10n.roleQuestion,
                  style: voxText(20, weight: FontWeight.w700, line: 28),
                ),
              ),
              const SizedBox(height: 6),
              EvenGrid(
                columns: 3,
                gap: 9,
                children: [
                  for (final role in TalkRole.values)
                    DarkTile(
                      icon: role.icon,
                      label: l10n.role(role),
                      tint: VoxColors.onDark,
                      selected: state.role == role,
                      onTap: () => state.setRole(role),
                      height: 82,
                    ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: VoxButton(
                      label: l10n.findPeople,
                      icon: VoxIcon.search,
                      glow: true,
                      enabled: state.callsAllowed,
                      onTap: state.findByMood,
                    ),
                  ),
                  const SizedBox(width: 10),
                  VoxRoundButton(
                    icon: VoxIcon.tune,
                    label: l10n.moreChoices,
                    size: 64,
                    iconSize: 26,
                    color: VoxColors.tile,
                    borderColor: VoxColors.tileLine,
                    showLabel: false,
                    onTap: state.openFilter,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (state.callsAllowed)
                Text(
                  l10n.priceOf(state.rate),
                  textAlign: TextAlign.center,
                  style: voxText(16, color: VoxColors.onDarkSoft, line: 22),
                )
              else
                Semantics(
                  liveRegion: true,
                  child: FitText(
                    l10n.callsPaused,
                    style: voxText(
                      16,
                      weight: FontWeight.w700,
                      color: const Color(0xFFFFD34D),
                      line: 22,
                    ),
                  ),
                ),
              const SizedBox(height: 10),
              _AdviceButton(onTap: state.openAdvice),
            ],
          ),
        ],
      ),
    );
  }
}

/// Wallet balance and the online switch.
class _StatusRow extends StatelessWidget {
  const _StatusRow({required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return EvenGrid(
      columns: 2,
      gap: 10,
      children: [
        VoxPressable(
          onTap: () => state.openTab(AppScreen.wallet),
          height: 50,
          radius: 25,
          color: VoxColors.walletPill,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Center(
            heightFactor: 1,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const VoxIconView(VoxIcon.wallet, color: VoxColors.onDark),
                const SizedBox(width: 10),
                Flexible(
                  child: FitText(
                    formatRupees(state.balancePaise),
                    style: voxText(
                      20,
                      weight: FontWeight.w700,
                      color: VoxColors.onDark,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        Semantics(
          toggled: state.online,
          child: VoxPressable(
            onTap: state.toggleOnline,
            height: 50,
            radius: 25,
            color: VoxColors.tile,
            borderColor: VoxColors.tileLine,
            borderWidth: 1.5,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Center(
              heightFactor: 1,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: state.online
                          ? VoxColors.online
                          : VoxColors.navIdleDark,
                    ),
                    child: const SizedBox.square(dimension: 13),
                  ),
                  const SizedBox(width: 10),
                  Flexible(
                    child: FitText(
                      state.online ? l10n.online : l10n.offline,
                      style: voxText(
                        19,
                        weight: FontWeight.w600,
                        color: VoxColors.onDark,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _AdviceButton extends StatelessWidget {
  const _AdviceButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return VoxPressable(
      onTap: onTap,
      height: 64,
      color: const Color(0xFF0C2A5E),
      borderColor: VoxColors.cyan,
      padding: const EdgeInsets.fromLTRB(16, 6, 12, 6),
      child: Row(
        children: [
          const VoxIconView(VoxIcon.bulb, size: 34, color: Color(0xFF7FE9FF)),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FitText(
                  l10n.adviceEntry,
                  style: voxText(
                    20,
                    weight: FontWeight.w700,
                    color: VoxColors.onDark,
                    line: 26,
                  ),
                ),
                FitText(
                  l10n.adviceEntryHint,
                  style: voxText(16, color: const Color(0xFFD5E9FF), line: 22),
                ),
              ],
            ),
          ),
          const VoxIconView(VoxIcon.forward, color: VoxColors.onDark),
        ],
      ),
    );
  }
}

/// Keeps the waves at the sides so they never run through the logo.
class _EdgeFade extends StatelessWidget {
  const _EdgeFade({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (bounds) => const LinearGradient(
        colors: [
          Color(0xFF000000),
          Color(0x00000000),
          Color(0x00000000),
          Color(0xFF000000),
        ],
        stops: [0.08, 0.32, 0.68, 0.92],
      ).createShader(bounds),
      child: child,
    );
  }
}
