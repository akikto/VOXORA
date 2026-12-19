import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../models.dart';
import '../state/providers.dart';
import '../theme.dart';
import '../widgets/brand.dart';
import '../widgets/controls.dart';
import '../widgets/layout.dart';
import '../widgets/motion.dart';
import '../widgets/vox_icon_data.dart';

/// The brightest screen in the app, so an incoming call is never missed.
class IncomingScreen extends ConsumerWidget {
  const IncomingScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(appStateProvider);
    final l10n = context.l10n;
    final short = isShortScreen(context);
    final face = short ? 124.0 : 204.0;
    return DarkBackdrop(
      decorations: const [
        BoxDecoration(color: Color(0xFF120F66)),
        BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(-1, 0.4),
            radius: 0.9,
            colors: [Color(0xFF0F5BEA), Color(0x000F5BEA)],
          ),
        ),
        BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(1, 0.32),
            radius: 0.9,
            colors: [Color(0xFFA01FD0), Color(0x00A01FD0)],
          ),
        ),
        BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(0, -0.42),
            radius: 0.95,
            colors: [Color(0xFF5A6BFF), Color(0xFF3A2FE0), Color(0x003A2FE0)],
            stops: [0, 0.38, 1],
          ),
        ),
      ],
      child: Stack(
        children: [
          const Align(alignment: Alignment(0, 0.3), child: VoiceWaves()),
          ScreenBody(
            padding: EdgeInsets.fromLTRB(24, short ? 14 : 28, 24, 0),
            pinned: Padding(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: VoxColors.ink,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 14,
                      ),
                      child: Text(
                        [
                          l10n.incomingPrice(state.rate),
                          l10n.incomingMinutes('${state.spendableMinutes}'),
                          if (state.subject.isAdvice) l10n.adviceNotProfessional,
                        ].join('\n'),
                        textAlign: TextAlign.center,
                        style: voxText(18, line: 27),
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      VoxRoundButton(
                        icon: VoxIcon.hangUp,
                        label: l10n.decline,
                        size: 88,
                        iconSize: 40,
                        color: VoxColors.danger,
                        labelSize: 20,
                        onTap: state.decline,
                      ),
                      VoxRoundButton(
                        icon: VoxIcon.phone,
                        label: l10n.answer,
                        size: 88,
                        iconSize: 40,
                        color: VoxColors.accept,
                        shadows: const [
                          BoxShadow(color: Color(0xFF2BE07C), blurRadius: 32),
                        ],
                        labelSize: 20,
                        onTap: state.accept,
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    l10n.secondsLeft('${state.secondsToAnswer}'),
                    textAlign: TextAlign.center,
                    style: voxText(17),
                  ),
                ],
              ),
            ),
            children: [
              Text(
                l10n.incomingCall,
                textAlign: TextAlign.center,
                style: voxText(21, weight: FontWeight.w600),
              ),
              SizedBox(height: short ? 18 : 34),
              Center(
                child: PulseRings(
                  size: face,
                  colors: const [Color(0xFF7FE9FF), Color(0xFFF08BFF)],
                  duration: const Duration(seconds: 2),
                  fromScale: 1,
                  toScale: 1.3,
                  strokeWidth: 4,
                  child: DecoratedBox(
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(color: Color(0xFF7F9BFF), blurRadius: 60),
                      ],
                    ),
                    child: PersonAvatar(size: face, ringWidth: 8),
                  ),
                ),
              ),
              SizedBox(height: short ? 18 : 34),
              Semantics(
                header: true,
                liveRegion: true,
                child: Text(
                  state.peer?.name ?? '',
                  textAlign: TextAlign.center,
                  style: voxText(42, weight: FontWeight.w800, line: 54),
                ),
              ),
              Text(
                l10n.incomingWish(
                  state.subject,
                  state.incoming?.adviceSide ?? AdviceSide.take,
                ),
                textAlign: TextAlign.center,
                style: voxText(22, weight: FontWeight.w600, line: 32),
              ),
              Text(
                l10n.callerRole(state.incoming?.callerRole ?? TalkRole.both),
                textAlign: TextAlign.center,
                style: voxText(18, line: 26),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
