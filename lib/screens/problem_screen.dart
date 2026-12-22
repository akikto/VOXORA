import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../models.dart';
import '../state/providers.dart';
import '../theme.dart';
import '../widgets/controls.dart';
import '../widgets/help_line.dart';
import '../widgets/layout.dart';
import '../widgets/notice_line.dart';
import '../widgets/vox_icon.dart';
import '../widgets/vox_icon_data.dart';

/// Report or block the person from the current or the last call.
class ProblemScreen extends ConsumerWidget {
  const ProblemScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(appStateProvider);
    final l10n = context.l10n;
    final person = state.peer;
    if (person == null) return const SizedBox.shrink();
    final isBlocked = state.isBlocked(person);

    return ScreenBody(
      children: [
        BackBar(
          onTap: state.goBack,
          label: state.inCall ? l10n.backToCall : null,
        ),
        const SizedBox(height: 8),
        Semantics(
          header: true,
          child: Text(
            l10n.problemWith(person.name),
            style: voxText(27, weight: FontWeight.w700, line: 38),
          ),
        ),
        const SizedBox(height: 12),
        if (state.inCall) ...[
          VoxButton(
            label: l10n.endBlockReport,
            icon: VoxIcon.hangUp,
            tone: ButtonTone.danger,
            height: 60,
            fontSize: 19,
            onTap: state.endBlockReport,
          ),
          const SizedBox(height: 14),
        ],
        for (final reason in ReportReason.values) ...[
          _ReasonRow(
            label: l10n.reason(reason),
            selected: state.reportReason == reason,
            onTap: () => state.setReportReason(reason),
          ),
          const SizedBox(height: 8),
        ],
        if (state.reportReason == ReportReason.selfHarm) ...[
          const SizedBox(height: 4),
          Text(
            l10n.selfHarmNote,
            style: voxText(17, weight: FontWeight.w600, line: 25),
          ),
          const SizedBox(height: 8),
          const DangerLine(),
        ],
        const Spacer(),
        const SizedBox(height: 16),
        VoxButton(
          label: state.reported
              ? l10n.reportSent
              : state.reportReason == null
              ? l10n.pickReason
              : l10n.sendReport,
          enabled: !state.reported && state.reportReason != null,
          height: 60,
          fontSize: 20,
          onTap: state.sendReport,
        ),
        const SizedBox(height: 10),
        VoxButton(
          label: isBlocked
              ? l10n.blocked
              : state.inCall
              ? l10n.endAndBlock
              : l10n.block,
          tone: ButtonTone.outlineDanger,
          height: 56,
          fontSize: 19,
          onTap: () => state.toggleBlock(person),
        ),
        NoticeLine(state: state, onDark: false),
        const SizedBox(height: 6),
        Text(
          l10n.blockNote,
          textAlign: TextAlign.center,
          style: voxText(16, color: VoxColors.inkSoft, line: 23),
        ),
      ],
    );
  }
}

class _ReasonRow extends StatelessWidget {
  const _ReasonRow({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? VoxColors.blueText : VoxColors.ink;
    return VoxPressable(
      onTap: onTap,
      height: 52,
      radius: 18,
      color: selected ? VoxColors.selectedFill : VoxColors.card,
      borderColor: selected ? VoxColors.blue : VoxColors.outline,
      selected: selected,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: voxText(
                18,
                weight: FontWeight.w600,
                color: color,
                line: 25,
              ),
            ),
          ),
          if (selected) VoxIconView(VoxIcon.check, color: color),
        ],
      ),
    );
  }
}
