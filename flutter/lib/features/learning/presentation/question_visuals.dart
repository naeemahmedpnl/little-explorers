import 'package:flutter/material.dart';

import '../../../core/design_system/app_colors.dart';
import '../../../core/design_system/app_metrics.dart';
import '../../../core/design_system/app_theme.dart';
import '../../../core/utils/digits.dart';
import '../../../l10n/l10n.dart';
import '../domain/learning_content.dart';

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
          CountVisual(:final object, :final count) => _Group(
            object: object,
            count: count,
            color: _tint(object),
            reveal: revealAnswer,
          ),
          // Stacked so "+" always sits between the groups, in LTR and RTL.
          AddVisual(:final object, :final a, :final b) => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _Group(object: object, count: a, color: AppColors.primary, reveal: revealAnswer),
              Text('+', style: context.typo.tile(40).copyWith(color: AppColors.ink2)),
              _Group(object: object, count: b, color: AppColors.mascot, reveal: revealAnswer, startAt: a + 1),
            ],
          ),
          SubtractVisual(:final object, :final total, :final takeAway) => _Group(
            object: object,
            count: total,
            color: _tint(object),
            reveal: revealAnswer,
            goneFrom: total - takeAway,
          ),
        },
      ),
    );
  }

  static Color _tint(CountableObject o) => switch (o) {
    CountableObject.apple => const Color(0xFFE5484D),
    CountableObject.car => AppColors.primary,
    CountableObject.bird => AppColors.story,
    CountableObject.star => AppColors.accent,
    CountableObject.ball => AppColors.success,
  };
}

class _Group extends StatelessWidget {
  const _Group({
    required this.object,
    required this.count,
    required this.color,
    required this.reveal,
    this.startAt = 1,
    this.goneFrom,
  });

  final CountableObject object;
  final int count;
  final Color color;
  final bool reveal;
  final int startAt;

  /// Index from which objects are shown as "taken away" (subtraction).
  final int? goneFrom;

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
              width: 54,
              height: 54,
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
                    Icon(_icon, size: 34, color: color.withValues(alpha: .25)),
                    const Icon(Icons.close_rounded, size: 22, color: AppColors.error),
                  ] else
                    Icon(_icon, size: 46, color: color),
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
