import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../state/providers.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets/controls.dart';
import '../widgets/help_line.dart';
import '../widgets/layout.dart';
import '../widgets/vox_icon.dart';
import '../widgets/vox_icon_data.dart';

/// Take or give advice. Both people always pick the same topic.
class AdviceScreen extends ConsumerWidget {
  const AdviceScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(appStateProvider);
    final l10n = context.l10n;
    final giving = state.adviceSide == AdviceSide.give;
    return ScreenBody(
      children: [
        BackBar(onTap: state.goBack),
        const SizedBox(height: 8),
        Semantics(
          header: true,
          child: Text(
            l10n.adviceTitle,
            style: voxText(30, weight: FontWeight.w700, line: 40),
          ),
        ),
        const SizedBox(height: 12),
        EvenGrid(
          columns: 2,
          gap: 10,
          children: [
            for (final side in AdviceSide.values)
              _SideTile(
                side: side,
                selected: state.adviceSide == side,
                onTap: () => state.setAdviceSide(side),
              ),
          ],
        ),
        SectionTitle(l10n.adviceTopicQuestion),
        for (final topic in AdviceTopic.values) ...[
          _TopicTile(
            topic: topic,
            selected: state.adviceTopic == topic,
            onTap: () => state.setAdviceTopic(topic),
          ),
          const SizedBox(height: 8),
        ],
        const SizedBox(height: 6),
        Text(
          l10n.adviceNotProfessional,
          style: voxText(17, weight: FontWeight.w700, line: 25),
        ),
        const SizedBox(height: 4),
        Text(
          giving ? l10n.adviceGiveNote : l10n.adviceTakeNote,
          style: voxText(17, line: 25),
        ),
        const SizedBox(height: 10),
        const DangerLine(),
        const Spacer(),
        const SizedBox(height: 20),
        Text(
          l10n.priceOf(state.rate),
          textAlign: TextAlign.center,
          style: voxText(16, color: VoxColors.inkSoft, line: 22),
        ),
        const SizedBox(height: 8),
        VoxButton(
          label: giving ? l10n.findPeople : l10n.findAdviser,
          icon: VoxIcon.search,
          onTap: state.findByAdvice,
        ),
        if (giving) ...[
          const SizedBox(height: 8),
          VoxButton(
            label: l10n.waitForCalls,
            tone: ButtonTone.outline,
            height: 54,
            fontSize: 19,
            onTap: state.waitForAdviceCalls,
          ),
        ],
      ],
    );
  }
}

class _SideTile extends StatelessWidget {
  const _SideTile({
    required this.side,
    required this.selected,
    required this.onTap,
  });

  final AdviceSide side;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? VoxColors.blueText : VoxColors.ink;
    return VoxPressable(
      onTap: onTap,
      height: 84,
      color: selected ? VoxColors.selectedFill : VoxColors.card,
      borderColor: selected ? VoxColors.blue : VoxColors.outline,
      selected: selected,
      padding: const EdgeInsets.all(8),
      child: Center(
        heightFactor: 1,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            VoxIconView(side.icon, size: 34, color: color),
            const SizedBox(height: 5),
            FitText(
              context.l10n.adviceSide(side),
              style: voxText(
                20,
                weight: FontWeight.w700,
                color: color,
                line: 26,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TopicTile extends StatelessWidget {
  const _TopicTile({
    required this.topic,
    required this.selected,
    required this.onTap,
  });

  final AdviceTopic topic;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return VoxPressable(
      onTap: onTap,
      height: 84,
      color: selected ? VoxColors.selectedFill : VoxColors.card,
      borderColor: selected ? VoxColors.blue : VoxColors.outline,
      selected: selected,
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
      child: Row(
        children: [
          VoxIconView(topic.icon, size: 36, color: VoxColors.blueText),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.l10n.topic(topic),
                  style: voxText(
                    21,
                    weight: FontWeight.w700,
                    color: selected ? VoxColors.blueText : VoxColors.ink,
                    line: 28,
                  ),
                ),
                Text(
                  context.l10n.topicHint(topic),
                  style: voxText(16, color: VoxColors.inkSoft, line: 22),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
