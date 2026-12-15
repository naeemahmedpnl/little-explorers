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
import '../domain/learning_content.dart';
import 'world_style.dart';

/// World intro + module list (canvas 08 / 17).
class WorldPage extends StatelessWidget {
  const WorldPage({super.key, required this.worldId});

  final String worldId;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final style = WorldStyle.of(worldId);
    return Scaffold(
      body: BlocBuilder<OverviewCubit, OverviewState>(
        builder: (context, overview) {
          final world = overview.content?.world(worldId);
          if (world == null) return const Center(child: CircularProgressIndicator());
          return CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: Container(
                  padding: EdgeInsets.fromLTRB(
                    AppSpacing.s4,
                    MediaQuery.paddingOf(context).top + AppSpacing.s4,
                    AppSpacing.s4,
                    AppSpacing.s6,
                  ),
                  decoration: BoxDecoration(
                    color: style.color.withValues(alpha: .55),
                    borderRadius: const BorderRadius.vertical(bottom: Radius.circular(40)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ClayIconButton(
                        icon: Icons.arrow_back_rounded,
                        semanticLabel: l10n.backToMap,
                        shade: style.shade,
                        onPressed: () => context.canPop() ? context.pop() : context.go(Routes.map),
                      ),
                      const SizedBox(height: AppSpacing.s4),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Expanded(
                            child: Text(
                              WorldStyle.name(l10n, worldId),
                              style: context.text.displayLarge!.copyWith(fontSize: 40),
                            ),
                          ),
                          const PipMascot(size: 96),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.all(AppSpacing.s4),
                sliver: SliverList.separated(
                  itemCount: world.modules.length,
                  separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.s3),
                  itemBuilder: (context, i) => _ModuleCard(
                    module: world.modules[i],
                    style: style,
                    unlocked: overview.isModuleUnlocked(world, i),
                    completed: world.modules[i].activityIds
                        .where(overview.progress.completedActivityIds.contains)
                        .length,
                    next: overview.nextIn(world.modules[i]),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _ModuleCard extends StatelessWidget {
  const _ModuleCard({
    required this.module,
    required this.style,
    required this.unlocked,
    required this.completed,
    required this.next,
  });

  final LearningModule module;
  final WorldStyle style;
  final bool unlocked;

  /// Activities finished in this module.
  final int completed;

  /// Activity the card opens: the first one not finished yet.
  final String next;

  bool get done => completed == module.activityIds.length;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final total = module.activityIds.length;
    final locale = Localizations.localeOf(context);
    // "2 / 5 done" once a module holds more than one activity. Kept in its own
    // Text: mixed with the subtitle, an Urdu ۰ (a dot) runs into the separator.
    final count = total > 1 ? l10n.doneCount(localizeDigits(completed, locale), localizeDigits(total, locale)) : null;
    final content = Row(
      children: [
        Container(
          width: 52,
          height: 52,
          decoration: BoxDecoration(
            color: unlocked ? style.color : const Color(0xFFE2E8F3),
            borderRadius: BorderRadius.circular(AppRadius.md),
          ),
          child: Icon(
            unlocked ? (done ? Icons.check_rounded : Icons.play_arrow_rounded) : Icons.lock_rounded,
            color: unlocked ? Colors.white : AppColors.ink3,
          ),
        ),
        const SizedBox(width: AppSpacing.s3),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(module.title, style: context.text.titleLarge),
              Row(
                children: [
                  Flexible(
                    child: Text(
                      module.subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.bodySmall!.copyWith(color: AppColors.ink3),
                    ),
                  ),
                  if (count != null) ...[
                    const SizedBox(width: AppSpacing.s2),
                    Text(count, style: context.text.bodySmall!.copyWith(color: AppColors.primaryText)),
                  ],
                ],
              ),
            ],
          ),
        ),
        if (unlocked)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: done ? AppColors.successTint : AppColors.primary,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              done ? '★' : l10n.play,
              style: context.text.labelSmall!.copyWith(color: done ? AppColors.successText : Colors.white),
            ),
          ),
      ],
    );

    if (!unlocked) {
      return Semantics(
        label: '${module.title}, ${l10n.locked}',
        excludeSemantics: true,
        child: Container(
          height: 80,
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s3),
          decoration: BoxDecoration(
            color: const Color(0xFFF1F4FA),
            borderRadius: BorderRadius.circular(AppRadius.lg),
            border: Border.all(color: const Color(0xFFC3CDE0), width: 2),
          ),
          child: content,
        ),
      );
    }
    return ClayPressable(
      color: AppColors.surface,
      shade: const Color(0xFFCFDCF7),
      radius: AppRadius.lg,
      depth: AppClay.md,
      height: 80,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s3),
      onTap: () => context.push(Routes.activity(next)),
      semanticLabel: '${module.title}. ${module.subtitle}${count == null ? '' : '. $count'}',
      child: content,
    );
  }
}
