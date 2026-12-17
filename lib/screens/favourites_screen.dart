import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../models.dart';
import '../state/providers.dart';
import '../theme.dart';
import '../widgets/brand.dart';
import '../widgets/controls.dart';
import '../widgets/layout.dart';
import '../widgets/notice_line.dart';
import '../widgets/person_row.dart';
import '../widgets/vox_icon_data.dart';

class FavouritesScreen extends ConsumerWidget {
  const FavouritesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(appStateProvider);
    final l10n = context.l10n;
    final waiting = state.waitingFavourites;
    return ScreenBody(
      children: [
        PageTitle(l10n.favouritesTitle),
        NoticeLine(state: state, onDark: false),
        for (final person in state.mutualFavourites) ...[
          const SizedBox(height: 16),
          _MutualCard(
            person: person,
            presence: state.stateOf(person),
            onCall: () => state.callFavourite(person),
          ),
        ],
        SectionTitle(
          l10n.waitingTitle,
          padding: const EdgeInsets.only(top: 26, bottom: 10),
        ),
        if (waiting.isEmpty)
          Text(l10n.waitingEmpty, style: voxText(18, color: VoxColors.inkSoft)),
        for (final person in waiting)
          PersonRow(
            person: person,
            actionLabel: l10n.remove,
            onAction: () => state.toggleFavourite(person),
          ),
      ],
    );
  }
}

class _MutualCard extends StatelessWidget {
  const _MutualCard({
    required this.person,
    required this.presence,
    required this.onCall,
  });

  final Peer person;
  final PeerState presence;
  final VoidCallback onCall;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return LightCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const PersonAvatar(size: 68),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      person.name,
                      style: voxText(23, weight: FontWeight.w700),
                    ),
                    Text(
                      l10n.peerState(presence),
                      style: voxText(
                        17,
                        weight: FontWeight.w600,
                        color: presence == PeerState.free
                            ? VoxColors.onlineText
                            : VoxColors.inkSoft,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(l10n.mutualNote, style: voxText(18)),
          const SizedBox(height: 14),
          VoxButton(
            label: l10n.call,
            icon: VoxIcon.phone,
            height: 60,
            fontSize: 21,
            enabled: presence == PeerState.free,
            onTap: onCall,
          ),
        ],
      ),
    );
  }
}
