import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../models.dart';
import '../theme.dart';
import 'controls.dart';
import 'vox_icon.dart';
import 'vox_icon_data.dart';

/// Bottom bar. Dark on home, light on every other tab.
class VoxNavBar extends StatelessWidget {
  const VoxNavBar({super.key, required this.current, required this.onSelect});

  final AppScreen current;
  final ValueChanged<AppScreen> onSelect;

  @override
  Widget build(BuildContext context) {
    final dark = current.isDark;
    final l10n = context.l10n;
    final tabs = [
      (AppScreen.home, VoxIcon.home, l10n.navHome),
      (AppScreen.history, VoxIcon.clock, l10n.history),
      (AppScreen.favourites, VoxIcon.heart, l10n.navFavourites),
      (AppScreen.wallet, VoxIcon.wallet, l10n.wallet),
      (AppScreen.settings, VoxIcon.gear, l10n.settings),
    ];
    return DecoratedBox(
      decoration: BoxDecoration(
        color: dark ? VoxColors.nightBar : VoxColors.card,
        border: Border(
          top: BorderSide(color: dark ? VoxColors.tileLine : VoxColors.line),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            for (final (screen, icon, label) in tabs)
              Expanded(child: _tab(screen, icon, label, dark)),
          ],
        ),
      ),
    );
  }

  Widget _tab(AppScreen screen, VoxIcon icon, String label, bool dark) {
    final active = screen == current;
    final color = dark
        ? (active ? VoxColors.onDark : VoxColors.navIdleDark)
        : (active ? VoxColors.blueText : VoxColors.inkSoft);
    return VoxPressable(
      onTap: () => onSelect(screen),
      height: 76,
      radius: 16,
      selected: active,
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Center(
        heightFactor: 1,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            VoxIconView(icon, size: 27, color: color),
            const SizedBox(height: 3),
            FitText(
              label,
              style: voxText(
                16,
                weight: FontWeight.w600,
                color: color,
                line: 22,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
