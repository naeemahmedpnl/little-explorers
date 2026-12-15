import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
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
import 'bubble_pop_round.dart';

/// Bubble Pop: letters float up in bubbles, and the child pops the ones that
/// match the letter Pip asks for.
///
/// A round is three letters with four bubbles each (about a minute) and ends
/// on a clear "all finished" screen: there is no endless mode. With reduced
/// motion the bubbles stay still in fixed spots.
class BubblePopPage extends StatefulWidget {
  const BubblePopPage({super.key, this.random});

  /// Pass a seeded one in tests so a round repeats.
  final math.Random? random;

  /// Saved with the result, so the stars count on the map.
  static const activityId = 'game.bubble_pop';
  static const worldId = 'games';
  static const skill = 'letter_recognition';

  @override
  State<BubblePopPage> createState() => _BubblePopPageState();
}

enum _Phase { playing, between, done }

enum _BubbleState { spawning, floating, shaking, popping }

class _Bubble {
  _Bubble(this.id);

  final int id;
  String letter = '';
  int lane = 0;
  double x = 0; // centre, logical px
  double y = 0; // centre, logical px
  double size = 88;
  double phase = 0;
  _BubbleState state = _BubbleState.spawning;
  double t = 0; // seconds in the current state; below 0 = waiting to start
  bool scored = false; // a correct pop shows "+1"

  bool get gone => state == _BubbleState.popping && t >= _popTime;
}

const _popTime = .45;
const _spawnTime = .3;
const _shakeTime = .4;

class _BubblePopPageState extends State<BubblePopPage> with SingleTickerProviderStateMixin {
  static const _count = 7;
  static const _lanes = [.2, .5, .8];

  /// Still spots for reduced motion, as fractions of the screen.
  static const _slots = [
    Offset(.2, .39),
    Offset(.5, .35),
    Offset(.8, .41),
    Offset(.32, .6),
    Offset(.7, .62),
    Offset(.2, .83),
    Offset(.62, .86),
  ];

  late final math.Random _random = widget.random ?? math.Random();
  late final Ticker _ticker = createTicker(_tick);
  late String _language;
  late BubblePopRound _round;
  final _bubbles = [for (var i = 0; i < _count; i++) _Bubble(i)];

  Size _area = Size.zero;
  bool _calm = false;
  Duration _last = Duration.zero;
  double _clock = 0;
  _Phase _phase = _Phase.playing;
  double _phaseT = 0;
  bool _ending = false;
  PipMood _mood = PipMood.happy;
  double _moodT = 0;
  ActivityResult? _result;

  @override
  void initState() {
    super.initState();
    _language = context.read<AppSessionCubit>().state.profile?.language.locale.languageCode ?? 'en';
    _round = BubblePopRound(languageCode: _language, random: _random);
    _ticker.start();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _speakPrompt();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final calm = context.reduceMotion;
    if (calm != _calm) {
      _calm = calm;
      if (_area != Size.zero) _placeAll();
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  // ── Sound ──────────────────────────────────────────────────────────────

  void _speakPrompt() {
    final session = context.read<AppSessionCubit>().state;
    final profile = session.profile;
    if (!session.settings.voiceOn || profile == null) return;
    context.read<AudioService>().speak(context.l10n.bubblePopPrompt(_round.target), localeTag: profile.language.tag);
  }

  void _effect(SoundEffect effect) {
    if (!context.read<AppSessionCubit>().state.settings.soundOn) return;
    context.read<AudioService>().play(effect);
  }

  // ── Placing bubbles ────────────────────────────────────────────────────

  int _targetsInPlay({required _Bubble except}) =>
      _bubbles.where((b) => b != except && b.state != _BubbleState.popping && b.letter == _round.target).length;

  Offset _slot(int i) => Offset(_area.width * _slots[i].dx, _area.height * _slots[i].dy);

  double _newSize() => 82 + _random.nextDouble() * 14;

  /// Fills the screen with a fresh set of bubbles (round and wave start).
  void _placeAll() {
    for (final b in _bubbles) {
      b
        ..lane = b.id % _lanes.length
        ..size = _newSize()
        ..phase = _random.nextDouble() * math.pi * 2
        ..state = _BubbleState.spawning
        ..t = -b.id * .06
        ..scored = false
        ..letter = '';
      if (_calm) {
        final s = _slot(b.id);
        b
          ..x = s.dx
          ..y = s.dy;
      } else {
        b
          ..x = _area.width * _lanes[b.lane]
          ..y = _area.height * (.36 + b.id * .15);
      }
    }
    // Hand out letters to the bubbles on screen first, in random order, so the
    // targets are visible straight away but not always in the same spots.
    final order = [..._bubbles]..shuffle(_random);
    order.sort((a, b) => (a.y < _area.height ? 0 : 1).compareTo(b.y < _area.height ? 0 : 1));
    for (final b in order) {
      b.letter = _round.nextLetter(targetsInPlay: _targetsInPlay(except: b));
    }
  }

  /// Sends a popped or escaped bubble back in from the bottom.
  void _respawn(_Bubble b) {
    b
      ..letter = ''
      ..size = _newSize()
      ..phase = _random.nextDouble() * math.pi * 2
      ..scored = false
      ..state = _BubbleState.spawning
      ..t = 0;
    b.letter = _round.nextLetter(targetsInPlay: _targetsInPlay(except: b));
    if (_calm) {
      final s = _slot(b.id);
      b
        ..x = s.dx
        ..y = s.dy;
      _moveTarget(b);
      return;
    }
    // The lane with the most room below the others, so bubbles never overlap.
    double lowest(int lane) => _bubbles
        .where((o) => o != b && o.lane == lane && o.state != _BubbleState.popping)
        .fold(-1e9, (m, o) => math.max(m, o.y + o.size / 2));
    var best = 0;
    for (var lane = 1; lane < _lanes.length; lane++) {
      if (lowest(lane) < lowest(best)) best = lane;
    }
    b
      ..lane = best
      ..x = _area.width * _lanes[best]
      ..y = math.max(_area.height + b.size / 2 + 8, lowest(best) + b.size / 2 + 36 + _random.nextDouble() * 70);
  }

  /// With still bubbles a new target would come back in the very spot the
  /// child just tapped. Swap it with another bubble so the child has to look.
  void _moveTarget(_Bubble b) {
    if (b.letter != _round.target) return;
    final others = [
      for (final o in _bubbles)
        if (o != b && o.state == _BubbleState.floating && o.letter != _round.target) o,
    ];
    if (others.isEmpty) return;
    final o = others[_random.nextInt(others.length)];
    b.letter = o.letter;
    o
      ..letter = _round.target
      ..state = _BubbleState.spawning
      ..t = 0;
  }

  // ── Frame loop ─────────────────────────────────────────────────────────

  double get _speed => 46.0 + _round.wave * 8; // logical px per second

  void _tick(Duration elapsed) {
    final dt = _last == Duration.zero ? 0.0 : (elapsed - _last).inMicroseconds / 1e6;
    _last = elapsed;
    if (_area == Size.zero || _phase == _Phase.done) return;
    final step = math.min(dt, .05);
    _clock += step;

    if (_moodT > 0) {
      _moodT -= step;
      if (_moodT <= 0) _mood = PipMood.happy;
    }
    if (_phase == _Phase.between) {
      _phaseT += step;
      if (_ending && _phaseT >= 1.1) {
        _complete();
      } else if (!_ending && _phaseT >= 1.8) {
        _phase = _Phase.playing;
        _placeAll();
        _speakPrompt();
      }
    }

    for (final b in _bubbles) {
      b.t += step;
      switch (b.state) {
        case _BubbleState.spawning when b.t >= _spawnTime:
        case _BubbleState.shaking when b.t >= _shakeTime:
          b
            ..state = _BubbleState.floating
            ..t = 0;
        case _BubbleState.popping when b.t >= _popTime && _phase == _Phase.playing:
          _respawn(b);
        default:
          break;
      }
      if (!_calm && _phase == _Phase.playing && b.state != _BubbleState.popping) {
        b.y -= _speed * step;
        if (b.y < -b.size / 2) _respawn(b);
      }
    }
    setState(() {});
  }

  // ── Taps ───────────────────────────────────────────────────────────────

  void _setMood(PipMood mood) {
    _mood = mood;
    _moodT = .8;
  }

  void _onTap(_Bubble b) {
    if (_phase != _Phase.playing || b.state == _BubbleState.popping || b.letter.isEmpty) return;
    final outcome = _round.tap(b.letter);
    switch (outcome) {
      case BubbleTap.ignored:
        return;
      case BubbleTap.wrong:
        b
          ..state = _BubbleState.shaking
          ..t = 0;
        _setMood(PipMood.oops);
        HapticFeedback.lightImpact();
        _effect(SoundEffect.wrong);
      case BubbleTap.correct || BubbleTap.waveDone || BubbleTap.finished:
        b
          ..state = _BubbleState.popping
          ..t = 0
          ..scored = true;
        _setMood(PipMood.cheer);
        HapticFeedback.selectionClick();
        _effect(SoundEffect.correct);
        if (outcome != BubbleTap.correct) _clearWave(ending: outcome == BubbleTap.finished);
    }
    setState(() {});
  }

  /// Pops every bubble left on screen, one after another, as a little party.
  void _clearWave({required bool ending}) {
    _phase = _Phase.between;
    _phaseT = 0;
    _ending = ending;
    _moodT = 2;
    var k = 0;
    for (final o in _bubbles) {
      if (o.state == _BubbleState.popping) continue;
      o
        ..state = _BubbleState.popping
        ..t = -(.2 + k++ * .07)
        ..scored = false;
    }
  }

  void _complete() {
    final result = ActivityResult(
      activityId: BubblePopPage.activityId,
      worldId: BubblePopPage.worldId,
      skill: BubblePopPage.skill,
      correctFirstTry: _round.correctFirstTry,
      total: _round.total,
      hintsUsed: 0,
    );
    _phase = _Phase.done;
    _result = result;
    _ticker.stop();
    _effect(SoundEffect.complete);
    final profile = context.read<AppSessionCubit>().state.profile;
    if (profile != null) {
      final backup = context.read<CloudBackupService>();
      unawaited(
        context.read<ProgressRepository>().recordAttempt(profileId: profile.id, result: result).then((_) {
          // Back it up if the parent opted in. Never throws.
          backup.syncNow();
        }),
      );
    }
  }

  void _restart() {
    setState(() {
      _round = BubblePopRound(languageCode: _language, random: _random);
      _phase = _Phase.playing;
      _ending = false;
      _result = null;
      _mood = PipMood.happy;
      _moodT = 0;
      _last = Duration.zero;
      if (_area != Size.zero) _placeAll();
    });
    _ticker.start();
    _speakPrompt();
  }

  void _leave() => context.canPop() ? context.pop() : context.go(Routes.map);

  // ── Build ──────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final result = _result;
    if (_phase == _Phase.done && result != null) return _DoneView(result: result, onAgain: _restart);

    final l10n = context.l10n;
    return Scaffold(
      backgroundColor: AppColors.bgSky,
      body: Stack(
        children: [
          // The bubbles float behind the top bar and the prompt card.
          Positioned.fill(
            child: LayoutBuilder(
              builder: (context, box) {
                final size = box.biggest;
                if (size != _area) {
                  final first = _area == Size.zero;
                  _area = size;
                  first ? _placeAll() : _reflow();
                }
                return ClipRect(
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      const _Clouds(),
                      for (final b in _bubbles)
                        if (!b.gone) _buildBubble(context, b),
                    ],
                  ),
                );
              },
            ),
          ),
          SafeArea(
            child: Column(
              children: [
                _TopBar(found: _round.found, total: _round.total, onClose: _leave),
                Padding(
                  padding: const EdgeInsets.fromLTRB(AppSpacing.s4, AppSpacing.s3, AppSpacing.s4, 0),
                  child: _PromptCard(
                    prompt: l10n.bubblePopPrompt(_round.target),
                    target: _round.target,
                    foundInWave: _phase == _Phase.playing ? _round.foundInWave : _round.targetsPerWave,
                    perWave: _round.targetsPerWave,
                    mood: _mood,
                    onListen: _speakPrompt,
                  ),
                ),
              ],
            ),
          ),
          if (_phase == _Phase.between && !_ending && _phaseT > .35) Center(child: _WaveBanner(letter: _round.target)),
        ],
      ),
    );
  }

  /// Keeps bubbles in their lanes or spots after the screen size changes.
  void _reflow() {
    for (final b in _bubbles) {
      if (_calm) {
        final s = _slot(b.id);
        b
          ..x = s.dx
          ..y = s.dy;
      } else {
        b.x = _area.width * _lanes[b.lane];
      }
    }
  }

  static const _letterColors = [AppColors.primary, AppColors.mascotShade, AppColors.successShade, AppColors.story];

  Widget _buildBubble(BuildContext context, _Bubble b) {
    final s = b.size;
    final wobble = _calm ? 0.0 : math.sin(_clock * 1.7 + b.phase) * 6;
    var scale = 1.0;
    var opacity = 1.0;
    var dx = 0.0;
    var popProgress = 0.0;
    switch (b.state) {
      case _BubbleState.spawning when _calm:
        opacity = b.t <= 0 ? 0 : (b.t / _spawnTime).clamp(0.0, 1.0);
      case _BubbleState.spawning:
        scale = b.t <= 0 ? 0 : Curves.easeOutBack.transform((b.t / _spawnTime).clamp(0.0, 1.0));
      case _BubbleState.shaking:
        if (!_calm) dx = math.sin(b.t * 42) * 8 * (1 - b.t / _shakeTime);
      case _BubbleState.popping:
        popProgress = (b.t / _popTime).clamp(0.0, 1.0);
        if (!_calm) scale = 1 + .35 * popProgress;
        opacity = 1 - popProgress;
      case _BubbleState.floating:
        break;
    }
    // A zero scale is a degenerate transform: skip the bubble until it has
    // grown a little instead of asking the renderer to draw it.
    if (scale < .05 || opacity <= 0) return const SizedBox.shrink();
    final popping = b.state == _BubbleState.popping;
    final label = context.l10n.bubbleLabel(b.letter);
    return Positioned(
      key: ValueKey('bubble-${b.id}'),
      left: b.x - s / 2 + wobble + dx,
      top: b.y - s / 2,
      width: s,
      height: s,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          if (popping && b.t >= 0)
            Positioned.fill(
              child: IgnorePointer(
                child: _Burst(progress: popProgress, scored: b.scored),
              ),
            ),
          IgnorePointer(
            ignoring: popping,
            child: Opacity(
              opacity: opacity,
              child: Transform.scale(
                scale: scale,
                child: Semantics(
                  button: true,
                  label: label,
                  excludeSemantics: true,
                  onTap: () => _onTap(b),
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    // Tap-down, not tap-up: the bubble is moving under the finger.
                    onTapDown: (_) => _onTap(b),
                    child: _BubbleFace(
                      letter: b.letter,
                      size: s,
                      color: _letterColors[b.id % _letterColors.length],
                      wrong: b.state == _BubbleState.shaking,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.found, required this.total, required this.onClose});

  final int found;
  final int total;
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
              label: l10n.bubblePopProgress(localizeDigits(found, locale), localizeDigits(total, locale)),
              excludeSemantics: true,
              child: Container(
                height: 16,
                decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(99)),
                alignment: AlignmentDirectional.centerStart,
                child: TweenAnimationBuilder<double>(
                  tween: Tween(end: total == 0 ? 0 : found / total),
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
                  Text(localizeDigits(found, locale), style: context.typo.tile(18)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PromptCard extends StatelessWidget {
  const _PromptCard({
    required this.prompt,
    required this.target,
    required this.foundInWave,
    required this.perWave,
    required this.mood,
    required this.onListen,
  });

  final String prompt;
  final String target;
  final int foundInWave;
  final int perWave;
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
      semanticLabel: '${context.l10n.listenAgain}. $prompt',
      child: Row(
        children: [
          PipMascot(size: 64, mood: mood),
          const SizedBox(width: AppSpacing.s2),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(prompt, style: context.text.titleLarge, maxLines: 2, overflow: TextOverflow.ellipsis),
                const SizedBox(height: AppSpacing.s1),
                Row(
                  children: [
                    for (var i = 0; i < perWave; i++)
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 250),
                        margin: const EdgeInsetsDirectional.only(end: 6),
                        width: 14,
                        height: 14,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: i < foundInWave ? AppColors.accent : AppColors.line,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.s2),
          _LetterBadge(letter: target, size: 58),
        ],
      ),
    );
  }
}

class _LetterBadge extends StatelessWidget {
  const _LetterBadge({required this.letter, required this.size});

  final String letter;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        color: AppColors.primary,
        shape: BoxShape.circle,
        boxShadow: [BoxShadow(color: AppColors.primaryShade, offset: Offset(0, 4))],
      ),
      child: Text(letter, style: context.typo.tile(size * .55).copyWith(color: Colors.white)),
    );
  }
}

class _BubbleFace extends StatelessWidget {
  const _BubbleFace({required this.letter, required this.size, required this.color, required this.wrong});

  final String letter;
  final double size;
  final Color color;
  final bool wrong;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          center: const Alignment(-.35, -.4),
          radius: .95,
          colors: [
            Colors.white.withValues(alpha: .92),
            const Color(0xFFEAF6FF).withValues(alpha: .7),
            const Color(0xFFC9E8FF).withValues(alpha: .55),
          ],
          stops: const [0, .55, 1],
        ),
        border: Border.all(color: wrong ? AppColors.mascot : Colors.white, width: 4),
      ),
      child: Stack(
        children: [
          // The shine that makes it read as a bubble.
          PositionedDirectional(
            start: size * .2,
            top: size * .15,
            width: size * .24,
            height: size * .14,
            child: Transform.rotate(
              angle: -.6,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.all(Radius.elliptical(size * .12, size * .07)),
                ),
              ),
            ),
          ),
          Center(
            child: Text(letter, style: context.typo.tile(size * .46).copyWith(color: color)),
          ),
        ],
      ),
    );
  }
}

/// The ring, droplets and "+1" of a popping bubble.
class _Burst extends StatelessWidget {
  const _Burst({required this.progress, required this.scored});

  final double progress;
  final bool scored;

  @override
  Widget build(BuildContext context) {
    final locale = Localizations.localeOf(context);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(child: CustomPaint(painter: _BurstPainter(progress))),
        if (scored)
          Positioned(
            left: -20,
            right: -20,
            top: 4 - progress * 44,
            child: Opacity(
              opacity: (1 - progress).clamp(0.0, 1.0),
              child: Text(
                '+${localizeDigits(1, locale)}',
                textAlign: TextAlign.center,
                style: context.typo.tile(30).copyWith(color: AppColors.successText),
              ),
            ),
          ),
      ],
    );
  }
}

class _BurstPainter extends CustomPainter {
  _BurstPainter(this.p);

  final double p;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2;
    final fade = (1 - p).clamp(0.0, 1.0);
    canvas.drawCircle(
      c,
      r * (.7 + .8 * p),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5 * fade + .5
        ..color = AppColors.accent.withValues(alpha: fade),
    );
    final drop = Paint()..color = Colors.white.withValues(alpha: fade);
    final dropEdge = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = AppColors.primary.withValues(alpha: fade * .5);
    for (var k = 0; k < 6; k++) {
      final a = k * math.pi / 3 + .4;
      final at = c + Offset(math.cos(a), math.sin(a)) * r * (.75 + .7 * p);
      final dr = 6 * fade + 1;
      canvas
        ..drawCircle(at, dr, drop)
        ..drawCircle(at, dr, dropEdge);
    }
  }

  @override
  bool shouldRepaint(covariant _BurstPainter old) => old.p != p;
}

class _WaveBanner extends StatelessWidget {
  const _WaveBanner({required this.letter});

  final String letter;

  @override
  Widget build(BuildContext context) {
    final card = Container(
      padding: const EdgeInsets.fromLTRB(AppSpacing.s6, AppSpacing.s5, AppSpacing.s6, AppSpacing.s6),
      decoration: BoxDecoration(
        color: AppColors.successTint,
        borderRadius: BorderRadius.circular(AppRadius.xxl),
        border: Border.all(color: const Color(0xFFA8DDBA), width: 3),
        boxShadow: const [BoxShadow(color: Color(0xFFA8DDBA), offset: Offset(0, 6))],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            context.l10n.bubblePopNextLetter,
            style: context.text.headlineMedium!.copyWith(color: AppColors.successText),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: AppSpacing.s3),
          _LetterBadge(letter: letter, size: 84),
        ],
      ),
    );
    if (context.reduceMotion) return card;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: .6, end: 1),
      duration: AppMotion.rise,
      curve: Curves.easeOutBack,
      builder: (context, t, child) => Transform.scale(scale: t, child: child),
      child: card,
    );
  }
}

/// Soft clouds behind the bubbles.
class _Clouds extends StatelessWidget {
  const _Clouds();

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
            Positioned(left: 60, bottom: 60, child: cloud(150, 52)),
          ],
        ),
      ),
    );
  }
}

/// "Well done, all finished!" with stars and a clear way out.
class _DoneView extends StatelessWidget {
  const _DoneView({required this.result, required this.onAgain});

  final ActivityResult result;
  final VoidCallback onAgain;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final locale = Localizations.localeOf(context);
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
                l10n.bubblePopDoneTitle,
                style: context.text.displayLarge!.copyWith(fontSize: 40),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.s2),
              Text(
                l10n.bubblePopDoneBody(localizeDigits(result.total, locale)),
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
