import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../models.dart';
import '../state/app_state.dart';
import '../theme.dart';

/// One line about finding people or the connection. Takes no room when there
/// is nothing to say.
class NoticeLine extends StatelessWidget {
  const NoticeLine({super.key, required this.state, required this.onDark});

  final AppState state;
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final notice =
        state.notice ??
        (state.connectionLost ? MatchNotice.noConnection : null);
    if (notice == null) return const SizedBox.shrink();
    return Semantics(
      liveRegion: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Text(
          context.l10n.notice(notice),
          textAlign: TextAlign.center,
          style: voxText(
            17,
            weight: FontWeight.w700,
            color: onDark ? const Color(0xFFFFD34D) : VoxColors.dangerText,
            line: 24,
          ),
        ),
      ),
    );
  }
}
