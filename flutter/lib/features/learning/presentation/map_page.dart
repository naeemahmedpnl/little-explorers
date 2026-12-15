import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/routes.dart';
import '../../../app/session/app_session_cubit.dart';
import '../../../core/design_system/app_colors.dart';
import '../../../core/design_system/app_metrics.dart';
import '../../../core/design_system/app_theme.dart';
import '../../../core/design_system/widgets/clay.dart';
import '../../../core/design_system/widgets/error_view.dart';
import '../../../core/design_system/widgets/pip_mascot.dart';
import '../../../core/utils/digits.dart';
import '../../../l10n/l10n.dart';
import '../bloc/overview_cubit.dart';
import '../domain/learning_content.dart';
import 'world_style.dart';

/// Home: the adventure map with the four worlds on a winding path.
class MapPage extends StatelessWidget {
  const MapPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final session = context.watch<AppSessionCubit>().state;
    return Scaffold(
      backgroundColor: AppColors.bgSky,
      body: SafeArea(
        child: BlocBuilder<OverviewCubit, OverviewState>(
          builder: (context, overview) {
            final content = overview.content;
            if (overview.error && content == null) {
              return ErrorView(
                icon: Icons.map_outlined,
                title: l10n.contentErrorTitle,
                message: l10n.contentErrorBody,
                retryLabel: l10n.tryAgain,
                onRetry: () {
                  final tag = session.profile?.language.tag;
                  if (tag != null) context.read<OverviewCubit>().load(tag);
                },
              );
            }
            return Column(
              children: [
                _TopBar(
                  nickname: session.profile?.nickname ?? l10n.explorer,
                  stars: overview.progress.totalStars,
                  soundOn: session.settings.soundOn,
                ),
                Expanded(
                  child: content == null ? const _MapSkeleton() : _WorldPath(content: content, overview: overview),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(AppSpacing.s4, 0, AppSpacing.s4, AppSpacing.s4),
                  child: Column(
                    children: [
                      const _GamesRow(),
                      if (overview.upNext case final next?) ...[
                        const SizedBox(height: AppSpacing.s3),
                        _UpNextCard(activity: next),
                      ],
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.nickname, required this.stars, required this.soundOn});

  final String nickname;
  final int stars;
  final bool soundOn;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final locale = Localizations.localeOf(context);
    final session = context.read<AppSessionCubit>();
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.s4),
      child: Row(
        children: [
          // The name pill takes all free room (no Spacer competing for it).
          Expanded(
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              // Language and comfort settings live in Settings, behind the grown-up gate;
              // the small lock tells children this one is for grown-ups.
              child: ClayPressable(
                color: AppColors.surface,
                shade: const Color(0xFFA9C7E6),
                radius: 99,
                depth: AppClay.sm,
                padding: const EdgeInsetsDirectional.fromSTEB(4, 4, 14, 4),
                onTap: () => context.push(Routes.gate(next: Routes.parentSettingsFromMap)),
                semanticLabel: '$nickname. ${l10n.profileSettingsHint}',
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const _ProfileAvatar(),
                    const SizedBox(width: AppSpacing.s2),
                    Flexible(
                      child: Text(
                        nickname,
                        style: context.text.titleLarge!.copyWith(fontSize: 17),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.s2),
          ClayPressable(
            color: AppColors.surface,
            shade: const Color(0xFFA9C7E6),
            radius: 99,
            depth: AppClay.sm,
            height: AppSpacing.minTouchTarget,
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s3),
            onTap: () => context.push(Routes.rewards),
            semanticLabel: '${l10n.rewardsTitle}: ${l10n.starsEarned(stars)}',
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.star_rounded, color: AppColors.accent, size: 26),
                const SizedBox(width: AppSpacing.s1),
                Text(localizeDigits(stars, locale), style: context.typo.tile(18)),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.s2),
          ClayIconButton(
            icon: soundOn ? Icons.volume_up_rounded : Icons.volume_off_rounded,
            semanticLabel: soundOn ? l10n.soundOn : l10n.soundOff,
            shade: const Color(0xFFA9C7E6),
            onPressed: () => session.updateSettings(session.state.settings.copyWith(soundOn: !soundOn)),
          ),
          const SizedBox(width: AppSpacing.s2),
          ClayIconButton(
            icon: Icons.lock_outline_rounded,
            semanticLabel: l10n.parentArea,
            shade: const Color(0xFFA9C7E6),
            onPressed: () => context.push(Routes.gate(next: Routes.parent)),
          ),
        ],
      ),
    );
  }
}

class _ProfileAvatar extends StatelessWidget {
  const _ProfileAvatar();

  @override
  Widget build(BuildContext context) {
    return const SizedBox.square(
      dimension: 40,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          CircleAvatar(
            radius: 20,
            backgroundColor: Color(0xFFFFE1C7),
            child: PipMascot(size: 34, animate: false),
          ),
          PositionedDirectional(
            end: -3,
            bottom: -3,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: AppColors.primaryText,
                shape: BoxShape.circle,
                border: Border.fromBorderSide(BorderSide(color: AppColors.surface, width: 2)),
              ),
              child: Padding(
                padding: EdgeInsets.all(3),
                child: Icon(Icons.lock_rounded, size: 11, color: Colors.white),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _WorldPath extends StatelessWidget {
  const _WorldPath({required this.content, required this.overview});

  final LearningContent content;
  final OverviewState overview;

  @override
  Widget build(BuildContext context) {
    final worlds = content.worlds;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    return LayoutBuilder(
      builder: (context, box) {
        // Zig-zag from the bottom; mirrored for right-to-left languages.
        // Nodes are spread over the room left after their own height, so the
        // lowest label never slides under the "Up next" card on short screens
        // (Nastaliq labels are the tallest).
        const nodeExtent = 210.0; // current-world disc + gap + two-line label
        const floatRoom = 8.0; // the gentle bob animation
        final span = math.max(0.0, box.maxHeight - nodeExtent - 2 * floatRoom);
        Offset position(int i) {
          final t = worlds.length == 1 ? .5 : i / (worlds.length - 1);
          final leftSide = i.isEven != rtl;
          final top = floatRoom + span * (1 - t);
          return Offset(box.maxWidth * (leftSide ? .27 : .73), top + 80);
        }

        return Stack(
          children: [
            Positioned.fill(
              child: CustomPaint(painter: _PathPainter([for (var i = 0; i < worlds.length; i++) position(i)])),
            ),
            for (var i = 0; i < worlds.length; i++)
              Positioned(
                left: position(i).dx - 75,
                top: position(i).dy - 80,
                width: 150,
                child: _WorldNode(
                  world: worlds[i],
                  completed: overview.completedIn(worlds[i]),
                  isCurrent: overview.upNext?.worldId == worlds[i].id,
                  floatPhase: i * .7,
                ),
              ),
          ],
        );
      },
    );
  }
}

class _PathPainter extends CustomPainter {
  _PathPainter(this.points);

  final List<Offset> points;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.length < 2) return;
    final path = Path()..moveTo(points.first.dx, points.first.dy);
    for (var i = 1; i < points.length; i++) {
      final a = points[i - 1];
      final b = points[i];
      final midY = (a.dy + b.dy) / 2;
      path.cubicTo(a.dx, midY, b.dx, midY, b.dx, b.dy);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = Colors.white.withValues(alpha: .55)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 16
        ..strokeCap = StrokeCap.round,
    );
    final dot = Paint()..color = Colors.white;
    for (final metric in path.computeMetrics()) {
      for (var d = 0.0; d < metric.length; d += 16) {
        final tangent = metric.getTangentForOffset(d);
        if (tangent != null) canvas.drawCircle(tangent.position, 2.5, dot);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _PathPainter old) => old.points != points;
}

class _WorldNode extends StatefulWidget {
  const _WorldNode({required this.world, required this.completed, required this.isCurrent, required this.floatPhase});

  final LearningWorld world;
  final int completed;
  final bool isCurrent;
  final double floatPhase;

  @override
  State<_WorldNode> createState() => _WorldNodeState();
}

class _WorldNodeState extends State<_WorldNode> with SingleTickerProviderStateMixin {
  late final AnimationController _float = AnimationController(vsync: this, duration: const Duration(seconds: 4));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    context.reduceMotion ? _float.stop() : _float.repeat();
  }

  @override
  void dispose() {
    _float.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final locale = Localizations.localeOf(context);
    final style = WorldStyle.of(widget.world.id);
    final name = WorldStyle.name(l10n, widget.world.id);
    final open = widget.world.published;
    final total = widget.world.activityIds.length;
    final status = open
        ? l10n.doneCount(localizeDigits(widget.completed, locale), localizeDigits(total, locale))
        : l10n.comingSoon;
    final size = widget.isCurrent ? 124.0 : 108.0;

    final disc = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: style.color,
        shape: BoxShape.circle,
        border: widget.isCurrent ? Border.all(color: Colors.white, width: 5) : null,
        boxShadow: [BoxShadow(color: style.shade, offset: const Offset(0, 9))],
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Icon(style.icon, size: size * .52, color: Colors.white.withValues(alpha: .95)),
          if (!open)
            const PositionedDirectional(
              top: 0,
              end: 0,
              child: CircleAvatar(
                radius: 17,
                backgroundColor: AppColors.ink,
                child: Icon(Icons.lock_rounded, size: 17, color: Colors.white),
              ),
            ),
        ],
      ),
    );

    return AnimatedBuilder(
      animation: _float,
      builder: (context, child) => Transform.translate(
        offset: Offset(0, -6 * math.sin((_float.value + widget.floatPhase) * 2 * math.pi)),
        child: child,
      ),
      child: Semantics(
        button: open,
        label: '$name, $status',
        excludeSemantics: true,
        child: GestureDetector(
          onTap: open ? () => context.go(Routes.world(widget.world.id)) : null,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              disc,
              const SizedBox(height: AppSpacing.s3),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s3, vertical: AppSpacing.s1),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                  boxShadow: const [BoxShadow(color: Color(0xFFA9C7E6), offset: Offset(0, 3))],
                ),
                child: Column(
                  children: [
                    Text(name, style: context.text.titleLarge!.copyWith(fontSize: 15), textAlign: TextAlign.center),
                    Text(status, style: context.text.labelSmall!.copyWith(color: AppColors.ink3, letterSpacing: 0)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _UpNextCard extends StatelessWidget {
  const _UpNextCard({required this.activity});

  final Activity activity;

  @override
  Widget build(BuildContext context) {
    final style = WorldStyle.of(activity.worldId);
    return ClayPressable(
      color: AppColors.surface,
      shade: const Color(0xFFA9C7E6),
      radius: AppRadius.xl,
      depth: AppClay.lg - 1,
      height: 88,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s3),
      onTap: () => context.push(Routes.activity(activity.id)),
      semanticLabel: '${context.l10n.play}: ${activity.title}',
      child: Row(
        children: [
          Container(
            width: 60,
            height: 60,
            decoration: BoxDecoration(
              color: style.color.withValues(alpha: .2),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Icon(style.icon, color: style.shade, size: 32),
          ),
          const SizedBox(width: AppSpacing.s3),
          Expanded(child: Text(activity.title, style: context.text.titleLarge, maxLines: 2)),
          const CircleAvatar(
            radius: 28,
            backgroundColor: AppColors.primary,
            child: Icon(Icons.play_arrow_rounded, color: Colors.white, size: 32),
          ),
        ],
      ),
    );
  }
}

/// The mini-games, above "Up next".
class _GamesRow extends StatelessWidget {
  const _GamesRow();

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final games = [
      _GameButton(
        title: l10n.gameBubblePop,
        route: Routes.bubblePop,
        art: const SizedBox(
          width: 44,
          height: 40,
          child: Stack(
            children: [
              Positioned(left: 0, top: 6, child: _MiniBubble(size: 30, color: Color(0xFF6FA2FF))),
              Positioned(right: 0, top: 0, child: _MiniBubble(size: 20, color: Color(0xFFFF9CC2))),
              Positioned(right: 6, bottom: 0, child: _MiniBubble(size: 16, color: Color(0xFF5CC47C))),
            ],
          ),
        ),
      ),
      _GameButton(title: l10n.gameSwipeSort, route: Routes.swipeSort, art: const _MiniCards()),
      _GameButton(title: l10n.gameFeedPip, route: Routes.feedPip, art: const _MiniEmoji('🍎')),
      _GameButton(title: l10n.gameWordTrain, route: Routes.wordTrain, art: const _MiniEmoji('🚂')),
    ];
    // More games than fit side by side: the row scrolls, and the next tile
    // peeks in at the edge so a child sees there is more.
    return LayoutBuilder(
      builder: (context, box) {
        // Three tiles and a strip of the fourth, whatever the phone's width:
        // the row runs on to the screen edge, past the page padding.
        const peek = 40.0;
        final tile = math.min(118.0, (box.maxWidth + AppSpacing.s4 - 2 * AppSpacing.s3 - peek) / 3);
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          clipBehavior: Clip.none,
          child: Row(
            children: [
              for (var i = 0; i < games.length; i++) ...[
                if (i > 0) const SizedBox(width: AppSpacing.s3),
                SizedBox(width: tile, child: games[i]),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _MiniEmoji extends StatelessWidget {
  const _MiniEmoji(this.emoji);

  final String emoji;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 44,
    height: 40,
    child: Center(
      child: Text(emoji, textScaler: TextScaler.noScaling, style: const TextStyle(fontSize: 30, height: 1)),
    ),
  );
}

/// Opens a mini-game.
class _GameButton extends StatelessWidget {
  const _GameButton({required this.title, required this.route, required this.art});

  final String title;
  final String route;
  final Widget art;

  @override
  Widget build(BuildContext context) {
    return ClayPressable(
      color: AppColors.surface,
      shade: const Color(0xFFA9C7E6),
      radius: AppRadius.xl,
      depth: AppClay.md,
      height: 80,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s2),
      onTap: () => context.push(route),
      semanticLabel: '${context.l10n.play}: $title',
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          art,
          const SizedBox(height: 4),
          Text(
            title,
            style: context.typo.tile(15).copyWith(color: AppColors.ink),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

/// Two tilted cards with a tick and a cross: the Swipe Sort icon.
class _MiniCards extends StatelessWidget {
  const _MiniCards();

  @override
  Widget build(BuildContext context) {
    Widget card(Color color, IconData icon, double angle) => Transform.rotate(
      angle: angle,
      child: Container(
        width: 24,
        height: 32,
        decoration: BoxDecoration(
          color: color.withValues(alpha: .18),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: color, width: 2.5),
        ),
        child: Icon(icon, size: 16, color: color),
      ),
    );
    return SizedBox(
      width: 44,
      height: 40,
      child: Stack(
        children: [
          Positioned(left: 0, top: 4, child: card(AppColors.mascot, Icons.close_rounded, -.2)),
          Positioned(right: 0, top: 2, child: card(AppColors.success, Icons.check_rounded, .2)),
        ],
      ),
    );
  }
}

class _MiniBubble extends StatelessWidget {
  const _MiniBubble({required this.size, required this.color});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: color.withValues(alpha: .35),
        border: Border.all(color: color, width: 2.5),
      ),
      alignment: const Alignment(-.35, -.4),
      child: Container(
        width: size * .28,
        height: size * .2,
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(size)),
      ),
    );
  }
}

/// Placeholder shown while lesson content loads (canvas screen 33).
class _MapSkeleton extends StatefulWidget {
  const _MapSkeleton();

  @override
  State<_MapSkeleton> createState() => _MapSkeletonState();
}

class _MapSkeletonState extends State<_MapSkeleton> with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
    lowerBound: .45,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    context.reduceMotion ? _pulse.value = .7 : _pulse.repeat(reverse: true);
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: context.l10n.loadingBackpack,
      child: FadeTransition(
        opacity: _pulse,
        child: LayoutBuilder(
          builder: (context, box) => Stack(
            children: [
              for (var i = 0; i < 4; i++)
                Positioned(
                  left: box.maxWidth * (i.isEven ? .27 : .73) - 56,
                  top: box.maxHeight * (.82 - i / 3 * .68) - 70,
                  child: Column(
                    children: [
                      Container(
                        width: 112,
                        height: 112,
                        decoration: const BoxDecoration(color: Color(0xFFD9ECFB), shape: BoxShape.circle),
                      ),
                      const SizedBox(height: AppSpacing.s2),
                      Container(
                        width: 90,
                        height: 18,
                        decoration: BoxDecoration(
                          color: const Color(0xFFD9ECFB),
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
