import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../features/games/bubble_pop/bubble_pop_page.dart';
import '../../features/games/feed_pip/feed_pip_page.dart';
import '../../features/games/swipe_sort/swipe_sort_page.dart';
import '../../features/games/word_train/word_train_page.dart';
import '../../features/learning/data/content_repository.dart';
import '../../features/learning/domain/learning_rules.dart';
import '../../features/learning/presentation/activity_page.dart';
import '../../features/learning/presentation/completion_page.dart';
import '../../features/learning/presentation/map_page.dart';
import '../../features/learning/presentation/rewards_page.dart';
import '../../features/learning/presentation/world_page.dart';
import '../../features/offline/content_packs.dart';
import '../../features/offline/offline_cubit.dart';
import '../../features/offline/offline_page.dart';
import '../../features/onboarding/onboarding_pages.dart';
import '../../features/parent_area/parent_pages.dart';
import '../../features/parent_area/sign_in_page.dart';
import '../../features/parent_gate/parent_gate_page.dart';
import '../session/app_session_cubit.dart';
import 'routes.dart';

/// Builds the app router.
///
/// Guards:
///  * no child profile yet → onboarding only;
///  * parent-only routes require a recently solved parent gate.
GoRouter buildRouter(AppSessionCubit session) {
  const onboarding = {Routes.splash, Routes.welcome, '/gate', Routes.setup};

  return GoRouter(
    initialLocation: Routes.splash,
    refreshListenable: _StreamListenable(session.stream),
    redirect: (context, state) {
      final location = state.matchedLocation;
      final s = session.state;
      if (s.status == SessionStatus.loading) return location == Routes.splash ? null : Routes.splash;
      if (!s.hasProfile && !onboarding.contains(location)) return Routes.welcome;
      if (Routes.isParentOnly(location) && !session.isParentUnlocked) return Routes.gate(next: state.uri.toString());
      return null;
    },
    routes: [
      GoRoute(path: Routes.splash, builder: (_, _) => const SplashPage()),
      GoRoute(path: Routes.welcome, builder: (_, _) => const WelcomePage()),
      GoRoute(
        path: '/gate',
        builder: (_, state) => ParentGatePage(next: _safeNext(state.uri.queryParameters['next'])),
      ),
      GoRoute(path: Routes.setup, builder: (_, _) => const SetupPage()),
      GoRoute(
        path: Routes.map,
        builder: (_, _) => const MapPage(),
        routes: [
          GoRoute(
            path: 'world/:id',
            builder: (_, state) => WorldPage(worldId: state.pathParameters['id']!),
          ),
        ],
      ),
      GoRoute(
        path: '/activity/:id',
        builder: (_, state) => ActivityPage(activityId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: Routes.complete,
        redirect: (_, state) => state.extra is ActivityResult ? null : Routes.map,
        builder: (_, state) => CompletionPage(result: state.extra! as ActivityResult),
      ),
      GoRoute(path: Routes.rewards, builder: (_, _) => const RewardsPage()),
      GoRoute(path: Routes.bubblePop, builder: (_, _) => const BubblePopPage()),
      GoRoute(path: Routes.swipeSort, builder: (_, _) => const SwipeSortPage()),
      GoRoute(path: Routes.feedPip, builder: (_, _) => const FeedPipPage()),
      GoRoute(path: Routes.wordTrain, builder: (_, _) => const WordTrainPage()),
      GoRoute(
        path: Routes.parent,
        builder: (_, _) => const ParentDashboardPage(),
        routes: [
          GoRoute(
            path: 'settings',
            builder: (_, state) => ParentSettingsPage(backToMap: state.uri.queryParameters['back'] == 'map'),
          ),
          GoRoute(path: 'privacy', builder: (_, _) => const PrivacyPage()),
          GoRoute(path: 'sign-in', builder: (_, _) => const ParentSignInPage()),
          GoRoute(
            path: 'offline',
            builder: (context, _) => BlocProvider(
              create: (context) => OfflineCubit(
                catalog: context.read<PackCatalog>(),
                downloader: context.read<PackDownloader>(),
                store: context.read<PackStore>(),
                content: context.read<ContentRepository>(),
              )..load(),
              child: const OfflinePage(),
            ),
          ),
        ],
      ),
    ],
  );
}

/// Only allow in-app destinations after the gate (no open redirects).
String _safeNext(String? next) =>
    next != null && next.startsWith('/') && !next.startsWith('//') && !next.startsWith('/gate') ? next : Routes.parent;

class _StreamListenable extends ChangeNotifier {
  _StreamListenable(Stream<Object?> stream) {
    _sub = stream.listen((_) => notifyListeners());
  }

  late final StreamSubscription<Object?> _sub;

  @override
  void dispose() {
    _sub.cancel();
    super.dispose();
  }
}
