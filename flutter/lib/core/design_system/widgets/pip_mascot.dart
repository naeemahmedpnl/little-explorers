import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../app_colors.dart';
import '../app_theme.dart';

enum PipMood { happy, cheer, oops, think }

/// Vector placeholder for Pip until the Rive file from the 3D artist lands.
///
/// Swap the painter for a `RiveAnimation` with the same [PipMood] → state
/// machine mapping (idle/cheer/oops/think) — callers do not need to change.
class PipMascot extends StatefulWidget {
  const PipMascot({super.key, this.size = 120, this.mood = PipMood.happy, this.animate = true});

  final double size;
  final PipMood mood;
  final bool animate;

  @override
  State<PipMascot> createState() => _PipMascotState();
}

class _PipMascotState extends State<PipMascot> with SingleTickerProviderStateMixin {
  late final AnimationController _bob = AnimationController(vsync: this, duration: const Duration(seconds: 3));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (widget.animate && !context.reduceMotion) {
      if (!_bob.isAnimating) _bob.repeat();
    } else {
      _bob.stop();
    }
  }

  @override
  void dispose() {
    _bob.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: AnimatedBuilder(
        animation: _bob,
        builder: (context, child) => Transform.translate(
          offset: Offset(0, -6 * math.sin(_bob.value * 2 * math.pi).abs()),
          child: child,
        ),
        child: CustomPaint(size: Size.square(widget.size), painter: _PipPainter(widget.mood)),
      ),
    );
  }
}

class _PipPainter extends CustomPainter {
  _PipPainter(this.mood);

  final PipMood mood;

  @override
  void paint(Canvas canvas, Size size) {
    // Artwork is drawn on a 200×200 grid (same coordinates as the design SVG).
    canvas.scale(size.width / 200, size.height / 200);
    final fur = Paint()
      ..shader = const RadialGradient(
        center: Alignment(-.3, -.45),
        radius: .9,
        colors: [Color(0xFFFFC07A), AppColors.mascot, AppColors.mascotShade],
        stops: [0, .55, 1],
      ).createShader(const Rect.fromLTWH(20, 10, 160, 170));
    final ink = Paint()..color = AppColors.ink;
    final stroke = Paint()
      ..color = AppColors.ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6
      ..strokeCap = StrokeCap.round;

    // Ears
    canvas.drawPath(_poly([const Offset(50, 82), const Offset(34, 18), const Offset(92, 54)]), fur);
    canvas.drawPath(_poly([const Offset(150, 82), const Offset(166, 18), const Offset(108, 54)]), fur);
    final innerEar = Paint()..color = const Color(0x803A2340);
    canvas.drawPath(_poly([const Offset(54, 68), const Offset(45, 32), const Offset(78, 54)]), innerEar);
    canvas.drawPath(_poly([const Offset(146, 68), const Offset(155, 32), const Offset(122, 54)]), innerEar);

    // Head
    final head = Path()
      ..moveTo(100, 46)
      ..cubicTo(150, 46, 172, 82, 168, 118)
      ..cubicTo(164, 154, 134, 178, 100, 178)
      ..cubicTo(66, 178, 36, 154, 32, 118)
      ..cubicTo(28, 82, 50, 46, 100, 46)
      ..close();
    canvas.drawPath(head, fur);
    canvas.drawOval(const Rect.fromLTWH(50, 64, 32, 18), Paint()..color = const Color(0x59FFFFFF));

    // Muzzle
    final muzzle = Path()
      ..moveTo(100, 106)
      ..cubicTo(126, 106, 150, 122, 150, 144)
      ..cubicTo(150, 164, 126, 176, 100, 176)
      ..cubicTo(74, 176, 50, 164, 50, 144)
      ..cubicTo(50, 122, 74, 106, 100, 106)
      ..close();
    canvas.drawPath(muzzle, Paint()..color = AppColors.cream);

    // Eyes
    switch (mood) {
      case PipMood.cheer:
        canvas.drawPath(
          Path()
            ..moveTo(64, 112)
            ..quadraticBezierTo(76, 98, 88, 112),
          stroke,
        );
        canvas.drawPath(
          Path()
            ..moveTo(112, 112)
            ..quadraticBezierTo(124, 98, 136, 112),
          stroke,
        );
      case PipMood.think:
        _eye(canvas, ink, const Offset(72, 104));
        _eye(canvas, ink, const Offset(120, 104));
      case PipMood.happy || PipMood.oops:
        _eye(canvas, ink, const Offset(76, 110));
        _eye(canvas, ink, const Offset(124, 110));
    }
    if (mood == PipMood.oops) {
      final brow = Paint()
        ..color = const Color(0xFF7A3510)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(const Offset(66, 97), const Offset(86, 91), brow);
      canvas.drawLine(const Offset(134, 97), const Offset(114, 91), brow);
    }

    // Nose
    canvas.drawOval(Rect.fromCenter(center: const Offset(100, 134), width: 22, height: 16), ink);

    // Mouth
    final mouth = Paint()
      ..color = AppColors.ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    switch (mood) {
      case PipMood.cheer:
        canvas.drawPath(
          Path()
            ..moveTo(84, 146)
            ..quadraticBezierTo(100, 172, 116, 146)
            ..close(),
          Paint()..color = const Color(0xFFB4231A),
        );
      case PipMood.oops:
        canvas.drawPath(
          Path()
            ..moveTo(90, 153)
            ..quadraticBezierTo(95, 148, 100, 153)
            ..quadraticBezierTo(105, 158, 110, 153),
          mouth,
        );
      case PipMood.happy || PipMood.think:
        canvas.drawPath(
          Path()
            ..moveTo(88, 150)
            ..quadraticBezierTo(100, 160, 112, 150),
          mouth,
        );
    }

    // Cheeks
    final blush = Paint()..color = const Color(0x73FF6F86);
    canvas.drawOval(Rect.fromCenter(center: const Offset(60, 138), width: 18, height: 10), blush);
    canvas.drawOval(Rect.fromCenter(center: const Offset(140, 138), width: 18, height: 10), blush);

    // Explorer hat
    final brim = Path()
      ..moveTo(40, 70)
      ..quadraticBezierTo(100, 40, 160, 70)
      ..quadraticBezierTo(164, 79, 152, 81)
      ..quadraticBezierTo(100, 62, 48, 81)
      ..quadraticBezierTo(36, 79, 40, 70)
      ..close();
    canvas.drawPath(brim, Paint()..color = const Color(0xFF8A5E28));
    final crown = Path()
      ..moveTo(63, 68)
      ..cubicTo(64, 28, 136, 28, 137, 68)
      ..quadraticBezierTo(100, 56, 63, 68)
      ..close();
    canvas.drawPath(crown, Paint()..color = const Color(0xFFE2BE78));
    final band = Path()
      ..moveTo(64, 61)
      ..quadraticBezierTo(100, 49, 136, 61)
      ..lineTo(137, 68)
      ..quadraticBezierTo(100, 56, 63, 68)
      ..close();
    canvas.drawPath(band, Paint()..color = const Color(0xFF1F8A68));
  }

  void _eye(Canvas canvas, Paint ink, Offset center) {
    canvas.drawOval(Rect.fromCenter(center: center, width: 20, height: 24), ink);
    canvas.drawCircle(center + const Offset(3.5, -5), 3.6, Paint()..color = Colors.white);
  }

  Path _poly(List<Offset> points) => Path()..addPolygon(points, true);

  @override
  bool shouldRepaint(covariant _PipPainter oldDelegate) => oldDelegate.mood != mood;
}
