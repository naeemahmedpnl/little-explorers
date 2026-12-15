import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../app/session/app_session_cubit.dart';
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
import 'word_train_round.dart';

/// Word Train: a picture and its word ("Spell CAT!"), and a train with one
/// empty wagon per letter. The child drags the right letter to the train,
/// or taps it, wagon by wagon. A full train toots and drives off, and the
/// next one rolls in.
///
/// A round is five words and ends on a clear "all finished" screen.
class WordTrainPage extends StatefulWidget {
  const WordTrainPage({super.key, this.random});

  /// Pass a seeded one in tests so a round repeats.
  final math.Random? random;

  /// Every line the game can say, for recorded audio (see `tool/voice`).
  static List<String> spokenLines(AppLocalizations l10n, Locale locale) {
    final words = WordDeck.wordsFor(locale.languageCode);
    return [
      for (final w in words) ...[l10n.wordTrainPrompt(w.spoken), l10n.wordTrainCheer(w.spoken), w.spoken],
      ...{for (final w in words) ...w.letters},
      l10n.wordTrainWrong,
    ];
  }

  static const activityId = 'game.word_train';
  static const worldId = 'games';
  static const skill = 'spelling';

  @override
  State<WordTrainPage> createState() => _WordTrainPageState();
}

class _WordTrainPageState extends State<WordTrainPage> with SingleTickerProviderStateMixin {
  late final math.Random _random = widget.random ?? math.Random();
  late String _language;
  late WordTrainRound _round;

  /// What is on screen. After the last letter of a word the round has moved
  /// on, but the full train stays until it has driven away.
  late TrainWord _word;
  int _loaded = 0;
  List<String> _tray = const [];

  /// Where the train is: 0 in place, ±1.3 off screen to one side.
  late final AnimationController _drive = AnimationController(
    vsync: this,
    lowerBound: -1.5,
    upperBound: 1.5,
    value: 0,
  );

  PipMood _mood = PipMood.happy;
  String? _say;
  bool _sayWrong = false;
  int? _wrongSlot;
  int _wrongCount = 0;
  bool _busy = false;
  ActivityResult? _result;
  final _timers = <Timer>[];
  int _events = 0;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _language = context.read<AppSessionCubit>().state.profile?.language.locale.languageCode ?? 'en';
    _newRound();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _askAloud();
    });
  }

  @override
  void dispose() {
    for (final t in _timers) {
      t.cancel();
    }
    _drive.dispose();
    super.dispose();
  }

  void _newRound() {
    _round = WordTrainRound(languageCode: _language, random: _random);
    _word = _round.word;
    _loaded = 0;
    _tray = _round.tray;
  }

  void _later(Duration d, VoidCallback f) => _timers.add(
    Timer(d, () {
      if (mounted) f();
    }),
  );

  void _askAloud() {
    if (_round.finished) return;
    GameKit.say(context, context.l10n.wordTrainPrompt(_round.word.spoken));
  }

  /// The way the engine faces: the train leaves that way and the next one
  /// comes in from behind.
  double get _ahead => Directionality.of(context) == TextDirection.rtl ? 1 : -1;

  // ── Loading letters ───────────────────────────────────────────────────

  void _pick(int slot) {
    if (_busy) return;
    final letter = slot >= 0 && slot < _tray.length ? _tray[slot] : null;
    final outcome = _round.pick(slot);
    if (outcome == TrainPick.ignored) return;
    final l10n = context.l10n;
    final event = ++_events;

    if (outcome == TrainPick.wrong) {
      HapticFeedback.lightImpact();
      GameKit.effect(context, SoundEffect.wrong);
      GameKit.say(context, l10n.wordTrainWrong);
      setState(() {
        _mood = PipMood.oops;
        _say = l10n.wordTrainWrong;
        _sayWrong = true;
        _wrongSlot = slot;
        _wrongCount++;
      });
      _later(const Duration(milliseconds: 800), () {
        if (_events == event) setState(() => _wrongSlot = null);
      });
      _later(const Duration(milliseconds: 1600), () {
        if (_events == event) {
          setState(() {
            _mood = PipMood.happy;
            _say = null;
          });
        }
      });
      return;
    }

    HapticFeedback.selectionClick();
    if (outcome == TrainPick.placed) {
      GameKit.effect(context, SoundEffect.correct);
      if (letter != null) GameKit.say(context, letter);
      setState(() {
        _loaded = _round.loaded;
        _tray = _round.tray;
        _mood = PipMood.happy;
        _say = null;
        _sayWrong = false;
        _wrongSlot = null;
      });
      return;
    }

    // The word is complete: say it, then the train drives off.
    final word = _word;
    GameKit.effect(context, SoundEffect.correct);
    GameKit.say(context, l10n.wordTrainCheer(word.spoken));
    setState(() {
      _loaded = word.letters.length;
      _mood = PipMood.cheer;
      _say = l10n.wordTrainCheer(word.written);
      _sayWrong = false;
      _wrongSlot = null;
      _busy = true;
    });

    final still = context.reduceMotion;
    _later(Duration(milliseconds: still ? 1400 : 900), () async {
      if (!still) {
        await _drive.animateTo(1.3 * _ahead, duration: const Duration(milliseconds: 900), curve: Curves.easeIn);
        if (!mounted) return;
      }
      if (_round.finished) {
        _complete();
        return;
      }
      setState(() {
        _word = _round.word;
        _loaded = 0;
        _tray = _round.tray;
        _say = null;
        _mood = PipMood.happy;
      });
      _askAloud();
      if (!still) {
        _drive.value = -1.3 * _ahead;
        await _drive.animateTo(0, duration: const Duration(milliseconds: 800), curve: Curves.easeOut);
        if (!mounted) return;
      }
      setState(() => _busy = false);
    });
  }

  void _complete() {
    final result = ActivityResult(
      activityId: WordTrainPage.activityId,
      worldId: WordTrainPage.worldId,
      skill: WordTrainPage.skill,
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
    _drive.value = 0;
    setState(() {
      _newRound();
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
        body: l10n.wordTrainDoneBody(localizeDigits(_round.words.length, locale)),
        onAgain: _restart,
      );
    }

    final word = _word;
    final done = math.min(_round.index, _round.words.length);
    return Scaffold(
      backgroundColor: AppColors.bgSky,
      body: Stack(
        children: [
          const GameClouds(low: false),
          SafeArea(
            child: Column(
              children: [
                GameTopBar(
                  done: done,
                  total: _round.words.length,
                  progressLabel: l10n.wordTrainProgress(
                    localizeDigits(done, locale),
                    localizeDigits(_round.words.length, locale),
                  ),
                  onClose: () => GameKit.leave(context),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(AppSpacing.s3, AppSpacing.s3, AppSpacing.s4, 0),
                  child: Row(
                    children: [
                      PipMascot(size: 72, mood: _mood),
                      const SizedBox(width: AppSpacing.s2),
                      Expanded(
                        child: _AskCard(
                          prompt: l10n.wordTrainPrompt(word.written),
                          spoken: l10n.wordTrainPrompt(word.spoken),
                          onListen: _askAloud,
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, box) {
                      final picture = (box.maxHeight - 210).clamp(70.0, 210.0);
                      return Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          _Picture(word: word, height: picture, onTap: () => GameKit.say(context, word.spoken)),
                          SizedBox(
                            height: 52,
                            child: Center(
                              child: _say == null ? null : _Bubble(text: _say!, wrong: _sayWrong),
                            ),
                          ),
                          AnimatedBuilder(
                            animation: _drive,
                            builder: (context, child) => _Train(
                              word: word,
                              loaded: _loaded,
                              drive: _drive.value,
                              enabled: !_busy,
                              onLetter: _pick,
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
                _Tray(
                  letters: _tray,
                  wrongSlot: _wrongSlot,
                  wrongCount: _wrongCount,
                  enabled: !_busy,
                  onPick: _pick,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The ask; tap to hear it again.
class _AskCard extends StatelessWidget {
  const _AskCard({required this.prompt, required this.spoken, required this.onListen});

  final String prompt;
  final String spoken;
  final VoidCallback onListen;

  @override
  Widget build(BuildContext context) {
    return ClayPressable(
      color: AppColors.surface,
      shade: const Color(0xFFCFE0F3),
      radius: AppRadius.xl,
      depth: AppClay.md,
      padding: const EdgeInsetsDirectional.fromSTEB(AppSpacing.s4, AppSpacing.s2, AppSpacing.s3, AppSpacing.s2),
      onTap: onListen,
      semanticLabel: '${context.l10n.listenAgain}. $spoken',
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  context.l10n.gameWordTrain,
                  style: context.text.bodySmall!.copyWith(color: AppColors.ink2, fontWeight: FontWeight.w700),
                ),
                Text(prompt, style: context.text.titleLarge, maxLines: 2, overflow: TextOverflow.ellipsis),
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

/// The picture of the word; tap to hear the word.
class _Picture extends StatelessWidget {
  const _Picture({required this.word, required this.height, required this.onTap});

  final TrainWord word;
  final double height;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ClayPressable(
      color: AppColors.surface,
      shade: const Color(0xFFCFE0F3),
      radius: 30,
      depth: AppClay.md,
      width: height * 1.15,
      height: height,
      onTap: onTap,
      semanticLabel: word.spoken,
      child: Center(child: _Emoji(word.emoji, size: height * .6)),
    );
  }
}

/// Pip's feedback: the finished word, or a nudge after a wrong letter.
class _Bubble extends StatelessWidget {
  const _Bubble({required this.text, required this.wrong});

  final String text;
  final bool wrong;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 320),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(20),
          boxShadow: const [BoxShadow(color: Color(0xFFCFE0F3), offset: Offset(0, 4))],
        ),
        child: Text(
          text,
          style: context.typo.tile(20).copyWith(color: wrong ? const Color(0xFF9A3412) : AppColors.ink),
          textAlign: TextAlign.center,
          maxLines: 1,
        ),
      ),
    );
  }
}

/// The engine and one wagon per letter, on a track. Letters dropped
/// anywhere on the train go to the next empty wagon.
class _Train extends StatelessWidget {
  const _Train({
    required this.word,
    required this.loaded,
    required this.drive,
    required this.enabled,
    required this.onLetter,
  });

  final TrainWord word;
  final int loaded;

  /// Offset of the train, in train widths.
  final double drive;
  final bool enabled;
  final ValueChanged<int> onLetter;

  static const _colors = [Color(0xFF2563EB), Color(0xFF1E9E5A), Color(0xFF8B5CF6), Color(0xFFF59E0B)];

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final locale = Localizations.localeOf(context);
    final n = word.letters.length;
    return LayoutBuilder(
      builder: (context, box) {
        const engine = 84.0;
        const gap = 6.0;
        final wagon = math.min(78.0, (box.maxWidth - 32 - engine - gap * n) / n);
        final height = wagon * 1.1;
        return DragTarget<int>(
          onWillAcceptWithDetails: (_) => enabled,
          onAcceptWithDetails: (d) => onLetter(d.data),
          builder: (context, candidates, _) {
            final hovering = candidates.isNotEmpty;
            return Semantics(
              key: const ValueKey('train'),
              container: true,
              label: l10n.wordTrainLoaded(localizeDigits(loaded, locale), localizeDigits(n, locale)),
              excludeSemantics: true,
              child: SizedBox(
                height: height + 30,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    // The track.
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 10,
                      child: Container(height: 8, color: const Color(0xFF7A5230)),
                    ),
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      height: 10,
                      child: Row(
                        children: [
                          for (var i = 0; i < box.maxWidth ~/ 30; i++) ...[
                            Container(width: 14, color: const Color(0xFFA97B50)),
                            const SizedBox(width: 16),
                          ],
                        ],
                      ),
                    ),
                    Positioned.fill(
                      bottom: 18,
                      child: FractionalTranslation(
                        translation: Offset(drive, 0),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              const _Engine(width: engine),
                              for (var i = 0; i < n; i++) ...[
                                const SizedBox(width: gap),
                                _Wagon(
                                  width: wagon,
                                  height: height,
                                  letter: i < loaded ? word.letters[i] : null,
                                  color: _colors[i % _colors.length],
                                  next: i == loaded,
                                  hovering: hovering,
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class _Engine extends StatelessWidget {
  const _Engine({required this.width});

  final double width;

  @override
  Widget build(BuildContext context) {
    final rtl = Directionality.of(context) == TextDirection.rtl;
    return SizedBox(
      width: width,
      height: 100,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // Chimney at the front, cab window at the back.
          PositionedDirectional(
            start: 8,
            top: 0,
            child: Container(
              width: 22,
              height: 30,
              decoration: const BoxDecoration(
                color: AppColors.ink,
                borderRadius: BorderRadius.vertical(top: Radius.circular(6)),
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            top: 26,
            height: 66,
            child: Container(
              decoration: BoxDecoration(
                color: const Color(0xFFE5484D),
                borderRadius: BorderRadius.only(
                  topLeft: Radius.circular(rtl ? 26 : 16),
                  topRight: Radius.circular(rtl ? 16 : 26),
                  bottomLeft: const Radius.circular(10),
                  bottomRight: const Radius.circular(10),
                ),
              ),
            ),
          ),
          PositionedDirectional(
            start: 46,
            top: 36,
            child: Container(
              width: 28,
              height: 24,
              decoration: BoxDecoration(color: const Color(0xFFDDF1FF), borderRadius: BorderRadius.circular(6)),
            ),
          ),
          const PositionedDirectional(start: 10, bottom: -6, child: _Wheel(size: 24)),
          const PositionedDirectional(start: 50, bottom: -6, child: _Wheel(size: 24)),
        ],
      ),
    );
  }
}

class _Wheel extends StatelessWidget {
  const _Wheel({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: AppColors.ink,
      shape: BoxShape.circle,
      border: Border.all(color: AppColors.surface, width: 4),
    ),
  );
}

class _Wagon extends StatelessWidget {
  const _Wagon({
    required this.width,
    required this.height,
    required this.letter,
    required this.color,
    required this.next,
    required this.hovering,
  });

  final double width;
  final double height;
  final String? letter;
  final Color color;

  /// The wagon the next letter goes to.
  final bool next;
  final bool hovering;

  @override
  Widget build(BuildContext context) {
    final letter = this.letter;
    final Widget body;
    if (letter != null) {
      body = Container(
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(14)),
        alignment: Alignment.center,
        child: _PopIn(
          child: Text(letter, style: context.typo.tile(width * .56).copyWith(color: Colors.white, height: 1.1)),
        ),
      );
    } else {
      final ring = next ? (hovering ? AppColors.success : const Color(0xFFFFB800)) : const Color(0xFFA9C7E6);
      body = Container(
        decoration: BoxDecoration(
          color: next && hovering ? AppColors.successTint : AppColors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: ring, width: next ? 4 : 3),
        ),
        alignment: Alignment.center,
        child: next ? Text('?', style: context.typo.tile(width * .5).copyWith(color: const Color(0xFFC98A00))) : null,
      );
    }
    return SizedBox(
      width: width,
      height: height + 10,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(left: 0, right: 0, top: 0, height: height, child: body),
          Positioned(
            left: width * .14,
            bottom: -2,
            child: _Wheel(size: width * .26),
          ),
          Positioned(
            right: width * .14,
            bottom: -2,
            child: _Wheel(size: width * .26),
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

/// Letters to choose from for the next wagon.
class _Tray extends StatelessWidget {
  const _Tray({
    required this.letters,
    required this.wrongSlot,
    required this.wrongCount,
    required this.enabled,
    required this.onPick,
  });

  final List<String> letters;
  final int? wrongSlot;
  final int wrongCount;
  final bool enabled;
  final ValueChanged<int> onPick;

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
          Row(
            children: [
              for (var i = 0; i < letters.length; i++) ...[
                if (i > 0) const SizedBox(width: 10),
                Expanded(
                  child: _LetterTile(
                    key: ValueKey('letter-$i-${letters[i]}'),
                    slot: i,
                    letter: letters[i],
                    wrong: wrongSlot == i,
                    shakeKey: wrongCount,
                    enabled: enabled,
                    onPick: onPick,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 12),
          Text(
            context.l10n.wordTrainHint,
            style: context.text.bodySmall!.copyWith(color: AppColors.ink2, fontWeight: FontWeight.w700),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

class _LetterTile extends StatelessWidget {
  const _LetterTile({
    super.key,
    required this.slot,
    required this.letter,
    required this.wrong,
    required this.shakeKey,
    required this.enabled,
    required this.onPick,
  });

  final int slot;
  final String letter;
  final bool wrong;
  final int shakeKey;
  final bool enabled;
  final ValueChanged<int> onPick;

  @override
  Widget build(BuildContext context) {
    Widget tile({bool lifted = false}) => Container(
      height: 76,
      decoration: BoxDecoration(
        color: wrong ? const Color(0xFFFFEDD5) : const Color(0xFFFFF4DB),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: wrong ? AppColors.mascot : Colors.transparent, width: 3),
        boxShadow: const [BoxShadow(color: Color(0xFFF5D38A), offset: Offset(0, 5))],
      ),
      alignment: Alignment.center,
      child: Opacity(
        opacity: lifted ? .25 : 1,
        child: Text(letter, style: context.typo.tile(40).copyWith(color: AppColors.ink, height: 1.1)),
      ),
    );

    Widget child = Semantics(
      button: true,
      label: context.l10n.wordTrainLetter(letter),
      onTap: enabled ? () => onPick(slot) : null,
      excludeSemantics: true,
      child: GestureDetector(
        onTap: enabled ? () => onPick(slot) : null,
        child: Draggable<int>(
          data: slot,
          maxSimultaneousDrags: enabled ? 1 : 0,
          feedback: Material(
            type: MaterialType.transparency,
            child: Text(letter, style: context.typo.tile(64).copyWith(color: AppColors.primaryText)),
          ),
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
