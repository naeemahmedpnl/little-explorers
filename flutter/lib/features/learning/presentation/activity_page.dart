import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/routes.dart';
import '../../../app/session/app_session_cubit.dart';
import '../../../core/audio/audio_service.dart';
import '../../../core/design_system/app_colors.dart';
import '../../../core/design_system/app_metrics.dart';
import '../../../core/design_system/app_theme.dart';
import '../../../core/design_system/widgets/answer_tile.dart';
import '../../../core/design_system/widgets/clay.dart';
import '../../../core/design_system/widgets/error_view.dart';
import '../../../core/design_system/widgets/feedback_sheet.dart';
import '../../../core/design_system/widgets/pip_mascot.dart';
import '../../../core/design_system/widgets/step_progress.dart';
import '../../../core/utils/digits.dart';
import '../../../l10n/l10n.dart';
import '../../sync/cloud_backup.dart';
import '../bloc/activity_bloc.dart';
import '../data/content_repository.dart';
import '../data/progress_repository.dart';
import '../domain/learning_content.dart';
import 'picture_view.dart';
import 'picture_words.dart';
import 'question_visuals.dart';
import 'trace_board.dart';
import 'world_style.dart';

/// Plays one activity of any type (canvas 05, 09–12, 14–15).
class ActivityPage extends StatelessWidget {
  const ActivityPage({super.key, required this.activityId});

  final String activityId;

  @override
  Widget build(BuildContext context) {
    final profile = context.read<AppSessionCubit>().state.profile!;
    return BlocProvider(
      create: (context) => ActivityBloc(
        content: context.read<ContentRepository>(),
        progress: context.read<ProgressRepository>(),
        localeTag: profile.language.tag,
        profileId: profile.id,
      )..add(ActivityStarted(activityId)),
      child: _ActivityView(activityId: activityId),
    );
  }
}

class _ActivityView extends StatelessWidget {
  const _ActivityView({required this.activityId});

  final String activityId;

  void _speak(BuildContext context, String text) {
    final session = context.read<AppSessionCubit>().state;
    if (!session.settings.voiceOn) return;
    context.read<AudioService>().speak(text, localeTag: session.profile!.language.tag);
  }

  void _effect(BuildContext context, SoundEffect effect) {
    if (!context.read<AppSessionCubit>().state.settings.soundOn) return;
    context.read<AudioService>().play(effect);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return MultiBlocListener(
      listeners: [
        BlocListener<ActivityBloc, ActivityState>(
          listenWhen: (a, b) => a.index == b.index && !a.solved && b.solved,
          listener: (context, _) => _effect(context, SoundEffect.correct),
        ),
        BlocListener<ActivityBloc, ActivityState>(
          listenWhen: (a, b) => a.index == b.index && b.wrong.length > a.wrong.length,
          listener: (context, _) => _effect(context, SoundEffect.wrong),
        ),
      ],
      child: _buildActivity(context, l10n),
    );
  }

  Widget _buildActivity(BuildContext context, AppLocalizations l10n) {
    return BlocConsumer<ActivityBloc, ActivityState>(
      listenWhen: (a, b) => a.index != b.index || a.status != b.status,
      listener: (context, state) {
        if (state.status == ActivityStatus.finished && state.result != null) {
          _effect(context, SoundEffect.complete);
          // The attempt is saved before this state; back it up if the parent opted in.
          context.read<CloudBackupService>().syncNow();
          context.pushReplacement(Routes.complete, extra: state.result);
        } else if (state.status == ActivityStatus.playing && state.question != null) {
          _speak(context, state.question!.prompt);
        }
      },
      builder: (context, state) {
        final activity = state.activity;
        final question = state.question;
        if (state.status == ActivityStatus.failure) {
          return Scaffold(
            body: ErrorView(
              icon: Icons.extension_off_rounded,
              title: l10n.activityErrorTitle,
              message: l10n.activityErrorBody,
              retryLabel: l10n.tryAgain,
              onRetry: () => context.read<ActivityBloc>().add(ActivityStarted(activityId)),
              backLabel: l10n.backToMap,
              onBack: () => context.go(Routes.map),
            ),
          );
        }
        if (activity == null || question == null) {
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
        }
        final style = WorldStyle.of(activity.worldId);
        final bloc = context.read<ActivityBloc>();

        return Scaffold(
          // Blend onto white: a translucent scaffold shows the black window behind it.
          backgroundColor: Color.alphaBlend(style.color.withValues(alpha: .18), Colors.white),
          body: Stack(
            children: [
              SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(AppSpacing.s5, AppSpacing.s4, AppSpacing.s5, AppSpacing.s5),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          ClayIconButton(
                            icon: Icons.close_rounded,
                            semanticLabel: l10n.close,
                            shade: style.shade.withValues(alpha: .5),
                            onPressed: () => context.canPop() ? context.pop() : context.go(Routes.map),
                          ),
                          const SizedBox(width: AppSpacing.s3),
                          Expanded(
                            child: StepProgress(current: state.index, total: activity.questions.length),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.s4),
                      _PromptRow(
                        title: activity.title,
                        prompt: question.prompt,
                        mood: state.solved ? PipMood.cheer : (state.showHint ? PipMood.oops : PipMood.think),
                        onListen: () => _speak(context, question.prompt),
                      ),
                      const SizedBox(height: AppSpacing.s4),
                      if (question.visual case final TraceVisual trace)
                        Expanded(
                          child: TraceBoard(
                            key: ValueKey('trace-${state.index}'),
                            visual: trace,
                            enabled: !state.solved,
                            onTraced: () => bloc.add(const AnswerTapped(TraceVisual.traceAnswer)),
                          ),
                        )
                      else ...[
                        // The picture may use all the free space (20 objects need it);
                        // answers stay at the bottom.
                        if (question.visual is! NoVisual)
                          Expanded(
                            // On a small phone with the feedback sheet open there may be
                            // no room left; skip the card rather than draw an empty strip.
                            child: LayoutBuilder(
                              builder: (context, box) => box.maxHeight < 56
                                  ? const SizedBox.shrink()
                                  : Align(
                                      alignment: Alignment.topCenter,
                                      child: QuestionVisualView(
                                        visual: question.visual,
                                        revealAnswer: state.solved,
                                        onPlaySound: () => _speak(context, question.prompt),
                                      ),
                                    ),
                            ),
                          )
                        else
                          const Spacer(),
                        const SizedBox(height: AppSpacing.s4),
                        _Options(
                          question: question,
                          wrong: state.wrong,
                          solved: state.solved,
                          onTap: (o) => bloc.add(AnswerTapped(o)),
                        ),
                      ],
                      // Leave room for the feedback sheet; Nastaliq text makes it taller.
                      SizedBox(height: state.solved || state.showHint ? (context.typo.isUrdu ? 250 : 170) : 0),
                    ],
                  ),
                ),
              ),
              if (state.showHint)
                Align(
                  alignment: Alignment.bottomCenter,
                  child: _SlideUp(
                    key: ValueKey('hint-${state.index}-${state.wrong.length}'),
                    child: FeedbackSheet(kind: FeedbackKind.hint, title: l10n.almostTryAgain, message: question.hint),
                  ),
                ),
              if (state.solved)
                Align(
                  alignment: Alignment.bottomCenter,
                  child: _SlideUp(
                    key: ValueKey('ok-${state.index}'),
                    child: FeedbackSheet(
                      kind: FeedbackKind.success,
                      title: l10n.greatJob,
                      message: question.praise,
                      actionLabel: l10n.next,
                      onAction: () => bloc.add(const NextQuestionRequested()),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _PromptRow extends StatelessWidget {
  const _PromptRow({required this.title, required this.prompt, required this.mood, required this.onListen});

  final String title;
  final String prompt;
  final PipMood mood;
  final VoidCallback onListen;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        PipMascot(size: 76, mood: mood),
        const SizedBox(width: AppSpacing.s2),
        Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s4, vertical: AppSpacing.s3),
            decoration: const BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadiusDirectional.only(
                topStart: Radius.circular(6),
                topEnd: Radius.circular(22),
                bottomStart: Radius.circular(22),
                bottomEnd: Radius.circular(22),
              ),
              boxShadow: [BoxShadow(color: Color(0xFFCFDCF7), offset: Offset(0, 5))],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title.toUpperCase(), style: context.text.labelSmall!.copyWith(color: AppColors.ink3)),
                Semantics(
                  header: true,
                  child: Text(prompt, style: context.text.headlineMedium!.copyWith(fontSize: 23)),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: AppSpacing.s2),
        ClayPressable(
          color: AppColors.accent,
          shade: AppColors.accentShade,
          width: 52,
          height: 52,
          radius: 26,
          depth: AppClay.md,
          onTap: onListen,
          semanticLabel: context.l10n.listenAgain,
          child: const Icon(Icons.volume_up_rounded, color: AppColors.ink, size: 26),
        ),
      ],
    );
  }
}

class _Options extends StatelessWidget {
  const _Options({required this.question, required this.wrong, required this.solved, required this.onTap});

  final Question question;
  final Set<String> wrong;
  final bool solved;
  final ValueChanged<String> onTap;

  @override
  Widget build(BuildContext context) {
    final locale = Localizations.localeOf(context);
    final columns = question.options.length == 4 ? 2 : question.options.length;
    final pictures = question.optionLabels.isNotEmpty;
    // Picture choice draws its own art; phonics uses the icon set.
    final art = question.pictures.isNotEmpty;
    // With a picture or pattern above, slightly smaller tiles leave it room.
    final withVisual = art && question.visual is! NoVisual;
    final tileHeight = withVisual ? 116.0 : (pictures ? 140.0 : (columns == 2 ? 130.0 : 100.0));
    final fontSize = pictures ? 56.0 : (columns == 2 ? 78.0 : 54.0);
    String label(String raw) => question.numeric ? localizeDigits(int.parse(raw), locale) : question.labelFor(raw);

    return LayoutBuilder(
      builder: (context, box) {
        final width = (box.maxWidth - AppSpacing.s4 * (columns - 1)) / columns;
        return Wrap(
          spacing: AppSpacing.s4,
          runSpacing: AppSpacing.s4,
          children: [
            for (final option in question.options)
              SizedBox(
                width: width,
                child: AnswerTile(
                  label: label(option),
                  icon: pictures && !art ? PictureArt.of(option).$1 : null,
                  iconColor: pictures && !art ? PictureArt.of(option).$2 : null,
                  picture: art
                      ? PictureView(
                          question.pictures[option]!,
                          size: withVisual ? (question.captions ? 60 : 80) : (question.captions ? 76 : 96),
                          dimmed: wrong.contains(option),
                        )
                      : null,
                  showCaption: question.captions,
                  height: tileHeight,
                  fontSize: fontSize,
                  state: solved && question.isCorrect(option)
                      ? AnswerState.correct
                      : wrong.contains(option)
                      ? AnswerState.wrong
                      : AnswerState.idle,
                  onTap: solved ? null : () => onTap(option),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _SlideUp extends StatelessWidget {
  const _SlideUp({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (context.reduceMotion) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 1, end: 0),
      duration: AppMotion.sheet,
      curve: Curves.easeOutCubic,
      builder: (context, t, child) => FractionalTranslation(translation: Offset(0, t), child: child),
      child: child,
    );
  }
}
