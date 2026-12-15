import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/routes.dart';
import '../../../app/session/app_session_cubit.dart';
import '../../../core/audio/audio_service.dart';
import '../../../core/design_system/app_colors.dart';
import '../../../core/design_system/app_metrics.dart';
import '../../../core/design_system/app_theme.dart';
import '../../../core/design_system/widgets/clay.dart';
import '../../../core/design_system/widgets/pip_mascot.dart';
import '../../../core/utils/digits.dart';
import '../../../l10n/l10n.dart';
import '../../learning/data/progress_repository.dart';
import '../../learning/domain/learning_rules.dart';
import '../../sync/cloud_backup.dart';

/// Pieces every mini-game shares: the top bar, sound, saving the result and
/// the "all finished" screen.
abstract final class GameKit {
  /// Says [text] aloud in the child's language, if voice is on.
  static void say(BuildContext context, String text) {
    final session = context.read<AppSessionCubit>().state;
    final profile = session.profile;
    if (!session.settings.voiceOn || profile == null) return;
    context.read<AudioService>().speak(text, localeTag: profile.language.tag);
  }

  /// Plays a short effect, if sound is on.
  static void effect(BuildContext context, SoundEffect effect) {
    if (!context.read<AppSessionCubit>().state.settings.soundOn) return;
    context.read<AudioService>().play(effect);
  }

  /// Saves the round, so its stars count on the map, then backs it up if the
  /// parent opted in. Never throws.
  static void save(BuildContext context, ActivityResult result) {
    final profile = context.read<AppSessionCubit>().state.profile;
    if (profile == null) return;
    final backup = context.read<CloudBackupService>();
    unawaited(
      context.read<ProgressRepository>().recordAttempt(profileId: profile.id, result: result).then((_) {
        backup.syncNow();
      }),
    );
  }

  /// Closes the game: back to where it was opened from, or to the map.
  static void leave(BuildContext context) => context.canPop() ? context.pop() : context.go(Routes.map);
}

/// Close button, progress bar and a star count.
class GameTopBar extends StatelessWidget {
  const GameTopBar({
    super.key,
    required this.done,
    required this.total,
    required this.progressLabel,
    required this.onClose,
  });

  final int done;
  final int total;

  /// Read out by screen readers in place of the bar.
  final String progressLabel;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final locale = Localizations.localeOf(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpacing.s4, AppSpacing.s3, AppSpacing.s4, 0),
      child: Row(
        children: [
          ClayIconButton(
            icon: Icons.close_rounded,
            semanticLabel: l10n.close,
            shade: const Color(0xFFA9C7E6),
            onPressed: onClose,
          ),
          const SizedBox(width: AppSpacing.s3),
          Expanded(
            child: Semantics(
              label: progressLabel,
              excludeSemantics: true,
              child: Container(
                height: 16,
                decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(99)),
                alignment: AlignmentDirectional.centerStart,
                child: TweenAnimationBuilder<double>(
                  tween: Tween(end: total == 0 ? 0 : done / total),
                  duration: const Duration(milliseconds: 300),
                  curve: Curves.easeOut,
                  builder: (context, v, _) => FractionallySizedBox(
                    widthFactor: v,
                    heightFactor: 1,
                    child: DecoratedBox(
                      decoration: BoxDecoration(color: AppColors.accent, borderRadius: BorderRadius.circular(99)),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.s3),
          ExcludeSemantics(
            child: Container(
              height: 44,
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s3),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(99),
                boxShadow: const [BoxShadow(color: Color(0xFFA9C7E6), offset: Offset(0, 4))],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.star_rounded, color: AppColors.accent, size: 24),
                  const SizedBox(width: AppSpacing.s1),
                  Text(localizeDigits(done, locale), style: context.typo.tile(18)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Soft clouds behind a game's play area.
class GameClouds extends StatelessWidget {
  const GameClouds({super.key, this.low = true});

  /// The cloud near the bottom; off where buttons sit there.
  final bool low;

  @override
  Widget build(BuildContext context) {
    Widget cloud(double w, double h) => Container(
      width: w,
      height: h,
      decoration: BoxDecoration(color: const Color(0xFFDDF1FF), borderRadius: BorderRadius.circular(h)),
    );
    return Positioned.fill(
      child: IgnorePointer(
        child: Stack(
          children: [
            Positioned(left: -40, top: 320, child: cloud(170, 60)),
            Positioned(right: -30, top: 520, child: cloud(200, 70)),
            if (low) Positioned(left: 60, bottom: 60, child: cloud(150, 52)),
          ],
        ),
      ),
    );
  }
}

/// "Well done, all finished!" with stars and a clear way out: no game runs on
/// by itself into another round.
class GameDoneView extends StatelessWidget {
  const GameDoneView({super.key, required this.result, required this.body, required this.onAgain});

  final ActivityResult result;

  /// One line under the title, such as "You popped 12 bubbles".
  final String body;
  final VoidCallback onAgain;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      backgroundColor: AppColors.cream,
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
                    for (var i = 0; i < 3; i++)
                      _DoneStar(earned: i < result.stars, big: i == 1, delayMs: 200 + i * 250),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.s4),
              const PipMascot(size: 150, mood: PipMood.cheer),
              const SizedBox(height: AppSpacing.s3),
              Text(
                l10n.gameDoneTitle,
                style: context.text.displayLarge!.copyWith(fontSize: 40),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.s2),
              Text(
                body,
                style: context.text.bodyLarge!.copyWith(color: AppColors.ink2),
                textAlign: TextAlign.center,
              ),
              const Spacer(),
              ClayButton(label: l10n.playAgain, icon: Icons.replay_rounded, onPressed: onAgain),
              const SizedBox(height: AppSpacing.s3),
              ClayButton(
                label: l10n.backToMap,
                variant: ClayButtonVariant.secondary,
                icon: Icons.map_outlined,
                onPressed: () => context.go(Routes.map),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DoneStar extends StatelessWidget {
  const _DoneStar({required this.earned, required this.big, required this.delayMs});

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
