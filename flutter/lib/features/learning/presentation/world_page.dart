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
                    overview: overview,
                    unlocked: overview.isModuleUnlocked(world, i),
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

/// A module and its steps. Finished steps show a tick, the next one is open,
/// and the ones after it stay locked until the step before them is done.
class _ModuleCard extends StatelessWidget {
  const _ModuleCard({required this.module, required this.style, required this.overview, required this.unlocked});

  final LearningModule module;
  final WorldStyle style;
  final OverviewState overview;
  final bool unlocked;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final locale = Localizations.localeOf(context);
    final ids = module.activityIds;
    final completed = ids.where(overview.isDone).length;
    final done = completed == ids.length;
    final next = overview.nextIn(module);
    // "2 / 5 done" once a module holds more than one activity. Kept in its own
    // Text: mixed with the subtitle, an Urdu ۰ (a dot) runs into the separator.
    final count = ids.length > 1
        ? l10n.doneCount(localizeDigits(completed, locale), localizeDigits(ids.length, locale))
        : null;

    final header = Row(
      children: [
        Container(
          width: 52,
          height: 52,
          decoration: BoxDecoration(
            color: !unlocked ? const Color(0xFFE2E8F3) : (done ? AppColors.success : style.color),
            borderRadius: BorderRadius.circular(AppRadius.md),
          ),
          child: Icon(
            unlocked ? (done ? Icons.emoji_events_rounded : Icons.play_arrow_rounded) : Icons.lock_rounded,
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
                    Text(
                      count,
                      style: context.text.bodySmall!.copyWith(
                        color: done ? AppColors.successText : AppColors.primaryText,
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
        if (unlocked && !done)
          ClayPressable(
            color: AppColors.primary,
            shade: const Color(0xFF1748B0),
            radius: 12,
            depth: AppClay.sm,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            onTap: () => context.push(Routes.activity(next)),
            semanticLabel: '${l10n.play}: ${module.title}${count == null ? '' : '. $count'}',
            child: Text(l10n.play, style: context.text.labelSmall!.copyWith(color: Colors.white)),
          )
        else if (done)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(color: AppColors.successTint, borderRadius: BorderRadius.circular(10)),
            child: Text('★', style: context.text.labelSmall!.copyWith(color: AppColors.successText)),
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
          child: header,
        ),
      );
    }
    return Container(
      padding: const EdgeInsets.fromLTRB(AppSpacing.s3, AppSpacing.s3, AppSpacing.s3, AppSpacing.s4),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        boxShadow: const [BoxShadow(color: Color(0xFFCFDCF7), offset: Offset(0, AppClay.md))],
      ),
      child: Column(
        children: [
          header,
          if (ids.length > 1) ...[
            const SizedBox(height: AppSpacing.s3),
            Row(
              children: [
                for (var i = 0; i < ids.length; i++)
                  Expanded(
                    child: Center(
                      child: _StepDot(
                        key: ValueKey('step-${ids[i]}'),
                        number: localizeDigits(i + 1, locale),
                        title: overview.content?.activities[ids[i]]?.title ?? '',
                        state: overview.isDone(ids[i])
                            ? _StepState.done
                            : overview.isStepUnlocked(module, i)
                            ? _StepState.open
                            : _StepState.locked,
                        style: style,
                        onTap: () => context.push(Routes.activity(ids[i])),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

enum _StepState { done, open, locked }

class _StepDot extends StatelessWidget {
  const _StepDot({
    super.key,
    required this.number,
    required this.title,
    required this.state,
    required this.style,
    required this.onTap,
  });

  final String number;
  final String title;
  final _StepState state;
  final WorldStyle style;
  final VoidCallback onTap;

  static const size = 46.0;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final label = l10n.worldStep(number, title);
    switch (state) {
      case _StepState.locked:
        return Semantics(
          container: true,
          label: '$label, ${l10n.locked}',
          excludeSemantics: true,
          child: Container(
            width: size,
            height: size,
            decoration: const BoxDecoration(color: Color(0xFFE9EEF6), shape: BoxShape.circle),
            child: const Icon(Icons.lock_rounded, size: 18, color: Color(0xFFA3B0C6)),
          ),
        );
      case _StepState.done:
        return ClayPressable(
          color: AppColors.success,
          shade: AppColors.successText,
          radius: size / 2,
          depth: AppClay.sm,
          width: size,
          height: size,
          onTap: onTap,
          semanticLabel: '$label, ${l10n.stepDone}',
          child: const Center(child: Icon(Icons.check_rounded, color: Colors.white, size: 26)),
        );
      case _StepState.open:
        return ClayPressable(
          color: style.color,
          shade: style.shade,
          radius: size / 2,
          depth: AppClay.sm,
          width: size,
          height: size,
          onTap: onTap,
          semanticLabel: '${l10n.play}: $label',
          child: Center(
            child: Text(number, style: context.typo.tile(20).copyWith(color: Colors.white)),
          ),
        );
    }
  }
}
