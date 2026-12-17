import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n/l10n.dart';
import '../theme.dart';
import 'controls.dart';
import 'vox_icon.dart';
import 'vox_icon_data.dart';

/// Opens the phone app with [number] filled in. The person still has to press
/// the call button themselves.
Future<void> dialNumber(BuildContext context, String number) async {
  final messenger = ScaffoldMessenger.of(context);
  final message = context.l10n.dialFailed(number);
  var opened = false;
  try {
    opened = await launchUrl(Uri(scheme: 'tel', path: number));
  } on Exception {
    opened = false;
  }
  if (opened) return;
  messenger.showSnackBar(
    SnackBar(
      content: Text(message, style: voxText(18, color: VoxColors.onDark)),
    ),
  );
}

/// Large card that calls a help number.
class HelpLine extends StatelessWidget {
  const HelpLine({
    super.key,
    required this.title,
    required this.hint,
    required this.number,
    this.gradient,
    this.color,
  });

  final String title;
  final String hint;
  final String number;
  final Gradient? gradient;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return VoxPressable(
      onTap: () => dialNumber(context, number),
      height: 90,
      color: color,
      gradient: gradient,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      child: Row(
        children: [
          const VoxIconView(VoxIcon.phone, size: 32, color: VoxColors.onDark),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: voxText(
                    22,
                    weight: FontWeight.w700,
                    color: VoxColors.onDark,
                    line: 30,
                  ),
                ),
                Text(
                  hint,
                  style: voxText(17, color: VoxColors.onDark, line: 24),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Text(
            number,
            style: voxText(
              30,
              weight: FontWeight.w700,
              color: VoxColors.onDark,
            ),
          ),
        ],
      ),
    );
  }
}

/// Slim row that calls 112, for screens where danger may come up.
class DangerLine extends StatelessWidget {
  const DangerLine({super.key});

  static const number = '112';

  @override
  Widget build(BuildContext context) {
    final style = voxText(
      18,
      weight: FontWeight.w700,
      color: VoxColors.dangerText,
    );
    return VoxPressable(
      onTap: () => dialNumber(context, number),
      height: 54,
      radius: 18,
      color: VoxColors.card,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Row(
        children: [
          const VoxIconView(
            VoxIcon.phone,
            size: 26,
            color: VoxColors.dangerText,
          ),
          const SizedBox(width: 12),
          Expanded(child: Text(context.l10n.adviceDanger, style: style)),
          const SizedBox(width: 12),
          Text(number, style: style.copyWith(fontSize: 22)),
        ],
      ),
    );
  }
}
