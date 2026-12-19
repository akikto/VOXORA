import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../theme.dart';
import 'brand.dart';
import 'vox_icon.dart';
import 'vox_icon_data.dart';
import 'controls.dart';

/// Fills the screen on tall phones and scrolls on short ones.
///
/// A [Spacer] inside [children] works, so buttons can sit at the bottom.
class ScreenBody extends StatelessWidget {
  const ScreenBody({
    super.key,
    required this.children,
    this.padding = const EdgeInsets.fromLTRB(20, 16, 20, 24),
    this.align = CrossAxisAlignment.stretch,
    this.pinned,
  });

  final List<Widget> children;
  final EdgeInsets padding;
  final CrossAxisAlignment align;

  /// Stays at the bottom of the screen whatever the size of the phone or the
  /// text, for buttons a person must never have to look for, such as the one
  /// that ends a call. Only [children] scroll.
  final Widget? pinned;

  @override
  Widget build(BuildContext context) {
    final bottom = pinned;
    if (bottom == null) return SafeArea(child: _scrolling());
    return SafeArea(
      child: LayoutBuilder(
        builder: (context, box) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: _scrolling()),
            // On a very small screen this part scrolls too, showing its
            // lower end first.
            ConstrainedBox(
              constraints: BoxConstraints(maxHeight: box.maxHeight * 0.7),
              child: SingleChildScrollView(reverse: true, child: bottom),
            ),
          ],
        ),
      ),
    );
  }

  Widget _scrolling() => LayoutBuilder(
    builder: (context, box) => SingleChildScrollView(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minHeight: box.maxHeight,
          minWidth: box.maxWidth,
        ),
        child: IntrinsicHeight(
          child: Padding(
            padding: padding,
            child: Column(crossAxisAlignment: align, children: children),
          ),
        ),
      ),
    ),
  );
}

/// True on a phone with little height, where pictures make room for words.
bool isShortScreen(BuildContext context) =>
    MediaQuery.sizeOf(context).height < 780;

/// Dark background that keeps default text white.
class DarkBackdrop extends StatelessWidget {
  const DarkBackdrop({
    super.key,
    required this.child,
    required this.decorations,
  });

  final Widget child;

  /// Painted in order, so later ones cover earlier ones.
  final List<BoxDecoration> decorations;

  @override
  Widget build(BuildContext context) {
    return DefaultTextStyle.merge(
      style: voxText(18, color: VoxColors.onDark),
      child: Stack(
        fit: StackFit.expand,
        children: [
          for (final decoration in decorations)
            DecoratedBox(decoration: decoration),
          child,
        ],
      ),
    );
  }
}

/// Title row with the logo, used on every light tab.
class PageTitle extends StatelessWidget {
  const PageTitle(this.title, {super.key});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              header: true,
              child: Text(
                title,
                style: voxText(30, weight: FontWeight.w700, line: 42),
              ),
            ),
          ),
          const SizedBox(width: 12),
          const VoxLogo(),
        ],
      ),
    );
  }
}

/// Back button on the left and the logo on the right.
class BackBar extends StatelessWidget {
  const BackBar({super.key, required this.onTap, this.label});

  final VoidCallback onTap;

  /// Defaults to "Back" in the app language.
  final String? label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Flexible(
          child: VoxPressable(
            onTap: onTap,
            radius: 24,
            padding: const EdgeInsets.only(right: 12),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const VoxIconView(VoxIcon.back, size: 26, color: VoxColors.ink),
                const SizedBox(width: 6),
                Flexible(
                  child: FitText(
                    label ?? context.l10n.back,
                    style: voxText(
                      19,
                      weight: FontWeight.w600,
                      color: VoxColors.ink,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const VoxLogo(),
      ],
    );
  }
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(
    this.text, {
    super.key,
    this.size = 21,
    this.padding = const EdgeInsets.only(top: 18, bottom: 8),
  });

  final String text;
  final double size;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding,
      child: Semantics(
        header: true,
        child: Text(text, style: voxText(size, weight: FontWeight.w700)),
      ),
    );
  }
}

/// White rounded surface for light screens.
class LightCard extends StatelessWidget {
  const LightCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
  });

  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: VoxColors.card,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Padding(padding: padding, child: child),
    );
  }
}

/// Label on the left, value on the right.
class ValueRow extends StatelessWidget {
  const ValueRow({
    super.key,
    required this.label,
    required this.value,
    this.strong = false,
    this.divided = true,
  });

  final String label;
  final String value;
  final bool strong;

  /// Draws a thin line above the row.
  final bool divided;

  @override
  Widget build(BuildContext context) {
    final style = voxText(
      19,
      weight: strong ? FontWeight.w700 : FontWeight.w400,
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        border: divided
            ? const Border(top: BorderSide(color: VoxColors.line))
            : null,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            Expanded(child: Text(label, style: style)),
            const SizedBox(width: 12),
            Text(value, style: style),
          ],
        ),
      ),
    );
  }
}
