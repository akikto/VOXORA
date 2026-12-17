import 'package:material_ui/material_ui.dart';

import 'vox_icon_data.dart';

/// Draws a [VoxIcon] in the current icon or text color.
class VoxIconView extends StatelessWidget {
  const VoxIconView(
    this.icon, {
    super.key,
    this.size = 24,
    this.color,
    this.filled = false,
  });

  final VoxIcon icon;
  final double size;
  final Color? color;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final resolved =
        color ??
        DefaultTextStyle.of(context).style.color ??
        const Color(0xFF0B1040);
    return ExcludeSemantics(
      child: CustomPaint(
        size: Size.square(size),
        painter: _VoxIconPainter(
          icon: icon,
          color: resolved,
          filled: filled || icon == VoxIcon.hangUp,
        ),
      ),
    );
  }
}

class _VoxIconPainter extends CustomPainter {
  const _VoxIconPainter({
    required this.icon,
    required this.color,
    required this.filled,
  });

  final VoxIcon icon;
  final Color color;
  final bool filled;

  static final Map<VoxIcon, Path> _cache = {};

  @override
  void paint(Canvas canvas, Size size) {
    final path = _cache.putIfAbsent(icon, () => _parse(icon.pathData));
    canvas.save();
    canvas.scale(size.width / 24, size.height / 24);
    if (filled) canvas.drawPath(path, Paint()..color = color);
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_VoxIconPainter old) =>
      old.icon != icon || old.color != color || old.filled != filled;

  static Path _parse(String data) {
    final tokens = data.split(' ');
    final path = Path();
    var i = 0;
    double next() => double.parse(tokens[i++]);
    while (i < tokens.length) {
      switch (tokens[i++]) {
        case 'M':
          path.moveTo(next(), next());
        case 'L':
          path.lineTo(next(), next());
        case 'C':
          path.cubicTo(next(), next(), next(), next(), next(), next());
        case 'Z':
          path.close();
      }
    }
    return path;
  }
}
