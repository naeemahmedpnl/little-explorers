import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/routes.dart';
import '../../../core/design_system/app_colors.dart';
import '../../../core/design_system/app_metrics.dart';
import '../../../core/design_system/app_theme.dart';
import '../../../core/design_system/widgets/clay.dart';
import '../../../core/design_system/widgets/pip_mascot.dart';
import '../../../core/utils/digits.dart';
import '../../../l10n/l10n.dart';
import '../bloc/overview_cubit.dart';
import 'world_style.dart';

/// Treasure chest: one badge per finished activity (canvas 21, empty 31).
class RewardsPage extends StatelessWidget {
  const RewardsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final locale = Localizations.localeOf(context);
    return Scaffold(
      backgroundColor: const Color(0xFFFFF1D6),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: Text(l10n.rewardsTitle, style: context.text.headlineMedium),
        leading: Padding(
          padding: const EdgeInsets.all(4),
          child: ClayIconButton(
            icon: Icons.arrow_back_rounded,
            semanticLabel: l10n.backToMap,
            shade: const Color(0xFFF2D49A),
            onPressed: () => context.canPop() ? context.pop() : context.go(Routes.map),
          ),
        ),
        leadingWidth: 64,
      ),
      body: BlocBuilder<OverviewCubit, OverviewState>(
        builder: (context, overview) {
          final content = overview.content;
          if (content == null) return const Center(child: CircularProgressIndicator());
          final activities = [
            for (final w in content.worlds.where((w) => w.published))
              for (final id in w.activityIds) content.activities[id]!,
          ];
          final stars = overview.progress.totalStars;
          return ListView(
            padding: const EdgeInsets.all(AppSpacing.s5),
            children: [
              Container(
                padding: const EdgeInsets.all(AppSpacing.s5),
                decoration: BoxDecoration(
                  color: const Color(0xFF7A4A00),
                  borderRadius: BorderRadius.circular(AppRadius.xl),
                  boxShadow: const [BoxShadow(color: Color(0xFF5A3600), offset: Offset(0, 8))],
                ),
                child: Row(
                  children: [
                    const Icon(Icons.inventory_2_rounded, size: 72, color: Color(0xFFE0A060)),
                    const SizedBox(width: AppSpacing.s4),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.star_rounded, color: AppColors.accent, size: 36),
                              const SizedBox(width: AppSpacing.s1),
                              Text(
                                localizeDigits(stars, locale),
                                style: context.typo.tile(44).copyWith(color: Colors.white),
                              ),
                            ],
                          ),
                          Text(
                            overview.progress.isEmpty ? l10n.noStarsYet : l10n.starsCollected,
                            style: context.text.bodyMedium!.copyWith(color: const Color(0xFFFFE7B0)),
                          ),
                          Text(
                            l10n.collectAtOwnPace,
                            style: context.text.bodySmall!.copyWith(color: const Color(0xFFFFE7B0)),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.s5),
              GridView.count(
                crossAxisCount: 3,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: AppSpacing.s3,
                crossAxisSpacing: AppSpacing.s3,
                // Nastaliq lines are about twice as tall, so Urdu badges need more room.
                childAspectRatio: Directionality.of(context) == TextDirection.rtl ? .68 : .85,
                children: [
                  for (final a in activities)
                    _Badge(
                      title: a.title,
                      earned: overview.progress.completedActivityIds.contains(a.id),
                      style: WorldStyle.of(a.worldId),
                    ),
                ],
              ),
              if (overview.progress.isEmpty) ...[
                const SizedBox(height: AppSpacing.s6),
                Row(
                  children: [
                    const PipMascot(size: 84),
                    const SizedBox(width: AppSpacing.s2),
                    Expanded(
                      child: ClayButton(
                        label: l10n.findFirstStar,
                        trailingIcon: Icons.arrow_forward_rounded,
                        onPressed: () => context.go(Routes.map),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.title, required this.earned, required this.style});

  final String title;
  final bool earned;
  final WorldStyle style;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '$title, ${earned ? '★' : context.l10n.locked}',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.s2),
        decoration: BoxDecoration(
          color: earned ? AppColors.surface : const Color(0xFFFBF3E2),
          borderRadius: BorderRadius.circular(AppRadius.lg),
          border: earned ? null : Border.all(color: const Color(0xFFE3CDA4), width: 2),
          boxShadow: earned ? const [BoxShadow(color: Color(0xFFF2D49A), offset: Offset(0, 5))] : null,
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircleAvatar(
              radius: 28,
              backgroundColor: earned ? style.color : const Color(0xFFEDE3CF),
              child: Icon(
                earned ? style.icon : Icons.question_mark_rounded,
                color: earned ? Colors.white : const Color(0xFF9C7A45),
              ),
            ),
            const SizedBox(height: AppSpacing.s2),
            // Flexible: with large system text the title shrinks to fit instead of overflowing.
            Flexible(
              child: Text(
                title,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: context.text.bodySmall!.copyWith(
                  fontWeight: FontWeight.w800,
                  color: earned ? AppColors.ink : AppColors.ink3,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
