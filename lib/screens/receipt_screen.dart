import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../models.dart';
import '../state/providers.dart';
import '../theme.dart';
import '../widgets/controls.dart';
import '../widgets/layout.dart';
import '../widgets/vox_icon.dart';
import '../widgets/vox_icon_data.dart';

class ReceiptScreen extends ConsumerWidget {
  const ReceiptScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(appStateProvider);
    final l10n = context.l10n;
    final call = state.calls.firstOrNull;
    if (call == null) return const SizedBox.shrink();
    final person = call.peer;
    // Until the server has settled the call no amount is shown.
    final charge = call.settled ? formatRupees(call.chargePaise) : '…';
    final tender = call.subject.isTender;

    return ScreenBody(
      children: [
        PageTitle(l10n.callOver),
        const SizedBox(height: 2),
        Text(
          '${person.name}, ${l10n.duration(call.seconds)}',
          style: voxText(19, color: VoxColors.inkSoft),
        ),
        const SizedBox(height: 14),
        LightCard(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
          child: Column(
            children: [
              ValueRow(
                label: l10n.yourCost,
                value: charge,
                strong: true,
                divided: false,
              ),
              ValueRow(label: l10n.peerCost(person.name), value: charge),
              ValueRow(
                label: l10n.balanceLeft,
                value: call.settled ? formatRupees(state.balancePaise) : '…',
              ),
            ],
          ),
        ),
        if (!call.settled || call.moneyEnded)
          Semantics(
            liveRegion: true,
            child: Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(
                call.settled ? l10n.moneyEnded : l10n.settling,
                style: voxText(18, weight: FontWeight.w600, line: 25),
              ),
            ),
          ),
        SectionTitle(tender ? l10n.howAreYouNow : l10n.howWasIt, size: 22),
        EvenGrid(
          columns: 3,
          children: [
            for (final rating in CallRating.values)
              ChoicePill(
                label: l10n.rating(rating),
                selected: state.rating == rating,
                onTap: () => state.setRating(rating),
                height: 56,
              ),
          ],
        ),
        if (tender) ...[
          const SizedBox(height: 10),
          VoxButton(
            label: l10n.talkToSomeone,
            icon: VoxIcon.help,
            tone: ButtonTone.outline,
            height: 56,
            fontSize: 18,
            onTap: state.openHelp,
          ),
        ],
        if (!state.isBlocked(person)) ...[
          const SizedBox(height: 14),
          _TalkAgain(
            chosen: state.isFavourite(person),
            onTap: () => state.toggleFavourite(person),
          ),
        ],
        const Spacer(),
        const SizedBox(height: 20),
        VoxButton(label: l10n.ok, onTap: state.goBack),
        const SizedBox(height: 4),
        VoxTextButton(
          label: state.reported ? l10n.reportSent : l10n.hadProblem,
          color: VoxColors.dangerText,
          onTap: state.openProblem,
        ),
      ],
    );
  }
}

/// Both people must choose this before either of them finds out.
class _TalkAgain extends StatelessWidget {
  const _TalkAgain({required this.chosen, required this.onTap});

  final bool chosen;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return VoxPressable(
      onTap: onTap,
      height: 76,
      color: VoxColors.card,
      selected: chosen,
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
      child: Row(
        children: [
          VoxIconView(
            VoxIcon.heart,
            size: 34,
            color: VoxColors.heart,
            filled: chosen,
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  chosen ? l10n.talkAgainOn : l10n.talkAgain,
                  style: voxText(19, weight: FontWeight.w700),
                ),
                Text(
                  l10n.talkAgainHint,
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
