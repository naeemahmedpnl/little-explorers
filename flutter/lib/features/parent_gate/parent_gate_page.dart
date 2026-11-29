import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../app/router/routes.dart';
import '../../app/session/app_session_cubit.dart';
import '../../core/design_system/app_colors.dart';
import '../../core/design_system/app_metrics.dart';
import '../../core/design_system/app_theme.dart';
import '../../core/design_system/widgets/clay.dart';
import '../../core/design_system/widgets/pip_mascot.dart';
import '../../core/utils/digits.dart';
import '../../l10n/l10n.dart';
import 'parent_gate_cubit.dart';

/// Number-words used for the challenge, read by adults not pre-readers.
const _numberWords = {
  'en': ['', 'one', 'two', 'three', 'four', 'five', 'six', 'seven', 'eight', 'nine'],
  'de': ['', 'eins', 'zwei', 'drei', 'vier', 'fünf', 'sechs', 'sieben', 'acht', 'neun'],
  'ur': ['', 'ایک', 'دو', 'تین', 'چار', 'پانچ', 'چھ', 'سات', 'آٹھ', 'نو'],
};

class ParentGatePage extends StatelessWidget {
  const ParentGatePage({super.key, required this.next});

  final String next;

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => ParentGateCubit(),
      child: _GateView(next: next),
    );
  }
}

class _GateView extends StatelessWidget {
  const _GateView({required this.next});

  final String next;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final lang = Localizations.localeOf(context).languageCode;
    final words = _numberWords[lang] ?? _numberWords['en']!;

    return BlocConsumer<ParentGateCubit, ParentGateState>(
      listenWhen: (a, b) => b.status == GateStatus.unlocked && a.status != b.status,
      listener: (context, state) {
        context.read<AppSessionCubit>().unlockParent();
        context.go(next);
      },
      builder: (context, state) {
        final cubit = context.read<ParentGateCubit>();
        return Scaffold(
          body: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.s6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      ClayIconButton(
                        icon: Icons.arrow_back_rounded,
                        semanticLabel: l10n.close,
                        onPressed: () => context.canPop() ? context.pop() : context.go(Routes.map),
                      ),
                      Expanded(
                        child: Center(
                          child: Chip(
                            avatar: const Icon(Icons.lock_outline_rounded, size: 16),
                            label: Text(l10n.grownUpsOnly, overflow: TextOverflow.ellipsis),
                            side: BorderSide.none,
                            backgroundColor: const Color(0xFFE3EAF7),
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.minTouchTarget),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.s4),
                  if (state.status == GateStatus.lockedOut)
                    Expanded(child: _Locked(secondsLeft: state.secondsLeft))
                  else ...[
                    Row(
                      children: [
                        const PipMascot(size: 80, mood: PipMood.think),
                        const SizedBox(width: AppSpacing.s3),
                        Expanded(child: Text(l10n.gateAskGrownUp, style: context.text.bodyLarge)),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.s4),
                    _ChallengeCard(
                      prompt: state.challenge.map((d) => words[d]).join(' · '),
                      entered: state.entered,
                      error: state.status == GateStatus.wrong ? l10n.gateTriesLeft(state.triesLeft) : null,
                    ),
                    const Spacer(),
                    _Keypad(onDigit: cubit.press, onBackspace: cubit.backspace),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ChallengeCard extends StatelessWidget {
  const _ChallengeCard({required this.prompt, required this.entered, this.error});

  final String prompt;
  final List<int> entered;
  final String? error;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final locale = Localizations.localeOf(context);
    return Container(
      padding: const EdgeInsets.all(AppSpacing.s5),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        boxShadow: const [BoxShadow(color: AppColors.neutralShade, offset: Offset(0, 6))],
      ),
      child: Column(
        children: [
          Text(l10n.gateInstruction, style: context.text.bodySmall!.copyWith(color: AppColors.ink3)),
          const SizedBox(height: AppSpacing.s2),
          Text(prompt, style: context.text.headlineMedium, textAlign: TextAlign.center),
          const SizedBox(height: AppSpacing.s3),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 0; i < ParentGateCubit.codeLength; i++)
                Container(
                  margin: const EdgeInsets.symmetric(horizontal: 7),
                  width: 48,
                  height: 56,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: i < entered.length ? AppColors.primaryTint : const Color(0xFFF7F9FD),
                    borderRadius: BorderRadius.circular(AppRadius.md),
                    border: Border.all(color: i < entered.length ? AppColors.primary : AppColors.line, width: 3),
                  ),
                  child: Text(
                    i < entered.length ? localizeDigits(entered[i], locale) : '',
                    style: context.typo.tile(28),
                  ),
                ),
            ],
          ),
          if (error != null) ...[
            const SizedBox(height: AppSpacing.s3),
            Semantics(
              liveRegion: true,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.error_outline_rounded, color: AppColors.error, size: 18),
                  const SizedBox(width: AppSpacing.s1),
                  Text(
                    error!,
                    style: context.text.bodySmall!.copyWith(color: AppColors.error, fontWeight: FontWeight.w800),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Keypad extends StatelessWidget {
  const _Keypad({required this.onDigit, required this.onBackspace});

  final ValueChanged<int> onDigit;
  final VoidCallback onBackspace;

  @override
  Widget build(BuildContext context) {
    final locale = Localizations.localeOf(context);
    Widget key(int d) => ClayPressable(
      color: AppColors.surface,
      shade: AppColors.neutralShade,
      height: 60,
      radius: AppRadius.lg,
      depth: AppClay.md,
      onTap: () => onDigit(d),
      semanticLabel: '$d',
      child: Text(localizeDigits(d, locale), style: context.typo.tile(28)),
    );
    return Directionality(
      textDirection: TextDirection.ltr, // keypad layout is universal
      child: Column(
        children: [
          for (final row in const [
            [1, 2, 3],
            [4, 5, 6],
            [7, 8, 9],
          ])
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.s3),
              child: Row(
                children: [
                  for (final d in row) ...[
                    if (d != row.first) const SizedBox(width: AppSpacing.s3),
                    Expanded(child: key(d)),
                  ],
                ],
              ),
            ),
          Row(
            children: [
              const Spacer(),
              const SizedBox(width: AppSpacing.s3),
              const Spacer(),
              const SizedBox(width: AppSpacing.s3),
              Expanded(
                child: ClayPressable(
                  color: const Color(0xFFE3EAF7),
                  shade: AppColors.neutralShade,
                  height: 60,
                  depth: AppClay.md,
                  onTap: onBackspace,
                  semanticLabel: context.l10n.deleteKey,
                  child: const Icon(Icons.backspace_outlined, color: AppColors.ink),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Locked extends StatelessWidget {
  const _Locked({required this.secondsLeft});

  final int secondsLeft;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final progress = 1 - secondsLeft / ParentGateCubit.lockout.inSeconds;
    return Column(
      children: [
        const Spacer(),
        SizedBox(
          width: 160,
          height: 160,
          child: Stack(
            alignment: Alignment.center,
            children: [
              SizedBox.expand(
                child: CircularProgressIndicator(
                  value: progress,
                  strokeWidth: 12,
                  backgroundColor: const Color(0xFFE3EAF7),
                ),
              ),
              const Icon(Icons.lock_clock_rounded, size: 54, color: AppColors.ink),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.s5),
        Semantics(
          liveRegion: true,
          child: Text(l10n.gateTooManyTries, style: context.text.headlineMedium, textAlign: TextAlign.center),
        ),
        const SizedBox(height: AppSpacing.s2),
        Text(
          l10n.gateLockedBody,
          style: context.text.bodyMedium!.copyWith(color: AppColors.ink3),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: AppSpacing.s4),
        Text(l10n.gateTryAgainIn(secondsLeft), style: context.text.titleLarge),
        const Spacer(),
        ClayButton(
          label: l10n.backToPlaying,
          variant: ClayButtonVariant.secondary,
          icon: Icons.map_outlined,
          onPressed: () => context.go(Routes.map),
        ),
      ],
    );
  }
}
