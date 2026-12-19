import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../models.dart';
import '../theme.dart';
import 'brand.dart';
import 'controls.dart';
import 'layout.dart';
import 'motion.dart';
import 'vox_icon.dart';

/// Shared look of the searching and the calling screens.
class SearchingView extends StatelessWidget {
  const SearchingView({
    super.key,
    required this.heading,
    required this.subject,
    required this.stopLabel,
    required this.onStop,
    this.middle,
  });

  final String heading;
  final CallSubject subject;
  final String stopLabel;
  final VoidCallback onStop;

  /// Extra content under the topic, such as the "nobody found" choices.
  final Widget? middle;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final extra = middle;
    final note = subject.isAdvice
        ? l10n.adviceNotProfessional
        : (subject.isTender || subject.mood == Mood.heart)
        ? l10n.notCounsellor
        : null;
    return DarkBackdrop(
      decorations: const [
        BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(0, -0.36),
            radius: 1.1,
            colors: [Color(0xFF2230B8), Color(0xFF0B1458), VoxColors.night],
            stops: [0, 0.55, 1],
          ),
        ),
      ],
      child: ScreenBody(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
        pinned: Padding(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                l10n.searchFree,
                textAlign: TextAlign.center,
                style: voxText(18, color: VoxColors.onDarkSoft),
              ),
              const SizedBox(height: 14),
              VoxButton(
                label: stopLabel,
                tone: ButtonTone.outlineOnDark,
                fontSize: 21,
                onTap: onStop,
              ),
            ],
          ),
        ),
        children: [
          const Center(
            child: PulseRings(
              size: 280,
              colors: [VoxColors.cyan, Color(0xFF6E7BFF), Color(0xFFD04BF2)],
              duration: Duration(milliseconds: 3600),
              fromScale: 0.5,
              toScale: 1,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: VoxColors.nightBar,
                  shape: BoxShape.circle,
                ),
                child: SizedBox.square(
                  dimension: 146,
                  child: Center(child: VoxLogo(width: 102)),
                ),
              ),
            ),
          ),
          const SizedBox(height: 22),
          Semantics(
            header: true,
            liveRegion: true,
            child: Text(
              heading,
              textAlign: TextAlign.center,
              style: voxText(30, weight: FontWeight.w700, line: 42),
            ),
          ),
          const SizedBox(height: 14),
          Center(child: _SubjectChip(subject: subject)),
          if (note != null) ...[
            const SizedBox(height: 16),
            Text(
              note,
              textAlign: TextAlign.center,
              style: voxText(17, color: VoxColors.onDarkSoft, line: 25),
            ),
          ],
          if (extra != null) ...[const SizedBox(height: 18), extra],
        ],
      ),
    );
  }
}

class _SubjectChip extends StatelessWidget {
  const _SubjectChip({required this.subject});

  final CallSubject subject;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: VoxColors.control,
        borderRadius: BorderRadius.circular(23),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            VoxIconView(subject.icon, color: VoxColors.onDark),
            const SizedBox(width: 10),
            Flexible(
              child: FitText(
                context.l10n.subject(subject),
                style: voxText(
                  18,
                  weight: FontWeight.w600,
                  color: VoxColors.onDark,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
