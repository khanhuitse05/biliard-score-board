import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

const kCheerGold = Color(0xFFFFD54F);

/// Confetti burst with a golden frame, played once each time [active] turns on.
class CheerOverlay extends StatefulWidget {
  const CheerOverlay({super.key, required this.active});

  final bool active;

  @override
  State<CheerOverlay> createState() => _CheerOverlayState();
}

class _CheerOverlayState extends State<CheerOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2200),
  );
  List<_Confetto> _confetti = const [];

  @override
  void didUpdateWidget(covariant CheerOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active == oldWidget.active) return;
    if (widget.active && !MediaQuery.disableAnimationsOf(context)) {
      final random = math.Random();
      _confetti = List.generate(60, (_) => _Confetto.random(random));
      _controller.forward(from: 0);
    } else {
      _controller.reset();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: ClipRect(
        child: CustomPaint(
          size: Size.infinite,
          painter: _CheerPainter(_controller, _confetti),
        ),
      ),
    );
  }
}

class _Confetto {
  const _Confetto({
    required this.angle,
    required this.speed,
    required this.size,
    required this.spin,
    required this.color,
  });

  factory _Confetto.random(math.Random r) => _Confetto(
    // Fan out upwards, up to 60 degrees either side of vertical.
    angle: -math.pi / 2 + (r.nextDouble() - 0.5) * math.pi * 2 / 3,
    speed: 0.55 + r.nextDouble() * 0.75,
    size: 5 + r.nextDouble() * 5,
    spin: (r.nextDouble() - 0.5) * 16,
    color: _colors[r.nextInt(_colors.length)],
  );

  static const _colors = [
    kCheerGold,
    Color(0xFFFFFFFF),
    Color(0xFF00E5FF),
    Color(0xFFFF4081),
    Color(0xFF69F0AE),
  ];

  final double angle;
  final double speed;
  final double size;
  final double spin;
  final Color color;
}

class _CheerPainter extends CustomPainter {
  _CheerPainter(this.progress, this.confetti) : super(repaint: progress);

  final Animation<double> progress;
  final List<_Confetto> confetti;

  @override
  void paint(Canvas canvas, Size size) {
    final t = progress.value;
    if (t == 0 || t == 1) return;

    // The frame pulses twice, then fades with the confetti.
    final fade = t < 0.65 ? 1.0 : (1 - t) / 0.35;
    final pulse = 0.55 + 0.45 * math.cos(t * math.pi * 4);
    canvas.drawRect(
      (Offset.zero & size).deflate(3),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6
        ..color = kCheerGold.withValues(alpha: fade * pulse),
    );

    final origin = Offset(size.width / 2, size.height);
    final paint = Paint();
    for (final c in confetti) {
      final travel = c.speed * t * 1.9;
      final position =
          origin +
          Offset(
            math.cos(c.angle) * travel * size.width * 0.7,
            math.sin(c.angle) * travel * size.height +
                1.5 * t * t * size.height,
          );
      canvas
        ..save()
        ..translate(position.dx, position.dy)
        ..rotate(c.spin * t);
      paint.color = c.color.withValues(alpha: fade);
      canvas
        ..drawRect(
          Rect.fromCenter(
            center: Offset.zero,
            width: c.size,
            height: c.size * 0.55,
          ),
          paint,
        )
        ..restore();
    }
  }

  @override
  bool shouldRepaint(covariant _CheerPainter oldDelegate) =>
      oldDelegate.confetti != confetti;
}
