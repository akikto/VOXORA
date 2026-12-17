import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// The VOXORA mark: two people inside a speech bubble.
class VoxLogo extends StatelessWidget {
  const VoxLogo({super.key, this.width = 44});

  final double width;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'VOXORA logo',
      image: true,
      child: CustomPaint(
        size: Size(width, width * 104 / 120),
        painter: const _LogoPainter(),
      ),
    );
  }
}

class _LogoPainter extends CustomPainter {
  const _LogoPainter();

  static const _left = [Color(0xFF22C9F2), Color(0xFF1D6BFF)];
  static const _right = [Color(0xFF9A7BFF), Color(0xFFC62BE8)];

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 120, size.height / 104);

    final tail = Path()
      ..moveTo(24, 74)
      ..lineTo(17, 101)
      ..lineTo(50, 84)
      ..close();
    canvas.drawPath(tail, Paint()..color = const Color(0xFF1D7BFF));

    final bubble = Rect.fromCenter(
      center: const Offset(60, 45),
      width: 110,
      height: 82,
    );
    canvas.drawOval(
      bubble,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF2BE3E8), Color(0xFF2F7BFF), Color(0xFFD02BF0)],
          stops: [0, 0.45, 1],
        ).createShader(bubble),
    );

    _person(canvas, 37, _left);
    _person(canvas, 83, _right);

    final voice = Paint()
      ..color = const Color(0xFF3F8CFF)
      ..strokeWidth = 3.6
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(const Offset(54.5, 31), const Offset(54.5, 39), voice);
    canvas.drawLine(const Offset(60, 25), const Offset(60, 45), voice);
    canvas.drawLine(const Offset(65.5, 31), const Offset(65.5, 39), voice);
    canvas.restore();
  }

  void _person(Canvas canvas, double x, List<Color> colors) {
    final gradient = LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: colors,
    );
    final head = Rect.fromCircle(center: Offset(x, 33), radius: 11.5);
    canvas.drawOval(head, Paint()..shader = gradient.createShader(head));
    final body = Path()
      ..moveTo(x - 18, 70)
      ..cubicTo(x - 18, 57, x - 11, 48, x, 48)
      ..cubicTo(x + 11, 48, x + 18, 57, x + 18, 70)
      ..cubicTo(x + 13, 74, x + 7, 76, x, 76)
      ..cubicTo(x - 7, 76, x - 13, 74, x - 18, 70)
      ..close();
    canvas.drawPath(
      body,
      Paint()..shader = gradient.createShader(body.getBounds()),
    );
  }

  @override
  bool shouldRepaint(_LogoPainter old) => false;
}

/// Logo, name and tagline stacked in the middle, for dark screens.
class BrandHeader extends StatelessWidget {
  const BrandHeader({super.key, required this.logoWidth, required this.size});

  final double logoWidth;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        VoxLogo(width: logoWidth),
        const SizedBox(height: 6),
        Text(
          'VOXORA',
          style: voxText(
            size,
            weight: FontWeight.w800,
            color: VoxColors.onDark,
            line: size * 1.16,
          ).copyWith(letterSpacing: size * 0.02),
        ),
        Text(
          'Your Voice. Your Connection',
          style: voxText(16, color: VoxColors.onDarkSoft, line: 22),
        ),
      ],
    );
  }
}

/// Anonymous person picture. Real photos are never used.
class PersonAvatar extends StatelessWidget {
  const PersonAvatar({super.key, required this.size, this.ringWidth = 0});

  final double size;

  /// Width of the brand gradient ring. Zero hides it.
  final double ringWidth;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(ringWidth),
      decoration: ringWidth == 0
          ? null
          : const BoxDecoration(
              shape: BoxShape.circle,
              gradient: VoxGradients.ring,
            ),
      child: const CustomPaint(painter: _PersonPainter()),
    );
  }
}

class _PersonPainter extends CustomPainter {
  const _PersonPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 100, size.height / 100);
    final circle = Rect.fromCircle(center: const Offset(50, 50), radius: 50);
    canvas.drawOval(circle, Paint()..color = const Color(0xFF1B2A86));
    canvas.clipPath(Path()..addOval(circle));
    final fill = Paint()..color = const Color(0xFFDDE4FF);
    canvas.drawCircle(const Offset(50, 39), 17, fill);
    canvas.drawPath(
      Path()
        ..moveTo(17, 100)
        ..cubicTo(17, 76, 30, 62, 50, 62)
        ..cubicTo(70, 62, 83, 76, 83, 100)
        ..close(),
      fill,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PersonPainter old) => false;
}

/// Two people with a voice between them, used on the welcome screen.
class TalkingPair extends StatelessWidget {
  const TalkingPair({super.key});

  @override
  Widget build(BuildContext context) {
    return const ExcludeSemantics(
      child: AspectRatio(
        aspectRatio: 390 / 240,
        child: CustomPaint(painter: _PairPainter()),
      ),
    );
  }
}

class _PairPainter extends CustomPainter {
  const _PairPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 390, size.height / 240);
    _bust(canvas, 92, const [Color(0xFF35DDF5), Color(0xFF1D5CFF)]);
    _bust(canvas, 298, const [Color(0xFFA98BFF), Color(0xFFC62BE8)]);
    final voice = Paint()
      ..color = VoxColors.onDark
      ..strokeWidth = 7
      ..strokeCap = StrokeCap.round;
    const halfHeights = [9.0, 23.0, 39.0, 23.0, 9.0];
    for (var i = 0; i < halfHeights.length; i++) {
      final x = 163.0 + i * 16;
      canvas.drawLine(
        Offset(x, 85 - halfHeights[i]),
        Offset(x, 85 + halfHeights[i]),
        voice,
      );
    }
    canvas.restore();
  }

  void _bust(Canvas canvas, double x, List<Color> colors) {
    final gradient = LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: colors,
    );
    final head = Rect.fromCircle(center: Offset(x, 84), radius: 42);
    canvas.drawOval(head, Paint()..shader = gradient.createShader(head));
    final body = Path()
      ..moveTo(x - 70, 236)
      ..cubicTo(x - 70, 178, x - 42, 142, x, 142)
      ..cubicTo(x + 42, 142, x + 70, 178, x + 70, 236)
      ..close();
    canvas.drawPath(
      body,
      Paint()..shader = gradient.createShader(body.getBounds()),
    );
  }

  @override
  bool shouldRepaint(_PairPainter old) => false;
}
