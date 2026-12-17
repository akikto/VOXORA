import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../state/providers.dart';
import '../theme.dart';
import '../widgets/controls.dart';
import '../widgets/help_line.dart';
import '../widgets/layout.dart';

/// Reachable from everywhere, even before setup and with no money left.
class HelpScreen extends ConsumerWidget {
  const HelpScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(appStateProvider);
    final l10n = context.l10n;
    return ScreenBody(
      children: [
        BackBar(
          onTap: state.goBack,
          label: state.inCall ? l10n.backToCall : null,
        ),
        const SizedBox(height: 14),
        Semantics(
          header: true,
          child: Text(
            l10n.helpTitle,
            style: voxText(32, weight: FontWeight.w700, line: 44),
          ),
        ),
        const SizedBox(height: 2),
        Text(l10n.helpBody, style: voxText(19, line: 29)),
        const SizedBox(height: 18),
        HelpLine(
          title: l10n.teleManas,
          hint: l10n.teleManasHint,
          number: '14416',
          gradient: VoxGradients.card,
        ),
        const SizedBox(height: 10),
        HelpLine(
          title: l10n.emergency,
          hint: l10n.emergencyHint,
          number: '112',
          color: VoxColors.danger,
        ),
        const SizedBox(height: 12),
        Text(l10n.helpAlwaysOpen, style: voxText(17, color: VoxColors.inkSoft)),
        if (state.peer != null) ...[
          const SizedBox(height: 20),
          VoxButton(
            label: l10n.hadProblem,
            tone: ButtonTone.outlineDanger,
            height: 58,
            fontSize: 19,
            onTap: state.openProblem,
          ),
        ],
      ],
    );
  }
}
