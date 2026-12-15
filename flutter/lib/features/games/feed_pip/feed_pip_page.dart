import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/audio/audio_service.dart';
import '../../../core/design_system/app_colors.dart';
import '../../../core/design_system/app_metrics.dart';
import '../../../core/design_system/app_theme.dart';
import '../../../core/design_system/widgets/clay.dart';
import '../../../core/design_system/widgets/pip_mascot.dart';
import '../../../core/utils/digits.dart';
import '../../../l10n/l10n.dart';
import '../../learning/domain/learning_rules.dart';
import '../common/game_shell.dart';
import 'feed_pip_round.dart';

/// Feed Pip: Pip asks for a number of one food ("Give Pip 3 apples!") and
/// the child drags that many from the tray to Pip, or taps them. Pip counts
/// each bite out loud.
///
/// A round is four asks (2, 3, 4 and 5 things) and ends on a clear "all
/// finished" screen. The tray always holds one more of the asked food than
/// needed, so the child has to stop at the right number.
class FeedPipPage extends StatefulWidget {
  const FeedPipPage({super.key, this.random});

  /// Pass a seeded one in tests so a round repeats.
  final math.Random? random;

  /// Every line the game can say, for recorded audio (see `tool/voice`).
  static List<String> spokenLines(AppLocalizations l10n, Locale locale) => [
    for (final food in Food.values)
      for (var count = 2; count <= 5; count++) _FeedPipPageState._promptFor(l10n, locale, food, count),
    for (var fed = 1; fed <= 4; fed++) _FeedPipPageState._countLine(l10n, fed, last: false),
    for (var fed = 2; fed <= 5; fed++) _FeedPipPageState._countLine(l10n, fed, last: true),
    l10n.feedPipWrong,
  ];

  static const activityId = 'game.feed_pip';
  static const worldId = 'games';
  static const skill = 'counting';

  @override
  State<FeedPipPage> createState() => _FeedPipPageState();
}

class _FeedPipPageState extends State<FeedPipPage> with SingleTickerProviderStateMixin {
  late final math.Random _random = widget.random ?? math.Random();
  late FeedPipRound _round = FeedPipRound(random: _random);

  /// The ask on screen. It stays the finished one for a moment after the
  /// last bite, while the round has already moved on.
  late FeedTask _task = _round.task;

  late final AnimationController _chomp = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 450),
  );

  PipMood _mood = PipMood.happy;

  /// Pip's speech bubble; null shows "I'm hungry!".
  String? _say;
  bool _sayWrong = false;

  /// The tray place that was just refused, shaken for a moment.
  int? _wrongSlot;
  int _wrongCount = 0;
  bool _busy = false;
  ActivityResult? _result;
  final _timers = <Timer>[];
  int _events = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _askAloud();
    });
  }

  @override
  void dispose() {
    for (final t in _timers) {
      t.cancel();
    }
    _chomp.dispose();
    super.dispose();
  }

  void _later(Duration d, VoidCallback f) => _timers.add(
    Timer(d, () {
      if (mounted) f();
    }),
  );

  // ── Words ─────────────────────────────────────────────────────────────

  static String _noun(AppLocalizations l10n, Food food, int count) => switch (food) {
    Food.apple => l10n.feedApple(count),
    Food.banana => l10n.feedBanana(count),
    Food.strawberry => l10n.feedStrawberry(count),
    Food.carrot => l10n.feedCarrot(count),
    Food.cookie => l10n.feedCookie(count),
  };

  String _prompt(FeedTask task) => _promptFor(context.l10n, Localizations.localeOf(context), task.food, task.count);

  static String _promptFor(AppLocalizations l10n, Locale locale, Food food, int count) =>
      l10n.feedPipPrompt(localizeDigits(count, locale), _noun(l10n, food, count));

  /// Pip counting a bite: "2!", and "3! Yum!" on the last one.
  static String _countLine(AppLocalizations l10n, int fed, {required bool last}) =>
      last ? '$fed! ${l10n.feedPipYum}' : '$fed';

  void _askAloud() {
    if (_round.finished) return;
    GameKit.say(context, _prompt(_round.task));
  }

  // ── Feeding ───────────────────────────────────────────────────────────

  void _give(int slot) {
    if (_busy) return;
    final outcome = _round.give(slot);
    if (outcome == FeedOutcome.ignored) return;
    final l10n = context.l10n;
    final locale = Localizations.localeOf(context);
    final event = ++_events;

    if (outcome == FeedOutcome.wrong) {
      HapticFeedback.lightImpact();
      GameKit.effect(context, SoundEffect.wrong);
      GameKit.say(context, l10n.feedPipWrong);
      setState(() {
        _mood = PipMood.oops;
        _say = l10n.feedPipWrong;
        _sayWrong = true;
        _wrongSlot = slot;
        _wrongCount++;
      });
      _later(const Duration(milliseconds: 800), () {
        if (_events == event) setState(() => _wrongSlot = null);
      });
      _later(const Duration(milliseconds: 1400), () {
        if (_events == event) setState(() => _mood = PipMood.happy);
      });
      return;
    }

    // Pip counts the bite: "1!", "2!", ... and "3! Yum!" on the last one.
    final fed = _task.fed;
    final count = localizeDigits(fed, locale);
    final last = outcome != FeedOutcome.ate;
    final say = last ? '$count! ${l10n.feedPipYum}' : '$count!';
    HapticFeedback.selectionClick();
    GameKit.effect(context, SoundEffect.correct);
    GameKit.say(context, _countLine(l10n, fed, last: last));
    if (!context.reduceMotion) _chomp.forward(from: 0);
    setState(() {
      _mood = PipMood.cheer;
      _say = say;
      _sayWrong = false;
      _wrongSlot = null;
      _busy = last;
    });

    if (!last) {
      _later(const Duration(milliseconds: 700), () {
        if (_events == event) setState(() => _mood = PipMood.happy);
      });
      return;
    }
    _later(const Duration(milliseconds: 1400), () {
      if (_round.finished) {
        _complete();
        return;
      }
      setState(() {
        _task = _round.task;
        _say = null;
        _mood = PipMood.happy;
        _busy = false;
      });
      _askAloud();
    });
  }

  void _complete() {
    final result = ActivityResult(
      activityId: FeedPipPage.activityId,
      worldId: FeedPipPage.worldId,
      skill: FeedPipPage.skill,
      correctFirstTry: _round.correctFirstTry,
      total: _round.total,
      hintsUsed: 0,
    );
    GameKit.effect(context, SoundEffect.complete);
    GameKit.save(context, result);
    setState(() => _result = result);
  }

  void _restart() {
    for (final t in _timers) {
      t.cancel();
    }
    _timers.clear();
    setState(() {
      _round = FeedPipRound(random: _random);
      _task = _round.task;
      _mood = PipMood.happy;
      _say = null;
      _sayWrong = false;
      _wrongSlot = null;
      _busy = false;
      _result = null;
    });
    _askAloud();
  }

  // ── Build ─────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final locale = Localizations.localeOf(context);
    final result = _result;
    if (result != null) {
      return GameDoneView(
        result: result,
        body: l10n.feedPipDoneBody(localizeDigits(result.total, locale)),
        onAgain: _restart,
      );
    }

    final task = _task;
    final prompt = _prompt(task);
    return Scaffold(
      backgroundColor: AppColors.bgSky,
      body: Stack(
        children: [
          const GameClouds(low: false),
          SafeArea(
            child: Column(
              children: [
                GameTopBar(
                  done: _round.fed,
                  total: _round.total,
                  progressLabel: l10n.feedPipProgress(
                    localizeDigits(_round.fed, locale),
                    localizeDigits(_round.total, locale),
                  ),
                  onClose: () => GameKit.leave(context),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(AppSpacing.s4, AppSpacing.s3, AppSpacing.s4, 0),
                  child: _AskCard(prompt: prompt, food: task.food, onListen: _askAloud),
                ),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, box) {
                      final pip = math.min(230.0, box.maxHeight - 150).clamp(110.0, 230.0);
                      return Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          _Bubble(text: _say ?? l10n.feedPipHungry, wrong: _sayWrong),
                          const SizedBox(height: AppSpacing.s2),
                          _PipTarget(
                            size: pip,
                            mood: _mood,
                            chomp: _chomp,
                            enabled: !_busy,
                            onFood: _give,
                          ),
                          const SizedBox(height: AppSpacing.s2),
                          _Plate(task: task),
                        ],
                      );
                    },
                  ),
                ),
                _Tray(
                  task: task,
                  wrongSlot: _wrongSlot,
                  wrongCount: _wrongCount,
                  enabled: !_busy,
                  nameOf: (food) => _noun(l10n, food, 1),
                  onGive: _give,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The ask, with a picture of the food; tap to hear it again.
class _AskCard extends StatelessWidget {
  const _AskCard({required this.prompt, required this.food, required this.onListen});

  final String prompt;
  final Food food;
  final VoidCallback onListen;

  @override
  Widget build(BuildContext context) {
    return ClayPressable(
      color: AppColors.surface,
      shade: const Color(0xFFCFE0F3),
      radius: AppRadius.xl,
      depth: AppClay.md,
      padding: const EdgeInsetsDirectional.fromSTEB(AppSpacing.s2, AppSpacing.s2, AppSpacing.s3, AppSpacing.s2),
      onTap: onListen,
      semanticLabel: '${context.l10n.listenAgain}. $prompt',
      child: Row(
        children: [
          Container(
            width: 60,
            height: 60,
            decoration: BoxDecoration(color: const Color(0xFFFFF1E6), borderRadius: BorderRadius.circular(18)),
            alignment: Alignment.center,
            child: _Emoji(food.emoji, size: 40),
          ),
          const SizedBox(width: AppSpacing.s3),
          Expanded(
            child: Text(prompt, style: context.text.titleLarge, maxLines: 2, overflow: TextOverflow.ellipsis),
          ),
          const SizedBox(width: AppSpacing.s1),
          const Icon(Icons.volume_up_rounded, color: AppColors.primaryText, size: 28),
        ],
      ),
    );
  }
}

class _Emoji extends StatelessWidget {
  const _Emoji(this.emoji, {required this.size});

  final String emoji;
  final double size;

  @override
  Widget build(BuildContext context) => Text(
    emoji,
    textScaler: TextScaler.noScaling,
    style: TextStyle(fontSize: size, height: 1),
  );
}

/// Pip's speech bubble.
class _Bubble extends StatelessWidget {
  const _Bubble({required this.text, required this.wrong});

  final String text;
  final bool wrong;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 300),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(20),
          boxShadow: const [BoxShadow(color: Color(0xFFCFE0F3), offset: Offset(0, 4))],
        ),
        child: Text(
          text,
          style: context.typo.tile(22).copyWith(color: wrong ? const Color(0xFF9A3412) : AppColors.ink),
          textAlign: TextAlign.center,
        ),
      ),
    );
  }
}

/// Pip, who takes food dropped anywhere on him. He leans in while food is
/// held over him, and chomps on each bite.
class _PipTarget extends StatelessWidget {
  const _PipTarget({
    required this.size,
    required this.mood,
    required this.chomp,
    required this.enabled,
    required this.onFood,
  });

  final double size;
  final PipMood mood;
  final Animation<double> chomp;
  final bool enabled;
  final ValueChanged<int> onFood;

  static final _squash = TweenSequence<Offset>([
    TweenSequenceItem(
      tween: Tween(begin: const Offset(1, 1), end: const Offset(1.08, .92)),
      weight: 30,
    ),
    TweenSequenceItem(
      tween: Tween(begin: const Offset(1.08, .92), end: const Offset(.96, 1.05)),
      weight: 30,
    ),
    TweenSequenceItem(
      tween: Tween(begin: const Offset(.96, 1.05), end: const Offset(1, 1)),
      weight: 40,
    ),
  ]);

  @override
  Widget build(BuildContext context) {
    return DragTarget<int>(
      onWillAcceptWithDetails: (_) => enabled,
      onAcceptWithDetails: (d) => onFood(d.data),
      builder: (context, candidates, _) {
        final hovering = candidates.isNotEmpty;
        return Semantics(
          key: const ValueKey('pip-mouth'),
          container: true,
          child: AnimatedScale(
            scale: hovering ? 1.06 : 1,
            duration: context.reduceMotion ? Duration.zero : const Duration(milliseconds: 150),
            child: SizedBox.square(
              dimension: size,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  // A soft shadow, and a glow while food is held over Pip.
                  Positioned(
                    bottom: size * .02,
                    child: Container(
                      width: size * .7,
                      height: size * .14,
                      decoration: BoxDecoration(
                        color: (hovering ? AppColors.success : const Color(0xFFA9C7E6)).withValues(alpha: .5),
                        borderRadius: BorderRadius.circular(size),
                      ),
                    ),
                  ),
                  AnimatedBuilder(
                    animation: chomp,
                    builder: (context, child) {
                      final s = _squash.transform(chomp.value);
                      return Transform(
                        alignment: Alignment.bottomCenter,
                        transform: Matrix4.diagonal3Values(s.dx, s.dy, 1),
                        child: child,
                      );
                    },
                    child: PipMascot(size: size * .92, mood: mood),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// One place per bite asked for; each fills with the food as Pip eats it.
class _Plate extends StatelessWidget {
  const _Plate({required this.task});

  final FeedTask task;

  @override
  Widget build(BuildContext context) {
    final locale = Localizations.localeOf(context);
    return Semantics(
      label: context.l10n.feedPipPlate(localizeDigits(task.fed, locale), localizeDigits(task.count, locale)),
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < task.count; i++)
            Container(
              width: 48,
              height: 48,
              margin: const EdgeInsets.symmetric(horizontal: 4),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: i < task.fed ? AppColors.success : const Color(0xFFA9C7E6),
                  width: 3,
                ),
              ),
              alignment: Alignment.center,
              child: i < task.fed ? _PopIn(child: _Emoji(task.food.emoji, size: 28)) : null,
            ),
        ],
      ),
    );
  }
}

class _PopIn extends StatelessWidget {
  const _PopIn({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (context.reduceMotion) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 350),
      curve: Curves.elasticOut,
      builder: (context, t, child) => Transform.scale(scale: t, child: child),
      child: child,
    );
  }
}

/// Six things to choose from. Each can be dragged to Pip or tapped.
class _Tray extends StatelessWidget {
  const _Tray({
    required this.task,
    required this.wrongSlot,
    required this.wrongCount,
    required this.enabled,
    required this.nameOf,
    required this.onGive,
  });

  final FeedTask task;
  final int? wrongSlot;
  final int wrongCount;
  final bool enabled;
  final String Function(Food) nameOf;
  final ValueChanged<int> onGive;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(AppSpacing.s4, 0, AppSpacing.s4, AppSpacing.s4),
      padding: const EdgeInsets.fromLTRB(14, 16, 14, 12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(30),
        boxShadow: const [BoxShadow(color: Color(0xFFA9C7E6), offset: Offset(0, 6))],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var row = 0; row < (task.tray.length / 3).ceil(); row++) ...[
            if (row > 0) const SizedBox(height: 10),
            Row(
              children: [
                for (var col = 0; col < 3; col++) ...[
                  if (col > 0) const SizedBox(width: 10),
                  Expanded(
                    child: row * 3 + col < task.tray.length
                        ? _FoodTile(
                            key: ValueKey('food-${row * 3 + col}'),
                            slot: row * 3 + col,
                            food: task.tray[row * 3 + col],
                            name: nameOf(task.tray[row * 3 + col]),
                            eaten: task.eaten.contains(row * 3 + col),
                            wrong: wrongSlot == row * 3 + col,
                            shakeKey: wrongCount,
                            enabled: enabled,
                            onGive: onGive,
                          )
                        : const SizedBox.shrink(),
                  ),
                ],
              ],
            ),
          ],
          const SizedBox(height: 10),
          Text(
            context.l10n.feedPipHint,
            style: context.text.bodySmall!.copyWith(color: AppColors.ink2, fontWeight: FontWeight.w700),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

class _FoodTile extends StatelessWidget {
  const _FoodTile({
    super.key,
    required this.slot,
    required this.food,
    required this.name,
    required this.eaten,
    required this.wrong,
    required this.shakeKey,
    required this.enabled,
    required this.onGive,
  });

  final int slot;
  final Food food;
  final String name;
  final bool eaten;
  final bool wrong;
  final int shakeKey;
  final bool enabled;
  final ValueChanged<int> onGive;

  @override
  Widget build(BuildContext context) {
    Widget tile({bool lifted = false}) => Container(
      height: 76,
      decoration: BoxDecoration(
        color: wrong ? const Color(0xFFFFEDD5) : AppColors.bgChild,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: wrong ? AppColors.mascot : Colors.transparent, width: 3),
      ),
      alignment: Alignment.center,
      child: Opacity(opacity: lifted ? .25 : 1, child: _Emoji(food.emoji, size: 44)),
    );

    if (eaten) {
      return Container(
        height: 76,
        decoration: BoxDecoration(color: AppColors.bgChild, borderRadius: BorderRadius.circular(22)),
      );
    }

    Widget child = Semantics(
      button: true,
      label: name,
      onTap: enabled ? () => onGive(slot) : null,
      excludeSemantics: true,
      child: GestureDetector(
        onTap: enabled ? () => onGive(slot) : null,
        child: Draggable<int>(
          data: slot,
          maxSimultaneousDrags: enabled ? 1 : 0,
          feedback: Material(type: MaterialType.transparency, child: _Emoji(food.emoji, size: 64)),
          feedbackOffset: const Offset(0, -20),
          childWhenDragging: tile(lifted: true),
          child: tile(),
        ),
      ),
    );

    if (wrong && !context.reduceMotion) {
      child = TweenAnimationBuilder<double>(
        key: ValueKey(shakeKey),
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 500),
        builder: (context, t, child) =>
            Transform.translate(offset: Offset(math.sin(t * math.pi * 4) * 7 * (1 - t), 0), child: child),
        child: child,
      );
    }
    return child;
  }
}
