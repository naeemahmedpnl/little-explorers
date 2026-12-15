import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../domain/learning_content.dart';

/// Draws a picture-choice [Picture]: an emoji, a paint blob or a shape.
class PictureView extends StatelessWidget {
  const PictureView(this.picture, {super.key, required this.size, this.dimmed = false});

  final Picture picture;
  final double size;

  /// Wrong answers fade, so the child sees which ones are already ruled out.
  final bool dimmed;

  @override
  Widget build(BuildContext context) {
    final art = switch (picture) {
      // height 1 keeps the emoji inside its box on every platform font.
      EmojiPicture(:final emoji) => Text(
        emoji,
        textAlign: TextAlign.center,
        textScaler: TextScaler.noScaling,
        style: TextStyle(fontSize: size * .8, height: 1),
      ),
      ColorPicture(:final color) => CustomPaint(size: Size.square(size), painter: _PaintBlob(color)),
      ShapePicture(:final shape, :final color) => CustomPaint(
        size: Size.square(size),
        painter: _ShapePainter(shape, color),
      ),
    };
    return ExcludeSemantics(
      child: Opacity(
        opacity: dimmed ? .45 : 1,
        child: SizedBox.square(
          dimension: size,
          child: Center(child: art),
        ),
      ),
    );
  }
}

/// Darker edge so light colours (white, yellow) still stand out on a white tile.
Color _edge(Color color) {
  final hsl = HSLColor.fromColor(color);
  return hsl.withLightness((hsl.lightness - .25).clamp(0, 1)).toColor();
}

class _PaintBlob extends CustomPainter {
  const _PaintBlob(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.shortestSide / 2;
    final c = size.center(Offset.zero);
    // A soft, wobbly splash rather than a perfect circle.
    final path = Path();
    const bumps = 9;
    for (var i = 0; i <= 72; i++) {
      final a = i / 72 * 2 * math.pi;
      final rr = r * (.86 + .07 * math.sin(a * bumps));
      final p = c + Offset(math.cos(a), math.sin(a)) * rr;
      i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
    }
    path.close();
    canvas
      ..drawPath(path, Paint()..color = color)
      ..drawPath(
        path,
        Paint()
          ..color = _edge(color)
          ..style = PaintingStyle.stroke
          ..strokeWidth = r * .07,
      )
      ..drawCircle(c + Offset(-r * .32, -r * .32), r * .16, Paint()..color = Colors.white.withValues(alpha: .55));
  }

  @override
  bool shouldRepaint(_PaintBlob old) => old.color != color;
}

class _ShapePainter extends CustomPainter {
  const _ShapePainter(this.shape, this.color);

  final ShapeKind shape;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    final box = Rect.fromCenter(center: size.center(Offset.zero), width: s * .86, height: s * .86);
    final path = switch (shape) {
      ShapeKind.circle => Path()..addOval(box),
      ShapeKind.square => Path()..addRect(Rect.fromCenter(center: box.center, width: s * .76, height: s * .76)),
      ShapeKind.rectangle => Path()..addRect(Rect.fromCenter(center: box.center, width: s * .9, height: s * .52)),
      ShapeKind.oval => Path()..addOval(Rect.fromCenter(center: box.center, width: s * .6, height: s * .88)),
      ShapeKind.triangle =>
        Path()
          ..moveTo(box.center.dx, box.top)
          ..lineTo(box.right, box.bottom - s * .06)
          ..lineTo(box.left, box.bottom - s * .06)
          ..close(),
      ShapeKind.diamond =>
        Path()
          ..moveTo(box.center.dx, box.top)
          ..lineTo(box.right - s * .1, box.center.dy)
          ..lineTo(box.center.dx, box.bottom)
          ..lineTo(box.left + s * .1, box.center.dy)
          ..close(),
      ShapeKind.star => _star(box),
      ShapeKind.heart => _heart(box),
    };
    canvas
      ..drawPath(path, Paint()..color = color)
      ..drawPath(
        path,
        Paint()
          ..color = _edge(color)
          ..style = PaintingStyle.stroke
          ..strokeJoin = StrokeJoin.round
          ..strokeWidth = s * .045,
      );
  }

  static Path _star(Rect box) {
    final path = Path();
    final c = box.center + Offset(0, box.height * .04);
    for (var i = 0; i < 10; i++) {
      final r = i.isEven ? box.width / 2 : box.width / 4.6;
      final a = -math.pi / 2 + i * math.pi / 5;
      final p = c + Offset(math.cos(a), math.sin(a)) * r;
      i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
    }
    return path..close();
  }

  static Path _heart(Rect box) {
    final w = box.width;
    final h = box.height;
    final l = box.left;
    final t = box.top + h * .06;
    return Path()
      ..moveTo(l + w / 2, t + h * .9)
      ..cubicTo(l - w * .05, t + h * .55, l + w * .05, t + h * .02, l + w / 2, t + h * .22)
      ..cubicTo(l + w * .95, t + h * .02, l + w * 1.05, t + h * .55, l + w / 2, t + h * .9)
      ..close();
  }

  @override
  bool shouldRepaint(_ShapePainter old) => old.shape != shape || old.color != color;
}
