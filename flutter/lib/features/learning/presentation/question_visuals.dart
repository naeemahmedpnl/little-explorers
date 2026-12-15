import 'package:flutter/material.dart';

import '../../../core/design_system/app_colors.dart';
import '../../../core/design_system/app_metrics.dart';
import '../../../core/design_system/app_theme.dart';
import '../../../core/utils/digits.dart';
import '../../../l10n/l10n.dart';
import '../domain/learning_content.dart';
import 'picture_view.dart';

/// Picture area for maths questions: objects to count, join or take away.
class QuestionVisualView extends StatelessWidget {
  const QuestionVisualView({super.key, required this.visual, required this.revealAnswer, this.onPlaySound});

  final QuestionVisual visual;

  /// Phonics: plays the target sound when the big letter is tapped.
  final VoidCallback? onPlaySound;

  /// After a correct answer, numbers appear on the objects to model counting.
  final bool revealAnswer;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.s4),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        boxShadow: const [BoxShadow(color: Color(0xFFE3CDA4), offset: Offset(0, 7))],
      ),
      // heightFactor 1 sizes the card to the picture instead of filling the screen.
      child: Center(
        heightFactor: 1,
        child: switch (visual) {
          // scaleDown keeps the button whole when the feedback sheet takes space.
          PhonicsVisual(:final sound) => FittedBox(
            fit: BoxFit.scaleDown,
            child: _SoundButton(sound: sound, onTap: onPlaySound),
          ),
          // Tracing has its own full-size board in the activity page.
          TraceVisual() => const SizedBox.shrink(),
          NoVisual() => const SizedBox.shrink(),
          CountVisual(:final object, :final count) => _FitHeight(
            child: _Group(
              object: object,
              count: count,
              color: _tint(object),
              reveal: revealAnswer,
              cell: _cellFor(count),
            ),
          ),
          // Stacked so "+" always sits between the groups, in LTR and RTL.
          AddVisual(:final object, :final a, :final b) => _FitHeight(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _Group(
                  object: object,
                  count: a,
                  color: AppColors.primary,
                  reveal: revealAnswer,
                  cell: _cellFor(a + b),
                ),
                Text('+', style: context.typo.tile(40).copyWith(color: AppColors.ink2)),
                _Group(
                  object: object,
                  count: b,
                  color: AppColors.mascot,
                  reveal: revealAnswer,
                  startAt: a + 1,
                  cell: _cellFor(a + b),
                ),
              ],
            ),
          ),
          // Shrinks a long pattern to the card width instead of overflowing.
          final PicturesVisual pictures => FittedBox(
            fit: BoxFit.scaleDown,
            child: _PictureRow(pictures, reveal: revealAnswer),
          ),
          SubtractVisual(:final object, :final total, :final takeAway) => _FitHeight(
            child: _Group(
              object: object,
              count: total,
              color: _tint(object),
              reveal: revealAnswer,
              goneFrom: total - takeAway,
              cell: _cellFor(total),
            ),
          ),
        },
      ),
    );
  }

  /// Smaller pictures for bigger numbers, so up to 20 still fit above the answers.
  static double _cellFor(int objects) => objects > 15 ? 38 : (objects > 10 ? 44 : 54);

  static Color _tint(CountableObject o) => switch (o) {
    CountableObject.apple => const Color(0xFFE5484D),
    CountableObject.car => AppColors.primary,
    CountableObject.bird => AppColors.story,
    CountableObject.star => AppColors.accent,
    CountableObject.ball => AppColors.success,
  };
}

/// Lays [child] out at the card's full width, then shrinks it to the height
/// that is left (the feedback sheet takes space on small phones). A plain
/// [Wrap] would silently clip the last row instead.
class _FitHeight extends StatelessWidget {
  const _FitHeight({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => FittedBox(
      fit: BoxFit.scaleDown,
      child: SizedBox(width: box.maxWidth, child: child),
    ),
  );
}

/// One big picture, a colour sum ("red + yellow = ?") or a pattern with a "?"
/// slot that fills in once the child answers. Runs right to left in Urdu.
class _PictureRow extends StatelessWidget {
  const _PictureRow(this.visual, {required this.reveal});

  final PicturesVisual visual;
  final bool reveal;

  @override
  Widget build(BuildContext context) {
    final count = visual.items.length + (visual.answer == null ? 0 : 1);
    final size = count == 1 ? 120.0 : (count <= 4 ? 76.0 : 58.0);
    final join = visual.join;
    Widget sign(String text) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s1),
      child: Text(text, style: context.typo.tile(size * .55).copyWith(color: AppColors.ink2)),
    );
    final answer = visual.answer;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < visual.items.length; i++) ...[
          if (i > 0 && join != null) sign(join),
          PictureView(visual.items[i], size: size),
        ],
        if (answer != null) ...[
          if (join != null) sign('='),
          Container(
            width: size,
            height: size,
            margin: const EdgeInsetsDirectional.only(start: AppSpacing.s1),
            decoration: BoxDecoration(
              color: reveal ? AppColors.successTint : const Color(0xFFF4F6FB),
              borderRadius: BorderRadius.circular(AppRadius.md),
              border: Border.all(color: reveal ? AppColors.success : AppColors.ink3, width: 3),
            ),
            child: reveal
                ? PictureView(answer, size: size - 10)
                : Center(
                    child: Text('?', style: context.typo.tile(size * .6).copyWith(color: AppColors.ink3)),
                  ),
          ),
        ],
      ],
    );
  }
}

class _Group extends StatelessWidget {
  const _Group({
    required this.object,
    required this.count,
    required this.color,
    required this.reveal,
    this.startAt = 1,
    this.goneFrom,
    this.cell = 54,
  });

  final CountableObject object;
  final int count;
  final Color color;
  final bool reveal;
  final int startAt;

  /// Index from which objects are shown as "taken away" (subtraction).
  final int? goneFrom;

  /// Width and height of one picture.
  final double cell;

  IconData get _icon => switch (object) {
    CountableObject.apple => Icons.apple,
    CountableObject.car => Icons.directions_car_rounded,
    CountableObject.bird => Icons.flutter_dash,
    CountableObject.star => Icons.star_rounded,
    CountableObject.ball => Icons.sports_soccer_rounded,
  };

  @override
  Widget build(BuildContext context) {
    final locale = Localizations.localeOf(context);
    return ExcludeSemantics(
      child: Wrap(
        alignment: WrapAlignment.center,
        spacing: AppSpacing.s2,
        runSpacing: AppSpacing.s2,
        children: [
          for (var i = 0; i < count; i++)
            SizedBox(
              width: cell,
              height: cell,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  if (goneFrom != null && i >= goneFrom!) ...[
                    Container(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: AppColors.wrongBorder, width: 2.5),
                      ),
                    ),
                    Icon(_icon, size: cell * .63, color: color.withValues(alpha: .25)),
                    Icon(Icons.close_rounded, size: cell * .41, color: AppColors.error),
                  ] else
                    Icon(_icon, size: cell * .85, color: color),
                  if (reveal && (goneFrom == null || i < goneFrom!))
                    PositionedDirectional(
                      top: 0,
                      end: 0,
                      child: CircleAvatar(
                        radius: 11,
                        backgroundColor: Colors.white,
                        child: Text(
                          localizeDigits(startAt + i, locale),
                          style: context.typo.tile(13).copyWith(color: AppColors.primaryText),
                        ),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// The big letter a child taps to hear the sound (Phonics Garden).
class _SoundButton extends StatelessWidget {
  const _SoundButton({required this.sound, required this.onTap});

  final String sound;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: context.l10n.playSound(sound),
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 150,
          height: 150,
          decoration: const BoxDecoration(
            color: AppColors.success,
            shape: BoxShape.circle,
            boxShadow: [BoxShadow(color: AppColors.successShade, offset: Offset(0, 9))],
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(sound, style: context.typo.tile(64).copyWith(color: Colors.white)),
              const Icon(Icons.graphic_eq_rounded, color: Colors.white, size: 30),
            ],
          ),
        ),
      ),
    );
  }
}
