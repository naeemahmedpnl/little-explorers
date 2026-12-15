import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/routes.dart';
import '../../../core/design_system/app_colors.dart';
import '../../../core/design_system/app_metrics.dart';
import '../../../core/design_system/app_theme.dart';
import '../../../core/design_system/widgets/clay.dart';
import '../../../core/design_system/widgets/pip_mascot.dart';
import '../../../core/utils/digits.dart';
import '../../../l10n/l10n.dart';
import '../domain/learning_rules.dart';

/// Stars, encouragement and a natural stopping point (canvas 06).
class CompletionPage extends StatelessWidget {
  const CompletionPage({super.key, required this.result});

  final ActivityResult result;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final locale = Localizations.localeOf(context);
    final message = switch (result.recommendation) {
      Recommendation.repeatEasier => l10n.recommendRepeat,
      Recommendation.morePractice => l10n.recommendPractice,
      Recommendation.continueNormally => l10n.recommendContinue,
      Recommendation.offerHarder => l10n.recommendHarder,
    };
    return Scaffold(
      backgroundColor: const Color(0xFFFFF1D6),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.s6),
          child: Column(
            children: [
              const SizedBox(height: AppSpacing.s4),
              Semantics(
                label: l10n.starsEarned(result.stars),
                excludeSemantics: true,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    for (var i = 0; i < 3; i++) _Star(earned: i < result.stars, big: i == 1, delayMs: 200 + i * 250),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.s4),
              const PipMascot(size: 150, mood: PipMood.cheer),
              const SizedBox(height: AppSpacing.s3),
              Text(
                l10n.youDidIt,
                style: context.text.displayLarge!.copyWith(fontSize: 40),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.s2),
              Text(
                l10n.scoreLine(localizeDigits(result.correctFirstTry, locale), localizeDigits(result.total, locale)),
                style: context.text.bodyLarge!.copyWith(color: AppColors.ink2),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.s1),
              Text(
                message,
                style: context.text.bodyMedium!.copyWith(color: AppColors.ink3),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.s4),
              Chip(
                avatar: const Icon(Icons.bedtime_outlined, size: 18, color: AppColors.hintText),
                label: Text(l10n.breakSuggestion),
                backgroundColor: const Color(0xFFFFE7B0),
                side: BorderSide.none,
              ),
              const Spacer(),
              // Back to the world's steps, where this one now shows as done and
              // the next one has opened.
              ClayButton(
                label: l10n.continueLabel,
                icon: Icons.arrow_forward_rounded,
                onPressed: () => context.go(Routes.world(result.worldId)),
              ),
              const SizedBox(height: AppSpacing.s3),
              ClayButton(
                label: l10n.playAgain,
                variant: ClayButtonVariant.secondary,
                icon: Icons.replay_rounded,
                onPressed: () => context.pushReplacement(Routes.activity(result.activityId)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Star extends StatelessWidget {
  const _Star({required this.earned, required this.big, required this.delayMs});

  final bool earned;
  final bool big;
  final int delayMs;

  @override
  Widget build(BuildContext context) {
    final icon = Icon(
      earned ? Icons.star_rounded : Icons.star_outline_rounded,
      size: big ? 96 : 72,
      color: earned ? AppColors.accent : AppColors.accentShade.withValues(alpha: .4),
    );
    if (context.reduceMotion) return icon;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 500 + delayMs),
      curve: Interval(delayMs / (500 + delayMs), 1, curve: Curves.elasticOut),
      builder: (context, t, child) => Transform.scale(scale: t, child: child),
      child: icon,
    );
  }
}
