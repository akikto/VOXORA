import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../state/providers.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets/controls.dart';
import '../widgets/layout.dart';
import '../widgets/vox_icon.dart';
import '../widgets/vox_icon_data.dart';

class HistoryScreen extends ConsumerWidget {
  const HistoryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(appStateProvider);
    final l10n = context.l10n;
    return ScreenBody(
      children: [
        PageTitle(l10n.history),
        const SizedBox(height: 2),
        Text(l10n.historyNote, style: voxText(18, color: VoxColors.inkSoft)),
        const SizedBox(height: 16),
        if (state.calls.isEmpty) Text(l10n.historyEmpty, style: voxText(18)),
        for (final call in state.calls) ...[
          _CallCard(
            call: call,
            favourite: state.isFavourite(call.peer),
            onFavourite: () => state.toggleFavourite(call.peer),
          ),
          const SizedBox(height: 10),
        ],
        const SizedBox(height: 8),
        Text(
          l10n.historyHeartHint,
          textAlign: TextAlign.center,
          style: voxText(17, color: VoxColors.inkSoft),
        ),
      ],
    );
  }
}

class _CallCard extends StatelessWidget {
  const _CallCard({
    required this.call,
    required this.favourite,
    required this.onFavourite,
  });

  final CallRecord call;
  final bool favourite;
  final VoidCallback onFavourite;

  @override
  Widget build(BuildContext context) {
    final strong = voxText(21, weight: FontWeight.w700);
    final l10n = context.l10n;
    final soft = voxText(16, color: VoxColors.inkSoft, line: 22);
    return LightCard(
      padding: const EdgeInsets.fromLTRB(18, 14, 8, 14),
      child: Row(
        children: [
          Expanded(
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(child: Text(call.peer.name, style: strong)),
                    Text(
                      call.settled ? formatRupees(call.chargePaise) : '…',
                      style: strong,
                    ),
                  ],
                ),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${l10n.subject(call.subject)}, ${l10n.day(call.daysAgo)}',
                        style: soft,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(l10n.duration(call.seconds), style: soft),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 4),
          SizedBox(
            width: 52,
            child: VoxPressable(
              onTap: onFavourite,
              height: 52,
              radius: 26,
              selected: favourite,
              label: favourite ? l10n.removeFavourite : l10n.addFavourite,
              child: Center(
                heightFactor: 1,
                child: VoxIconView(
                  VoxIcon.heart,
                  size: 30,
                  color: VoxColors.heart,
                  filled: favourite,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
