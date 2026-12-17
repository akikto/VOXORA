import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import 'vox_icon.dart';
import 'vox_icon_data.dart';

/// Single-line text that shrinks instead of being cut off.
class FitText extends StatelessWidget {
  const FitText(this.text, {super.key, required this.style});

  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(text, maxLines: 1, softWrap: false, style: style),
    );
  }
}

/// The one tappable surface behind every button, tile and card.
class VoxPressable extends StatelessWidget {
  const VoxPressable({
    super.key,
    required this.onTap,
    required this.child,
    this.height,
    this.radius = 22,
    this.color,
    this.gradient,
    this.borderColor,
    this.borderWidth = 2,
    this.shadows,
    this.padding = EdgeInsets.zero,
    this.selected,
    this.label,
  });

  final VoidCallback? onTap;
  final Widget child;

  /// Smallest height. The surface grows when the text needs more room.
  final double? height;
  final double radius;
  final Color? color;
  final Gradient? gradient;
  final Color? borderColor;
  final double borderWidth;
  final List<BoxShadow>? shadows;
  final EdgeInsets padding;

  /// Read aloud by screen readers when the control can be selected.
  final bool? selected;

  /// Screen reader label for controls without visible text.
  final String? label;

  @override
  Widget build(BuildContext context) {
    final corners = BorderRadius.circular(radius);
    final line = borderColor;
    return Semantics(
      button: true,
      enabled: onTap != null,
      selected: selected,
      label: label,
      child: Material(
        type: MaterialType.transparency,
        child: Ink(
          decoration: BoxDecoration(
            color: gradient == null ? color : null,
            gradient: gradient,
            borderRadius: corners,
            border: line == null
                ? null
                : Border.all(color: line, width: borderWidth),
            boxShadow: shadows,
          ),
          child: InkWell(
            onTap: onTap,
            borderRadius: corners,
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: height ?? 48),
              child: Padding(padding: padding, child: child),
            ),
          ),
        ),
      ),
    );
  }
}

enum ButtonTone { primary, danger, outline, outlineOnDark, outlineDanger }

/// Large pill button.
class VoxButton extends StatelessWidget {
  const VoxButton({
    super.key,
    required this.label,
    required this.onTap,
    this.icon,
    this.tone = ButtonTone.primary,
    this.height = 64,
    this.fontSize = 22,
    this.glow = false,
    this.enabled = true,
  });

  final String label;
  final VoidCallback onTap;
  final VoxIcon? icon;
  final ButtonTone tone;
  final double height;
  final double fontSize;
  final bool glow;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final foreground = switch (tone) {
      ButtonTone.primary ||
      ButtonTone.danger ||
      ButtonTone.outlineOnDark => VoxColors.onDark,
      ButtonTone.outline => VoxColors.blueText,
      ButtonTone.outlineDanger => VoxColors.dangerText,
    };
    final outline = switch (tone) {
      ButtonTone.primary || ButtonTone.danger => null,
      ButtonTone.outlineOnDark => VoxColors.onDark,
      ButtonTone.outline => VoxColors.blue,
      ButtonTone.outlineDanger => VoxColors.dangerText,
    };
    final background = switch (tone) {
      ButtonTone.danger => VoxColors.danger,
      ButtonTone.primary => enabled ? null : const Color(0xFF5E6791),
      _ => null,
    };
    final leading = icon;
    return VoxPressable(
      onTap: enabled ? onTap : null,
      height: height,
      radius: height / 2,
      color: background,
      gradient: tone == ButtonTone.primary && enabled
          ? VoxGradients.primary
          : null,
      borderColor: outline,
      shadows: glow
          ? const [BoxShadow(color: Color(0xFF2F55FF), blurRadius: 28)]
          : null,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Center(
        heightFactor: 1,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (leading != null) ...[
              VoxIconView(leading, size: fontSize + 4, color: foreground),
              const SizedBox(width: 12),
            ],
            Flexible(
              child: FitText(
                label,
                style: voxText(
                  fontSize,
                  weight: FontWeight.w700,
                  color: foreground,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Plain text button with a full-size touch area.
class VoxTextButton extends StatelessWidget {
  const VoxTextButton({
    super.key,
    required this.label,
    required this.onTap,
    required this.color,
    this.icon,
  });

  final String label;
  final VoidCallback onTap;
  final Color color;
  final VoxIcon? icon;

  @override
  Widget build(BuildContext context) {
    final leading = icon;
    return VoxPressable(
      onTap: onTap,
      radius: 24,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Center(
        widthFactor: 1,
        heightFactor: 1,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (leading != null) ...[
              VoxIconView(leading, color: color),
              const SizedBox(width: 8),
            ],
            Flexible(
              child: FitText(
                label,
                style: voxText(18, weight: FontWeight.w600, color: color),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Round icon button, with an optional caption under it.
class VoxRoundButton extends StatelessWidget {
  const VoxRoundButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.size = 76,
    this.iconSize = 32,
    this.color = VoxColors.control,
    this.iconColor = VoxColors.onDark,
    this.borderColor,
    this.shadows,
    this.showLabel = true,
    this.selected,
    this.labelSize = 18,
  });

  final VoxIcon icon;
  final String label;
  final VoidCallback onTap;
  final double size;
  final double iconSize;
  final Color? color;
  final Color iconColor;
  final Color? borderColor;
  final List<BoxShadow>? shadows;
  final bool showLabel;
  final bool? selected;
  final double labelSize;

  @override
  Widget build(BuildContext context) {
    final button = SizedBox.square(
      dimension: size,
      child: VoxPressable(
        onTap: onTap,
        height: size,
        radius: size / 2,
        color: color,
        borderColor: borderColor,
        borderWidth: 1.5,
        shadows: shadows,
        selected: selected,
        label: label,
        child: Center(
          child: VoxIconView(icon, size: iconSize, color: iconColor),
        ),
      ),
    );
    if (!showLabel) return button;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        button,
        const SizedBox(height: 8),
        ExcludeSemantics(
          child: FitText(
            label,
            style: voxText(
              labelSize,
              weight: FontWeight.w600,
              color: VoxColors.onDark,
            ),
          ),
        ),
      ],
    );
  }
}

/// Lays out [children] in equal columns without needing a fixed row height.
class EvenGrid extends StatelessWidget {
  const EvenGrid({
    super.key,
    required this.columns,
    required this.children,
    this.gap = 8,
  });

  final int columns;
  final List<Widget> children;
  final double gap;

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var start = 0; start < children.length; start += columns) {
      if (start > 0) rows.add(SizedBox(height: gap));
      rows.add(
        Row(
          children: [
            for (var i = start; i < start + columns; i++) ...[
              if (i > start) SizedBox(width: gap),
              Expanded(
                child: i < children.length
                    ? children[i]
                    : const SizedBox.shrink(),
              ),
            ],
          ],
        ),
      );
    }
    return Column(mainAxisSize: MainAxisSize.min, children: rows);
  }
}

/// Selectable pill for light screens.
class ChoicePill extends StatelessWidget {
  const ChoicePill({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.height = 50,
    this.fontSize = 18,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final double height;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    return VoxPressable(
      onTap: onTap,
      height: height,
      radius: height / 2,
      color: selected ? VoxColors.selectedFill : VoxColors.card,
      borderColor: selected ? VoxColors.blue : VoxColors.outline,
      selected: selected,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Center(
        heightFactor: 1,
        child: FitText(
          label,
          style: voxText(
            fontSize,
            weight: FontWeight.w600,
            color: selected ? VoxColors.blueText : VoxColors.ink,
          ),
        ),
      ),
    );
  }
}

/// Selectable tile with an icon, for the dark home screen.
class DarkTile extends StatelessWidget {
  const DarkTile({
    super.key,
    required this.icon,
    required this.label,
    required this.tint,
    required this.selected,
    required this.onTap,
    this.height = 84,
  });

  final VoxIcon icon;
  final String label;
  final Color tint;
  final bool selected;
  final VoidCallback onTap;
  final double height;

  @override
  Widget build(BuildContext context) {
    return VoxPressable(
      onTap: onTap,
      height: height,
      radius: 20,
      color: VoxColors.tile,
      gradient: selected ? VoxGradients.tileOn : null,
      borderColor: selected ? VoxColors.tileLineOn : VoxColors.tileLine,
      borderWidth: 1.5,
      selected: selected,
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
      child: Center(
        heightFactor: 1,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            VoxIconView(
              icon,
              size: 32,
              color: selected ? VoxColors.onDark : tint,
            ),
            const SizedBox(height: 5),
            FitText(
              label,
              style: voxText(
                18,
                weight: FontWeight.w600,
                color: VoxColors.onDark,
                line: 24,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// On or off row used in settings.
class SwitchRow extends StatelessWidget {
  const SwitchRow({
    super.key,
    required this.title,
    required this.hint,
    required this.value,
    required this.onTap,
  });

  final String title;
  final String hint;
  final bool value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      toggled: value,
      child: VoxPressable(
        onTap: onTap,
        height: 80,
        radius: 18,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
        child: Row(
          children: [
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: voxText(19, weight: FontWeight.w600)),
                  Text(
                    hint,
                    style: voxText(16, color: VoxColors.inkSoft, line: 22),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 14),
            AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              width: 58,
              height: 34,
              padding: const EdgeInsets.all(4),
              alignment: value ? Alignment.centerRight : Alignment.centerLeft,
              decoration: BoxDecoration(
                color: value ? VoxColors.blue : VoxColors.switchOff,
                borderRadius: BorderRadius.circular(17),
              ),
              child: const DecoratedBox(
                decoration: BoxDecoration(
                  color: VoxColors.card,
                  shape: BoxShape.circle,
                ),
                child: SizedBox.square(dimension: 26),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
