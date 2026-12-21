import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../call/call_audio.dart' show SoundOutput;
import '../l10n/l10n.dart';
import '../state/providers.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets/brand.dart';
import '../widgets/controls.dart';
import '../widgets/layout.dart';
import '../widgets/motion.dart';
import '../widgets/vox_icon_data.dart';

class CallScreen extends ConsumerWidget {
  const CallScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(appStateProvider);
    final l10n = context.l10n;
    final warning = state.callWarning;
    final short = isShortScreen(context);
    return DarkBackdrop(
      decorations: const [
        BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(0, 0.08),
            radius: 1.1,
            colors: [Color(0xFF141F78), Color(0xFF070D3C), VoxColors.nightDeep],
            stops: [0, 0.6, 1],
          ),
        ),
      ],
      child: ScreenBody(
        padding: const EdgeInsets.only(top: 12),
        pinned: Padding(
          padding: const EdgeInsets.only(top: 12, bottom: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: EvenGrid(
                  columns: 3,
                  children: [
                    VoxRoundButton(
                      icon: VoxIcon.mic,
                      label: state.muted ? l10n.micOff : l10n.micOn,
                      color: state.muted ? VoxColors.onDark : VoxColors.control,
                      iconColor: state.muted ? VoxColors.ink : VoxColors.onDark,
                      onTap: state.toggleMute,
                    ),
                    VoxRoundButton(
                      icon: VoxIcon.speaker,
                      label: switch (state.soundOutput) {
                        SoundOutput.speaker => l10n.speaker,
                        SoundOutput.phone => l10n.soundPhone,
                        SoundOutput.bluetooth => l10n.soundBluetooth,
                        SoundOutput.headset => l10n.soundHeadphones,
                      },
                      selected: state.speakerOn,
                      color: state.speakerOn
                          ? VoxColors.onDark
                          : VoxColors.control,
                      iconColor: state.speakerOn
                          ? VoxColors.ink
                          : VoxColors.onDark,
                      onTap: state.toggleSpeaker,
                    ),
                    VoxRoundButton(
                      icon: VoxIcon.flag,
                      label: l10n.report,
                      onTap: state.openProblem,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
                child: VoxButton(
                  label: l10n.endCall,
                  icon: VoxIcon.hangUp,
                  tone: ButtonTone.danger,
                  height: 68,
                  onTap: state.endCall,
                ),
              ),
            ],
          ),
        ),
        children: [
          Align(
            alignment: Alignment.centerRight,
            child: Padding(
              padding: const EdgeInsets.only(right: 14),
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
          ),
          Center(child: PersonAvatar(size: short ? 84 : 124, ringWidth: 5)),
          const SizedBox(height: 14),
          Semantics(
            header: true,
            child: Text(
              state.peer?.name ?? '',
              textAlign: TextAlign.center,
              style: voxText(32, weight: FontWeight.w700, line: 42),
            ),
          ),
          Text(
            l10n.subject(state.subject),
            textAlign: TextAlign.center,
            style: voxText(
              18,
              weight: FontWeight.w600,
              color: const Color(0xFF7FE9FF),
              line: 24,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            formatClock(state.callSeconds),
            textAlign: TextAlign.center,
            style: voxText(
              short ? 72 : 92,
              weight: FontWeight.w300,
              line: short ? 72 : 92,
            ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
          ),
          Text.rich(
            TextSpan(
              text: '${l10n.yourCost} ',
              children: [
                TextSpan(
                  text: formatRupees(state.callChargePaise),
                  style: voxText(
                    20,
                    weight: FontWeight.w700,
                    color: VoxColors.onDark,
                    line: 30,
                  ),
                ),
              ],
            ),
            textAlign: TextAlign.center,
            style: voxText(20, color: VoxColors.onDarkSoft, line: 30),
          ),
          if (!state.voiceReady)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 28),
              child: Text(
                l10n.voiceNotReady,
                textAlign: TextAlign.center,
                style: voxText(
                  17,
                  weight: FontWeight.w600,
                  color: const Color(0xFFFFD34D),
                  line: 24,
                ),
              ),
            ),
          if (state.voiceNotice != VoiceNotice.none)
            Semantics(
              liveRegion: true,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 28),
                child: Text(
                  l10n.voiceNotice(state.voiceNotice),
                  textAlign: TextAlign.center,
                  style: voxText(
                    18,
                    weight: FontWeight.w700,
                    color: const Color(0xFFFFD34D),
                    line: 25,
                  ),
                ),
              ),
            ),
          if (state.hasVoice && state.voiceNotice == VoiceNotice.none)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 28),
              child: Text(
                state.callIsCharged ? l10n.testMoneyNote : l10n.testCallFree,
                textAlign: TextAlign.center,
                style: voxText(
                  17,
                  weight: FontWeight.w600,
                  color: VoxColors.onDarkSoft,
                  line: 24,
                ),
              ),
            ),
          if (warning != CallWarning.none)
            Semantics(
              liveRegion: true,
              child: Text(
                warning == CallWarning.thirtySeconds
                    ? l10n.warningThirtySeconds
                    : l10n.warningTwoMinutes,
                textAlign: TextAlign.center,
                style: voxText(
                  18,
                  weight: FontWeight.w700,
                  color: const Color(0xFFFFD34D),
                ),
              ),
            ),
          if (warning == CallWarning.none && state.breakReminderDue)
            Semantics(
              liveRegion: true,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 28),
                child: Text(
                  l10n.breakReminder,
                  textAlign: TextAlign.center,
                  style: voxText(
                    17,
                    weight: FontWeight.w600,
                    color: VoxColors.onDarkSoft,
                    line: 24,
                  ),
                ),
              ),
            ),
          AnimatedOpacity(
            opacity: state.muted ? 0.35 : 1,
            duration: const Duration(milliseconds: 300),
            child: const VoiceWaves(),
          ),
        ],
      ),
    );
  }
}
