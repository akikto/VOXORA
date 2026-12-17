import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../state/providers.dart';
import '../theme.dart';
import '../widgets/layout.dart';
import '../widgets/person_row.dart';

class BlockedScreen extends ConsumerWidget {
  const BlockedScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(appStateProvider);
    final l10n = context.l10n;
    return ScreenBody(
      children: [
        BackBar(onTap: state.goBack),
        const SizedBox(height: 8),
        Semantics(
          header: true,
          child: Text(
            l10n.blockedPeople,
            style: voxText(30, weight: FontWeight.w700, line: 42),
          ),
        ),
        const SizedBox(height: 14),
        if (state.blocked.isEmpty)
          Text(l10n.blockedEmpty, style: voxText(18, color: VoxColors.inkSoft)),
        for (final person in state.blocked.values)
          PersonRow(
            person: person,
            actionLabel: l10n.unblock,
            onAction: () => state.toggleBlock(person),
          ),
      ],
    );
  }
}
