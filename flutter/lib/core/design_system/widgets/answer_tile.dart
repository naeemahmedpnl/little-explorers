import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../l10n/generated/app_localizations.dart';
import '../app_colors.dart';
import '../app_metrics.dart';
import '../app_theme.dart';
import 'clay.dart';

enum AnswerState { idle, correct, wrong }

/// A big tappable answer (design spec: `AnswerTile`).
///
/// Correct and wrong are never shown by colour alone: a check or cross badge,
/// a dashed-style muted look and the semantics label carry the meaning too.
class AnswerTile extends StatefulWidget {
  const AnswerTile({
    super.key,
    required this.label,
    required this.state,
    required this.onTap,
    this.height = 140,
    this.fontSize = 80,
    this.ink = AppColors.primaryText,
    this.fill = AppColors.surface,
    this.shade = const Color(0xFFB5C9F5),
    this.icon,
    this.iconColor,
    this.picture,
    this.showCaption = true,
  });

  final String label;
  final AnswerState state;
  final VoidCallback? onTap;
  final double height;
  final double fontSize;
  final Color ink;
  final Color fill;
  final Color shade;

  /// Picture answers (phonics): a large icon with [label] as its caption.
  final IconData? icon;
  final Color? iconColor;

  /// Picture-choice answers: drawn artwork instead of [icon].
  final Widget? picture;

  /// Hidden when the word would give the answer away; [label] is still the
  /// screen-reader text.
  final bool showCaption;

  @override
  State<AnswerTile> createState() => _AnswerTileState();
}

class _AnswerTileState extends State<AnswerTile> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(vsync: this, duration: AppMotion.shake);

  @override
  void didUpdateWidget(covariant AnswerTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.state != widget.state && widget.state != AnswerState.idle && !context.reduceMotion) {
      _controller
        ..duration = widget.state == AnswerState.correct ? AppMotion.celebrate : AppMotion.shake
        ..forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final (Color fill, Color shade, Color ink) = switch (widget.state) {
      AnswerState.idle => (widget.fill, widget.shade, widget.ink),
      AnswerState.correct => (AppColors.success, AppColors.successShade, Colors.white),
      AnswerState.wrong => (AppColors.wrongFill, const Color(0xFFD5D9E0), AppColors.wrongText),
    };
    final semantic = switch (widget.state) {
      AnswerState.idle => widget.label,
      AnswerState.correct => l10n.answerCorrect(widget.label),
      AnswerState.wrong => l10n.answerWrong(widget.label),
    };

    final tile = ClayPressable(
      color: fill,
      shade: shade,
      height: widget.height,
      radius: AppRadius.xxl,
      onTap: widget.state == AnswerState.idle ? widget.onTap : null,
      semanticLabel: semantic,
      border: Border.all(
        color: switch (widget.state) {
          AnswerState.idle => Colors.white,
          AnswerState.correct => AppColors.successShade,
          AnswerState.wrong => AppColors.wrongBorder,
        },
        width: 4,
      ),
      child: Stack(
        // Fill the tile so the badge sits in its corner, not on the letter.
        fit: StackFit.expand,
        alignment: Alignment.center,
        children: [
          Center(
            child: widget.icon == null && widget.picture == null
                ? Text(widget.label, style: context.typo.tile(widget.fontSize).copyWith(color: ink))
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      widget.picture ??
                          Icon(
                            widget.icon,
                            size: widget.fontSize,
                            color: widget.state == AnswerState.idle ? widget.iconColor : ink,
                          ),
                      if (widget.showCaption)
                        Text(
                          widget.label,
                          style: context.text.titleLarge!.copyWith(color: ink, height: 1.2),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                    ],
                  ),
          ),
          if (widget.state != AnswerState.idle)
            PositionedDirectional(
              top: 10,
              end: 10,
              child: _Badge(correct: widget.state == AnswerState.correct),
            ),
        ],
      ),
    );

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final t = _controller.value;
        if (widget.state == AnswerState.wrong) {
          return Transform.translate(offset: Offset(math.sin(t * math.pi * 4) * 8 * (1 - t), 0), child: child);
        }
        if (widget.state == AnswerState.correct) {
          return Transform.scale(scale: 1 + math.sin(t * math.pi) * .12, child: child);
        }
        return child!;
      },
      child: tile,
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.correct});

  final bool correct;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 32,
      height: 32,
      decoration: BoxDecoration(color: correct ? Colors.white : AppColors.errorTint, shape: BoxShape.circle),
      child: Icon(
        correct ? Icons.check_rounded : Icons.close_rounded,
        size: 20,
        color: correct ? AppColors.success : AppColors.error,
      ),
    );
  }
}
