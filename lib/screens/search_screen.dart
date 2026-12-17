import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../models.dart';
import '../state/providers.dart';
import '../theme.dart';
import '../widgets/controls.dart';
import '../widgets/notice_line.dart';
import '../widgets/searching_view.dart';

class SearchScreen extends ConsumerWidget {
  const SearchScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(appStateProvider);
    final l10n = context.l10n;
    final subject = state.subject;
    final seeks = l10n.seeks(subject, state.role, state.adviceSide);
    final widened = state.activeExpansions;
    final nobody = state.nobodyFound;
    return SearchingView(
      heading: '${l10n.searchingFor}\n$seeks',
      subject: subject,
      stopLabel: l10n.stopSearch,
      onStop: state.cancelSearch,
      middle: (widened.isNotEmpty || nobody || state.connectionLost)
          ? Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                NoticeLine(state: state, onDark: true),
                if (widened.isNotEmpty) _Widened(steps: widened),
                if (widened.isNotEmpty && nobody) const SizedBox(height: 12),
                if (nobody)
                  _NobodyFound(
                    stopped: state.searchStopped,
                    onSearchAgain: state.searchAgain,
                    onTryAdda: subject.isAdvice || subject.mood == Mood.adda
                        ? null
                        : state.searchAddaInstead,
                  ),
              ],
            )
          : null,
    );
  }
}

/// Tells the user what Smart Matching is widening, as it happens.
class _Widened extends StatelessWidget {
  const _Widened({required this.steps});

  final Set<Expansion> steps;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final names = [
      for (final step in Expansion.values)
        if (steps.contains(step)) l10n.expansion(step),
    ];
    return Semantics(
      liveRegion: true,
      child: Text(
        l10n.broadenedNow(names.join(', ')),
        textAlign: TextAlign.center,
        style: voxText(
          17,
          weight: FontWeight.w600,
          color: const Color(0xFFFFD34D),
          line: 25,
        ),
      ),
    );
  }
}

/// Says that nobody was found. Other choices are offered, never applied.
class _NobodyFound extends StatelessWidget {
  const _NobodyFound({
    required this.stopped,
    required this.onSearchAgain,
    required this.onTryAdda,
  });

  final bool stopped;
  final VoidCallback onSearchAgain;
  final VoidCallback? onTryAdda;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final tryAdda = onTryAdda;
    return Semantics(
      liveRegion: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: VoxColors.tile,
          borderRadius: BorderRadius.circular(22),
        ),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                l10n.nobodyTitle,
                textAlign: TextAlign.center,
                style: voxText(20, weight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              Text(
                stopped ? l10n.nobodyStoppedBody : l10n.nobodyBody,
                textAlign: TextAlign.center,
                style: voxText(17, color: VoxColors.onDarkSoft, line: 25),
              ),
              if (stopped) ...[
                const SizedBox(height: 14),
                VoxButton(
                  label: l10n.searchAgain,
                  height: 54,
                  fontSize: 19,
                  onTap: onSearchAgain,
                ),
              ],
              if (tryAdda != null) ...[
                const SizedBox(height: 14),
                VoxButton(
                  label: l10n.tryAdda,
                  height: 54,
                  fontSize: 19,
                  tone: stopped ? ButtonTone.outlineOnDark : ButtonTone.primary,
                  onTap: tryAdda,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
