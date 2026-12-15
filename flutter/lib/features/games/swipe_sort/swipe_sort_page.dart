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
import '../../learning/domain/learning_content.dart';
import '../../learning/domain/learning_rules.dart';
import '../../learning/presentation/picture_view.dart';
import '../common/game_shell.dart';
import 'swipe_sort_round.dart';

/// Swipe Sort: one card at a time with a yes/no question ("Is it a fruit?",
/// "2 + 3 = 5?"). The child swipes the card towards "Yes" or "No", or taps
/// the button.
///
/// A round is eight cards and ends on a clear "all finished" screen: no
/// endless feed of cards. After each answer Pip says what was right, so a
/// wrong swipe still teaches.
class SwipeSortPage extends StatefulWidget {
  const SwipeSortPage({super.key, this.random});

  /// Pass a seeded one in tests so a round repeats.
  final math.Random? random;

  /// Every line the game can say, for recorded audio (see `tool/voice`).
  static List<String> spokenLines(AppLocalizations l10n, Locale locale) => [
    for (final q in SwipeQuestion.values) ...[
      _SwipeSortPageState._question(l10n, PictureCard(q, '', yes: true)),
      _SwipeSortPageState._fact(l10n, locale, PictureCard(q, '', yes: true)),
      _SwipeSortPageState._fact(l10n, locale, PictureCard(q, '', yes: false)),
    ],
    _SwipeSortPageState._question(l10n, const SumCard(1, 1, 2)),
    for (var a = 0; a <= 5; a++)
      for (var b = 1; b <= 5; b++) _SwipeSortPageState._fact(l10n, locale, SumCard(a, b, a + b)),
  ];

  static const activityId = 'game.swipe_sort';
  static const worldId = 'games';
  static const skill = 'categories';

  @override
  State<SwipeSortPage> createState() => _SwipeSortPageState();
}

class _SwipeSortPageState extends State<SwipeSortPage> with SingleTickerProviderStateMixin {
  /// A swipe further than this, or faster than [_flingSpeed], answers.
  static const _swipeDistance = 90.0;
  static const _flingSpeed = 700.0;

  late final math.Random _random = widget.random ?? math.Random();
  late SwipeSortRound _round = SwipeSortRound(random: _random);
  late final AnimationController _move = AnimationController(vsync: this);

  /// Where the top card is, from its resting place.
  Offset _offset = Offset.zero;
  bool _busy = false;
  PipMood _mood = PipMood.happy;

  /// The line under the card after an answer, and whether it was right.
  ({String text, bool ok})? _feedback;
  ActivityResult? _result;
  final _timers = <Timer>[];

  /// Counts answers, so an old timer does not clear newer feedback.
  int _answers = 0;

  /// The card a drag started on. A drag only answers that card: the rest of
  /// a swipe must never answer the card that comes up next.
  int? _dragCard;

  /// The card on screen. It stays the answered one while that card flies
  /// away; the round has already moved on by then.
  int _shown = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _askQuestion();
    });
  }

  @override
  void dispose() {
    for (final t in _timers) {
      t.cancel();
    }
    _move.dispose();
    super.dispose();
  }

  void _later(Duration d, VoidCallback f) => _timers.add(
    Timer(d, () {
      if (mounted) f();
    }),
  );

  // ── Words ─────────────────────────────────────────────────────────────

  static String _question(AppLocalizations l10n, SwipeCard card) => switch (card) {
    SumCard() => l10n.swipeQSum,
    PictureCard(question: SwipeQuestion.fruit) => l10n.swipeQFruit,
    PictureCard(question: SwipeQuestion.animal) => l10n.swipeQAnimal,
    PictureCard(question: SwipeQuestion.yellow) => l10n.swipeQYellow,
    PictureCard(question: SwipeQuestion.flies) => l10n.swipeQFlies,
  };

  /// What is true about the card, said after every answer.
  static String _fact(AppLocalizations l10n, Locale locale, SwipeCard card) => switch (card) {
    SumCard(:final a, :final b, :final sum) => _sumText(locale, a, b, sum),
    PictureCard(question: SwipeQuestion.fruit, :final yes) => yes ? l10n.swipeFactFruit : l10n.swipeFactNotFruit,
    PictureCard(question: SwipeQuestion.animal, :final yes) => yes ? l10n.swipeFactAnimal : l10n.swipeFactNotAnimal,
    PictureCard(question: SwipeQuestion.yellow, :final yes) => yes ? l10n.swipeFactYellow : l10n.swipeFactNotYellow,
    PictureCard(question: SwipeQuestion.flies, :final yes) => yes ? l10n.swipeFactFlies : l10n.swipeFactNotFlies,
  };

  static String _sumText(Locale locale, int a, int b, int c) =>
      '${localizeDigits(a, locale)} + ${localizeDigits(b, locale)} = ${localizeDigits(c, locale)}';

  void _askQuestion() {
    if (_round.finished) return;
    GameKit.say(context, _question(context.l10n, _round.card));
  }

  // ── Answering ─────────────────────────────────────────────────────────

  /// +1 when "yes" is to the right. In Urdu the buttons swap sides, and so
  /// does the swipe: the card always goes towards the button it means.
  double get _yesSide => Directionality.of(context) == TextDirection.rtl ? -1 : 1;

  void _answer({required bool yes}) {
    if (_busy || _round.finished) return;
    final l10n = context.l10n;
    final locale = Localizations.localeOf(context);
    final card = _round.card;
    final ok = _round.answer(yes: yes);
    final fact = _fact(l10n, locale, card);
    _busy = true;

    if (ok) {
      HapticFeedback.selectionClick();
      GameKit.effect(context, SoundEffect.correct);
    } else {
      HapticFeedback.lightImpact();
      GameKit.effect(context, SoundEffect.wrong);
      // Teach the right answer before the next card asks anything.
      GameKit.say(context, fact);
    }
    setState(() {
      _mood = ok ? PipMood.cheer : PipMood.oops;
      _feedback = (text: '${ok ? l10n.swipeRight : l10n.swipeOops} $fact', ok: ok);
    });

    final width = MediaQuery.sizeOf(context).width;
    final away = Offset((yes ? _yesSide : -_yesSide) * (width + 120), -40);
    if (context.reduceMotion) {
      setState(() => _offset = Offset.zero);
      // No fly-away to wait for, but still a short pause, so one swipe or a
      // double tap never answers two cards.
      _later(const Duration(milliseconds: 300), () => _next(spoke: !ok));
    } else {
      _animateTo(away, const Duration(milliseconds: 320), Curves.easeIn, then: () => _next(spoke: !ok));
    }
  }

  void _next({required bool spoke}) {
    setState(() {
      _offset = Offset.zero;
      _busy = _round.finished;
      _shown = math.min(_round.index, _round.total - 1);
    });
    final shown = ++_answers;
    _later(const Duration(milliseconds: 1800), () {
      if (_answers == shown) {
        setState(() {
          _feedback = null;
          _mood = PipMood.happy;
        });
      }
    });
    if (_round.finished) {
      _later(const Duration(milliseconds: 900), _complete);
    } else {
      // After a correction, let Pip finish saying it first.
      _later(Duration(milliseconds: spoke ? 1600 : 150), _askQuestion);
    }
  }

  void _complete() {
    final result = ActivityResult(
      activityId: SwipeSortPage.activityId,
      worldId: SwipeSortPage.worldId,
      skill: SwipeSortPage.skill,
      correctFirstTry: _round.right,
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
      _round = SwipeSortRound(random: _random);
      _offset = Offset.zero;
      _busy = false;
      _mood = PipMood.happy;
      _feedback = null;
      _result = null;
      _answers = 0;
      _shown = 0;
    });
    _askQuestion();
  }

  // ── Dragging ──────────────────────────────────────────────────────────

  void _animateTo(Offset end, Duration duration, Curve curve, {VoidCallback? then}) {
    final tween = Tween(begin: _offset, end: end).chain(CurveTween(curve: curve)).animate(_move);
    void step() => setState(() => _offset = tween.value);
    tween.addListener(step);
    _move
      ..stop()
      ..duration = duration;
    _move.forward(from: 0).whenCompleteOrCancel(() {
      tween.removeListener(step);
      then?.call();
    });
  }

  void _onDragStart(DragStartDetails d) => _dragCard = _busy ? null : _round.index;

  void _onDragUpdate(DragUpdateDetails d) {
    if (_busy || _dragCard != _round.index) return;
    _move.stop();
    setState(() => _offset += Offset(d.delta.dx, d.delta.dy * .3));
  }

  void _onDragEnd(DragEndDetails d) {
    final started = _dragCard;
    _dragCard = null;
    if (_busy || started != _round.index) return;
    final vx = d.velocity.pixelsPerSecond.dx;
    final dx = _offset.dx;
    if (dx.abs() > _swipeDistance || (vx.abs() > _flingSpeed && vx.sign == dx.sign)) {
      _answer(yes: dx.sign == _yesSide.sign);
    } else if (context.reduceMotion) {
      setState(() => _offset = Offset.zero);
    } else {
      _animateTo(Offset.zero, const Duration(milliseconds: 260), Curves.easeOutBack);
    }
  }

  // ── Build ─────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final locale = Localizations.localeOf(context);
    final result = _result;
    if (result != null) {
      final body = l10n.swipeDoneBody(
        localizeDigits(result.correctFirstTry, locale),
        localizeDigits(result.total, locale),
      );
      return GameDoneView(result: result, body: body, onAgain: _restart);
    }

    final card = _round.cards[_shown];
    final question = _question(l10n, card);
    final answered = _round.index;
    return Scaffold(
      backgroundColor: AppColors.bgSky,
      body: Stack(
        children: [
          const GameClouds(low: false),
          SafeArea(
            child: Column(
              children: [
                GameTopBar(
                  done: _round.right,
                  total: _round.total,
                  progressLabel: l10n.swipeProgress(
                    localizeDigits(answered, locale),
                    localizeDigits(_round.total, locale),
                  ),
                  onClose: () => GameKit.leave(context),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(AppSpacing.s4, AppSpacing.s3, AppSpacing.s4, 0),
                  child: _QuestionCard(
                    question: question,
                    answered: answered,
                    total: _round.total,
                    mood: _mood,
                    onListen: _askQuestion,
                  ),
                ),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, box) {
                      final w = math.min(300.0, box.maxWidth - 80);
                      final h = math.min(w * 1.2, box.maxHeight - 40);
                      final tilt = (_offset.dx / math.max(w, 1)) * .35;
                      final lean = (_offset.dx * _yesSide / _swipeDistance).clamp(-1.0, 1.0);
                      return Center(
                        child: SizedBox(
                          width: w,
                          height: h,
                          child: Stack(
                            clipBehavior: Clip.none,
                            children: [
                              // The next card peeks out underneath.
                              if (_shown < _round.total - 1)
                                Positioned.fill(
                                  child: Transform.translate(
                                    offset: const Offset(0, 10),
                                    child: Transform.rotate(angle: -.09, child: const _CardBack()),
                                  ),
                                ),
                              Positioned.fill(
                                child: Transform.translate(
                                  offset: _offset,
                                  child: Transform.rotate(
                                    angle: tilt,
                                    child: GestureDetector(
                                      onPanStart: _onDragStart,
                                      onPanUpdate: _onDragUpdate,
                                      onPanEnd: _onDragEnd,
                                      child: _PopIn(
                                        key: ValueKey(_shown),
                                        child: _CardFace(
                                          key: const ValueKey('swipe-card'),
                                          card: card,
                                          lean: lean,
                                          label: l10n.swipeCardLabel(switch (card) {
                                            PictureCard(:final emoji) => emoji,
                                            SumCard(:final a, :final b, :final shown) => _sumText(locale, a, b, shown),
                                          }),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
                SizedBox(
                  height: 48,
                  child: Center(child: _FeedbackPill(feedback: _feedback)),
                ),
                const SizedBox(height: AppSpacing.s3),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    _AnswerButton(
                      yes: false,
                      label: l10n.swipeNo,
                      onTap: () => _answer(yes: false),
                    ),
                    const SizedBox(width: 72),
                    _AnswerButton(
                      yes: true,
                      label: l10n.swipeYes,
                      onTap: () => _answer(yes: true),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.s2),
                Text(
                  l10n.swipeHint,
                  style: context.text.bodySmall!.copyWith(color: AppColors.ink2, fontWeight: FontWeight.w700),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: AppSpacing.s3),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Pip and the question; tap to hear it again.
class _QuestionCard extends StatelessWidget {
  const _QuestionCard({
    required this.question,
    required this.answered,
    required this.total,
    required this.mood,
    required this.onListen,
  });

  final String question;
  final int answered;
  final int total;
  final PipMood mood;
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
      semanticLabel: '${context.l10n.listenAgain}. $question',
      child: Row(
        children: [
          PipMascot(size: 64, mood: mood),
          const SizedBox(width: AppSpacing.s2),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(question, style: context.text.titleLarge, maxLines: 2, overflow: TextOverflow.ellipsis),
                const SizedBox(height: AppSpacing.s1),
                Row(
                  children: [
                    for (var i = 0; i < total; i++)
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 250),
                        margin: const EdgeInsetsDirectional.only(end: 5),
                        width: 12,
                        height: 12,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: i < answered ? AppColors.accent : AppColors.line,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.s1),
          const Icon(Icons.volume_up_rounded, color: AppColors.primaryText, size: 28),
        ],
      ),
    );
  }
}

const _cardShade = Color(0xFFA9C7E6);

/// The card under the top one.
class _CardBack extends StatelessWidget {
  const _CardBack();

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.surface.withValues(alpha: .6),
        borderRadius: BorderRadius.circular(32),
      ),
    );
  }
}

/// The top card: a picture or a sum. While it is dragged, a tick or a cross
/// shows on the side it leans to.
class _CardFace extends StatelessWidget {
  const _CardFace({super.key, required this.card, required this.lean, required this.label});

  final SwipeCard card;

  /// -1 (leaning to "no") to 1 (leaning to "yes").
  final double lean;
  final String label;

  static Color _tint(SwipeCard card) => switch (card) {
    SumCard() => AppColors.primaryTint,
    PictureCard(question: SwipeQuestion.fruit) => const Color(0xFFFFE9E6),
    PictureCard(question: SwipeQuestion.animal) => const Color(0xFFE6F6EA),
    PictureCard(question: SwipeQuestion.yellow) => const Color(0xFFFFF4D6),
    PictureCard(question: SwipeQuestion.flies) => const Color(0xFFE6F0FF),
  };

  @override
  Widget build(BuildContext context) {
    final border = lean > .15
        ? AppColors.success.withValues(alpha: lean.clamp(0, 1))
        : lean < -.15
        ? AppColors.mascot.withValues(alpha: (-lean).clamp(0, 1))
        : Colors.transparent;
    return Semantics(
      label: label,
      excludeSemantics: true,
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(32),
          border: Border.all(color: border, width: 4),
          boxShadow: const [BoxShadow(color: _cardShade, offset: Offset(0, 8))],
        ),
        padding: const EdgeInsets.all(AppSpacing.s5),
        child: Stack(
          children: [
            Center(
              child: AspectRatio(
                aspectRatio: 1,
                child: Container(
                  decoration: BoxDecoration(color: _tint(card), borderRadius: BorderRadius.circular(28)),
                  alignment: Alignment.center,
                  child: LayoutBuilder(
                    builder: (context, box) => switch (card) {
                      PictureCard(:final emoji) => PictureView(EmojiPicture(emoji), size: box.maxWidth * .7),
                      SumCard(:final a, :final b, :final shown) => FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Padding(
                          padding: const EdgeInsets.all(AppSpacing.s3),
                          // Sums read left to right in every language.
                          child: Directionality(
                            textDirection: TextDirection.ltr,
                            child: Text(
                              _SwipeSortPageState._sumText(Localizations.localeOf(context), a, b, shown),
                              style: context.typo.tile(52).copyWith(color: AppColors.primaryText),
                            ),
                          ),
                        ),
                      ),
                    },
                  ),
                ),
              ),
            ),
            if (lean > .15)
              PositionedDirectional(
                top: 0,
                end: 0,
                child: Opacity(opacity: lean.clamp(0, 1), child: const _Stamp(yes: true)),
              ),
            if (lean < -.15)
              PositionedDirectional(
                top: 0,
                start: 0,
                child: Opacity(opacity: (-lean).clamp(0, 1), child: const _Stamp(yes: false)),
              ),
          ],
        ),
      ),
    );
  }
}

class _Stamp extends StatelessWidget {
  const _Stamp({required this.yes});

  final bool yes;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 56,
      height: 56,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: yes ? AppColors.success : AppColors.mascot,
        border: Border.all(color: Colors.white, width: 3),
      ),
      child: Icon(yes ? Icons.check_rounded : Icons.close_rounded, color: Colors.white, size: 34),
    );
  }
}

/// A new card grows in from slightly smaller; it just appears with reduced
/// motion.
class _PopIn extends StatelessWidget {
  const _PopIn({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (context.reduceMotion) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOut,
      builder: (context, t, child) => Opacity(
        opacity: t,
        child: Transform.scale(scale: .88 + .12 * t, child: child),
      ),
      child: child,
    );
  }
}

class _FeedbackPill extends StatelessWidget {
  const _FeedbackPill({required this.feedback});

  final ({String text, bool ok})? feedback;

  @override
  Widget build(BuildContext context) {
    final f = feedback;
    return AnimatedSwitcher(
      duration: context.reduceMotion ? Duration.zero : const Duration(milliseconds: 200),
      child: f == null
          ? const SizedBox.shrink()
          : Semantics(
              key: ValueKey(f),
              liveRegion: true,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
                margin: const EdgeInsets.symmetric(horizontal: AppSpacing.s4),
                decoration: BoxDecoration(
                  color: f.ok ? AppColors.successTint : const Color(0xFFFFEDD5),
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Text(
                  f.text,
                  style: context.text.titleSmall!.copyWith(
                    color: f.ok ? AppColors.successText : const Color(0xFF9A3412),
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
    );
  }
}

/// The big round "No" (orange cross) and "Yes" (green tick) buttons.
class _AnswerButton extends StatelessWidget {
  const _AnswerButton({required this.yes, required this.label, required this.onTap});

  final bool yes;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ClayPressable(
          color: yes ? AppColors.success : AppColors.mascot,
          shade: yes ? AppColors.successShade : const Color(0xFFC2410C),
          radius: 46,
          width: 92,
          height: 92,
          onTap: onTap,
          semanticLabel: label,
          child: Icon(yes ? Icons.check_rounded : Icons.close_rounded, color: Colors.white, size: 52),
        ),
        const SizedBox(height: AppSpacing.s2),
        ExcludeSemantics(child: Text(label, style: context.typo.tile(20))),
      ],
    );
  }
}
