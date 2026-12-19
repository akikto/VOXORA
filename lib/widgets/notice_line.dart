import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../models.dart';
import '../state/app_state.dart';
import '../theme.dart';
import 'controls.dart';

/// One line about finding people or the connection. Takes no room when there
/// is nothing to say.
///
/// When the line is about the connection, tapping it shows what the server
/// said. That is for support: it holds no personal details.
class NoticeLine extends StatelessWidget {
  const NoticeLine({super.key, required this.state, required this.onDark});

  final AppState state;
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final lost = state.notice == null && state.connectionLost;
    final notice =
        state.notice ??
        (lost
            ? (state.serverRefusing
                  ? MatchNotice.serverTrouble
                  : MatchNotice.noConnection)
            : state.saveNotice);
    if (notice == null) return const SizedBox.shrink();
    final detail = lost ? state.connectionDetail : null;
    final line = Padding(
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
    );
    return Semantics(
      liveRegion: true,
      child: detail == null
          ? line
          : GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _showDetails(context, detail),
              child: line,
            ),
    );
  }

  void _showDetails(BuildContext context, String detail) {
    final l10n = context.l10n;
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: VoxColors.paper,
        scrollable: true,
        title: Text(
          l10n.detailsTitle,
          style: voxText(24, weight: FontWeight.w700),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SelectableText(detail, style: voxText(17, line: 24)),
            const SizedBox(height: 12),
            Text(
              l10n.detailsHint,
              style: voxText(16, color: VoxColors.inkSoft, line: 22),
            ),
            const SizedBox(height: 16),
            VoxButton(
              label: l10n.ok,
              height: 56,
              fontSize: 19,
              onTap: () => Navigator.of(context).pop(),
            ),
          ],
        ),
      ),
    );
  }
}
