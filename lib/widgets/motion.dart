import 'package:material_ui/material_ui.dart';

/// Repeats an animation from 0 to 1, or holds still when the phone asks for
/// reduced motion.
class LoopBuilder extends StatefulWidget {
  const LoopBuilder({
    super.key,
    required this.duration,
    required this.builder,
    this.stillValue = 0,
  });

  final Duration duration;
  final Widget Function(BuildContext context, double value) builder;

  /// Value used when motion is turned off.
  final double stillValue;

  @override
  State<LoopBuilder> createState() => _LoopBuilderState();
}

class _LoopBuilderState extends State<LoopBuilder>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: widget.duration,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.stop();
      _controller.value = widget.stillValue;
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) => widget.builder(context, _controller.value),
    );
  }
}

/// Drifting voice waves. This is the glow that runs through every dark screen.
class VoiceWaves extends StatelessWidget {
  const VoiceWaves({super.key});

  static const double height = 200;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: RepaintBoundary(
        child: SizedBox(
          height: height,
          width: double.infinity,
          child: LoopBuilder(
            duration: const Duration(seconds: 80),
            builder: (context, value) =>
                CustomPaint(painter: _WavesPainter(value)),
          ),
        ),
      ),
    );
  }
}

class _WavesPainter extends CustomPainter {
  const _WavesPainter(this.progress);

  final double progress;

  static const double _period = 390;
  static const _colors = LinearGradient(
    tileMode: TileMode.repeated,
    colors: [
      Color(0xFF2F7BFF),
      Color(0xFF19C8FF),
      Color(0xFFB02BE8),
      Color(0xFF2F7BFF),
    ],
    stops: [0, 0.35, 0.7, 1],
  );

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    // Whole numbers of passes per loop keep the repeat seamless.
    _layer(canvas, size, passes: 5, start: 0, draw: _slowLayer);
    _layer(canvas, size, passes: 8, start: 0.3, draw: _fastLayer);
    canvas.restore();
  }

  void _layer(
    Canvas canvas,
    Size size, {
    required int passes,
    required double start,
    required void Function(Canvas canvas) draw,
  }) {
    final shift = (progress * passes + start) % 1;
    canvas.save();
    canvas.scale(size.width / _period, size.height / VoiceWaves.height);
    canvas.translate(-shift * _period, 0);
    draw(canvas);
    canvas.restore();
  }

  void _slowLayer(Canvas canvas) {
    canvas.drawPath(_ribbon(88, 120, 34, 40), _fill(0.32));
    canvas.drawPath(_line(88, 120), _stroke(9, 0.25));
    canvas.drawPath(_line(88, 120), _stroke(2.5, 1));
  }

  void _fastLayer(Canvas canvas) {
    canvas.drawPath(_ribbon(96, 70, 26, 60), _fill(0.28));
    canvas.drawPath(_line(96, 70), _stroke(2, 1));
    canvas.drawPath(_line(112, -90), _stroke(8, 0.18));
    canvas.drawPath(
      _line(112, -90),
      Paint()
        ..color = const Color(0xE6BFD0FF)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
  }

  Paint _fill(double opacity) => Paint()
    ..color = Color.fromRGBO(0, 0, 0, opacity)
    ..shader = _colors.createShader(
      const Rect.fromLTWH(0, 0, _period, VoiceWaves.height),
    );

  Paint _stroke(double width, double opacity) => _fill(opacity)
    ..style = PaintingStyle.stroke
    ..strokeWidth = width;

  /// A smooth wave around [y], two periods long.
  Path _line(double y, double bend) {
    final path = Path()..moveTo(0, y);
    var sign = -1;
    for (var x = 0.0; x < _period * 2; x += _period / 2) {
      path.quadraticBezierTo(
        x + _period / 4,
        y + sign * bend,
        x + _period / 2,
        y,
      );
      sign = -sign;
    }
    return path;
  }

  /// The area between two waves. The lower one sits [gap] below the upper.
  Path _ribbon(double y, double bend, double gap, double lowerBend) {
    final path = _line(y, bend)..lineTo(_period * 2, y + gap);
    var sign = 1;
    for (var x = _period * 2; x > 0; x -= _period / 2) {
      path.quadraticBezierTo(
        x - _period / 4,
        y + gap + sign * lowerBend,
        x - _period / 2,
        y + gap,
      );
      sign = -sign;
    }
    return path..close();
  }

  @override
  bool shouldRepaint(_WavesPainter old) => old.progress != progress;
}

/// Rings that grow and fade around [child].
class PulseRings extends StatelessWidget {
  const PulseRings({
    super.key,
    required this.size,
    required this.colors,
    required this.duration,
    required this.fromScale,
    required this.toScale,
    required this.child,
    this.strokeWidth = 3,
  });

  final double size;
  final List<Color> colors;
  final Duration duration;
  final double fromScale;
  final double toScale;
  final double strokeWidth;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned.fill(
            child: LoopBuilder(
              duration: duration,
              stillValue: 0.3,
              builder: (context, value) => CustomPaint(
                painter: _RingsPainter(
                  progress: value,
                  colors: colors,
                  fromScale: fromScale,
                  toScale: toScale,
                  strokeWidth: strokeWidth,
                ),
              ),
            ),
          ),
          child,
        ],
      ),
    );
  }
}

class _RingsPainter extends CustomPainter {
  const _RingsPainter({
    required this.progress,
    required this.colors,
    required this.fromScale,
    required this.toScale,
    required this.strokeWidth,
  });

  final double progress;
  final List<Color> colors;
  final double fromScale;
  final double toScale;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    for (var i = 0; i < colors.length; i++) {
      final phase = (progress + i / colors.length) % 1;
      final scale = fromScale + (toScale - fromScale) * phase;
      final fade = Color.lerp(colors[i], colors[i].withAlpha(0), phase);
      canvas.drawCircle(
        size.center(Offset.zero),
        size.width / 2 * scale,
        Paint()
          ..color = fade ?? colors[i]
          ..style = PaintingStyle.stroke
          ..strokeWidth = strokeWidth,
      );
    }
  }

  @override
  bool shouldRepaint(_RingsPainter old) => old.progress != progress;
}
