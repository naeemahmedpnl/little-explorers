import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../../core/design_system/app_colors.dart';
import '../../../core/design_system/app_metrics.dart';
import '../../../core/design_system/app_theme.dart';
import '../../../core/design_system/widgets/clay.dart';
import '../../../core/utils/digits.dart';
import '../../../l10n/l10n.dart';
import '../domain/learning_content.dart';

/// Finger-tracing area for one letter (canvas screen 19).
///
/// Guide strokes are sampled into checkpoints; a stroke counts as traced
/// when [requiredCoverage] of its checkpoints have ink within [tolerance]
/// grid units. When every stroke is traced, [onTraced] fires once.
class TraceBoard extends StatefulWidget {
  const TraceBoard({super.key, required this.visual, required this.onTraced, this.enabled = true});

  static const gridSize = 300.0;
  static const tolerance = 26.0;
  static const requiredCoverage = .8;

  final TraceVisual visual;
  final VoidCallback onTraced;
  final bool enabled;

  /// Coverage (0–1) of each stroke by [ink]. Pure, so it is unit-testable.
  static List<double> coverage(List<TraceStroke> strokes, List<List<Offset>> ink) {
    final points = ink.expand((s) => s).toList();
    return [
      for (final stroke in strokes)
        () {
          final checks = _sample(stroke);
          final hit = checks.where((c) => points.any((p) => (p - c).distance <= tolerance)).length;
          return hit / checks.length;
        }(),
    ];
  }

  /// Checkpoints every ~12 grid units along a polyline, ends included.
  static List<Offset> _sample(TraceStroke stroke) {
    final out = <Offset>[];
    for (var i = 1; i < stroke.length; i++) {
      final a = Offset(stroke[i - 1].x, stroke[i - 1].y);
      final b = Offset(stroke[i].x, stroke[i].y);
      final steps = math.max(1, ((b - a).distance / 12).ceil());
      for (var s = (i == 1 ? 0 : 1); s <= steps; s++) {
        out.add(Offset.lerp(a, b, s / steps)!);
      }
    }
    return out;
  }

  @override
  State<TraceBoard> createState() => _TraceBoardState();
}

class _TraceBoardState extends State<TraceBoard> with SingleTickerProviderStateMixin {
  final List<List<Offset>> _ink = [];
  late final AnimationController _demo = AnimationController(vsync: this, duration: const Duration(milliseconds: 2400));
  bool _reported = false;

  List<double> get _coverage => TraceBoard.coverage(widget.visual.strokes, _ink);

  @override
  void dispose() {
    _demo.dispose();
    super.dispose();
  }

  Offset _toGrid(Offset local, double size) => local * (TraceBoard.gridSize / size);

  void _start(Offset local, double size) {
    if (!widget.enabled || _reported) return;
    setState(() => _ink.add([_toGrid(local, size)]));
  }

  void _extend(Offset local, double size) {
    if (!widget.enabled || _reported || _ink.isEmpty) return;
    setState(() => _ink.last.add(_toGrid(local, size)));
  }

  void _end() {
    if (_reported) return;
    if (_coverage.every((c) => c >= TraceBoard.requiredCoverage)) {
      _reported = true;
      widget.onTraced();
    }
  }

  void _clear() => setState(() {
    _ink.clear();
    _reported = false;
  });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final coverage = _coverage;
    final percent = (coverage.reduce((a, b) => a + b) / coverage.length * 100).round();
    final done = coverage.map((c) => c >= TraceBoard.requiredCoverage).toList();

    return Column(
      children: [
        Expanded(
          child: LayoutBuilder(
            builder: (context, box) {
              final size = math.min(box.maxWidth, box.maxHeight);
              return Center(
                child: Semantics(
                  label: l10n.traceAreaLabel(widget.visual.letter),
                  child: Container(
                    width: size,
                    height: size,
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(AppRadius.xxl),
                      boxShadow: const [BoxShadow(color: Color(0xFFEED9B8), offset: Offset(0, 8))],
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onPanStart: (d) => _start(d.localPosition, size),
                      onPanUpdate: (d) => _extend(d.localPosition, size),
                      onPanEnd: (_) => _end(),
                      child: AnimatedBuilder(
                        animation: _demo,
                        builder: (context, _) => CustomPaint(
                          size: Size.square(size),
                          painter: _TracePainter(
                            strokes: widget.visual.strokes,
                            ink: _ink,
                            done: done,
                            demo: _demo.isAnimating ? _demo.value : null,
                            scale: size / TraceBoard.gridSize,
                            labels: [
                              for (var i = 0; i < widget.visual.strokes.length; i++)
                                localizeDigits(i + 1, Localizations.localeOf(context)),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: AppSpacing.s3),
        Semantics(
          label: l10n.tracedPercent(percent),
          excludeSemantics: true,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(
              value: percent / 100,
              minHeight: 12,
              color: AppColors.success,
              backgroundColor: const Color(0xFFF3E6D2),
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.s3),
        Row(
          children: [
            Expanded(
              child: ClayButton(
                label: l10n.watchMe,
                icon: Icons.play_arrow_rounded,
                height: 56,
                variant: ClayButtonVariant.secondary,
                onPressed: context.reduceMotion ? null : () => _demo.forward(from: 0),
              ),
            ),
            const SizedBox(width: AppSpacing.s3),
            Expanded(
              child: ClayButton(
                label: l10n.startOver,
                icon: Icons.refresh_rounded,
                height: 56,
                variant: ClayButtonVariant.secondary,
                onPressed: _ink.isEmpty || _reported ? null : _clear,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _TracePainter extends CustomPainter {
  _TracePainter({
    required this.strokes,
    required this.ink,
    required this.done,
    required this.demo,
    required this.scale,
    required this.labels,
  });

  final List<TraceStroke> strokes;
  final List<List<Offset>> ink;
  final List<bool> done;
  final double? demo;
  final double scale;
  final List<String> labels;

  Path _path(TraceStroke s) {
    final p = Path()..moveTo(s.first.x * scale, s.first.y * scale);
    for (final pt in s.skip(1)) {
      p.lineTo(pt.x * scale, pt.y * scale);
    }
    return p;
  }

  @override
  void paint(Canvas canvas, Size size) {
    // Writing lines
    final line = Paint()
      ..color = const Color(0xFFF3E6D2)
      ..strokeWidth = 2;
    for (final y in [30.0, 150.0, 270.0]) {
      canvas.drawLine(Offset(0, y * scale), Offset(size.width, y * scale), line);
    }

    // Guide strokes: wide soft track + dotted centre line
    for (var i = 0; i < strokes.length; i++) {
      canvas.drawPath(
        _path(strokes[i]),
        Paint()
          ..color = done[i] ? const Color(0xFFCDEFD8) : const Color(0xFFF1E9FF)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 40 * scale
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
      for (final metric in _path(strokes[i]).computeMetrics()) {
        for (var d = 0.0; d < metric.length; d += 12 * scale) {
          final t = metric.getTangentForOffset(d);
          if (t != null) canvas.drawCircle(t.position, 1.6 * scale, Paint()..color = Colors.white);
        }
      }
    }

    // "Watch me" demo draws strokes one after another
    if (demo case final progress?) {
      final per = 1 / strokes.length;
      for (var i = 0; i < strokes.length; i++) {
        final local = ((progress - i * per) / per).clamp(0.0, 1.0);
        if (local <= 0) continue;
        for (final metric in _path(strokes[i]).computeMetrics()) {
          canvas.drawPath(
            metric.extractPath(0, metric.length * local),
            Paint()
              ..color = AppColors.accent
              ..style = PaintingStyle.stroke
              ..strokeWidth = 12 * scale
              ..strokeCap = StrokeCap.round,
          );
        }
      }
    }

    // Child's ink
    final inkPaint = Paint()
      ..color = AppColors.success
      ..style = PaintingStyle.stroke
      ..strokeWidth = 18 * scale
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    for (final s in ink) {
      if (s.length == 1) {
        canvas.drawCircle(s.first * scale, 9 * scale, Paint()..color = AppColors.success);
        continue;
      }
      canvas.drawPoints(ui.PointMode.polygon, [for (final p in s) p * scale], inkPaint);
    }

    // Numbered start dots, nudged apart when two strokes start together
    const dotColors = [AppColors.primary, AppColors.story, Color(0xFFB45309), AppColors.successShade];
    final used = <Offset>[];
    for (var i = 0; i < strokes.length; i++) {
      var c = Offset(strokes[i].first.x, strokes[i].first.y) * scale;
      while (used.any((u) => (u - c).distance < 24 * scale)) {
        c += Offset(26 * scale, 0);
      }
      used.add(c);
      canvas.drawCircle(c, 14 * scale, Paint()..color = done[i] ? AppColors.success : dotColors[i % dotColors.length]);
      final tp = TextPainter(
        text: TextSpan(
          text: labels[i],
          style: TextStyle(color: Colors.white, fontSize: 15 * scale, fontWeight: FontWeight.w800),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, c - Offset(tp.width / 2, tp.height / 2));
    }
  }

  @override
  bool shouldRepaint(covariant _TracePainter old) => true;
}
