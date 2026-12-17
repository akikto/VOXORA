import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../state/providers.dart';
import '../widgets/searching_view.dart';

/// Someone was found and their phone is ringing.
class OutgoingScreen extends ConsumerWidget {
  const OutgoingScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(appStateProvider);
    final l10n = context.l10n;
    return SearchingView(
      heading: '${state.peer?.name ?? ''}\n${l10n.calling}',
      subject: state.subject,
      stopLabel: l10n.cancelCall,
      onStop: state.cancelSearch,
    );
  }
}
