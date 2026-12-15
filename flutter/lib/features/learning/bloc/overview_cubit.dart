import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../data/content_repository.dart';
import '../data/progress_repository.dart';
import '../domain/learning_content.dart';

class OverviewState extends Equatable {
  const OverviewState({this.content, this.progress = ProgressSummary.empty, this.error = false});

  final LearningContent? content;
  final ProgressSummary progress;
  final bool error;

  bool get isLoading => content == null && !error;

  int completedIn(LearningWorld world) => world.activityIds.where(progress.completedActivityIds.contains).length;

  bool isDone(String activityId) => progress.completedActivityIds.contains(activityId);

  /// A module opens once every step of the module before it is done. One the
  /// child has already played in stays open, so no progress is ever hidden.
  bool isModuleUnlocked(LearningWorld world, int moduleIndex) {
    if (moduleIndex == 0) return true;
    if (world.modules[moduleIndex].activityIds.any(isDone)) return true;
    return world.modules[moduleIndex - 1].activityIds.every(isDone);
  }

  /// Steps open one at a time: a step opens once the step before it is done.
  /// A finished step stays open, to play again.
  bool isStepUnlocked(LearningModule module, int stepIndex) =>
      stepIndex == 0 || isDone(module.activityIds[stepIndex]) || isDone(module.activityIds[stepIndex - 1]);

  /// The activity a module card opens: the first one not finished yet, or
  /// the first one again once the whole module is done.
  String nextIn(LearningModule module) => module.activityIds.firstWhere(
    (id) => !progress.completedActivityIds.contains(id),
    orElse: () => module.activityIds.first,
  );

  /// First activity the child has not finished yet, for the "Up next" card.
  Activity? get upNext {
    final c = content;
    if (c == null) return null;
    for (final world in c.worlds.where((w) => w.published)) {
      for (final id in world.activityIds) {
        if (!progress.completedActivityIds.contains(id)) return c.activities[id];
      }
    }
    return null;
  }

  OverviewState copyWith({LearningContent? content, ProgressSummary? progress, bool? error}) =>
      OverviewState(content: content ?? this.content, progress: progress ?? this.progress, error: error ?? this.error);

  @override
  List<Object?> get props => [content, progress, error];
}

/// Content for the child's language plus live progress, for map/world/rewards.
class OverviewCubit extends Cubit<OverviewState> {
  OverviewCubit({required this._content, required this._progress}) : super(const OverviewState());

  final ContentRepository _content;
  final ProgressRepository _progress;
  StreamSubscription<ProgressSummary>? _sub;
  int _generation = 0;

  Future<void> load(String localeTag) async {
    final generation = ++_generation;
    await _sub?.cancel();
    _sub = _progress.watchSummary().listen(
      (p) => emit(state.copyWith(progress: p)),
      onError: (Object _) {}, // Keep the last known progress; the map still works.
    );
    // Await into a local first: `state.copyWith(content: await …)` would read
    // `state` before the await and drop progress emitted while loading.
    final LearningContent content;
    try {
      content = await _content.load(localeTag);
    } on Object {
      if (generation == _generation && !isClosed) emit(state.copyWith(error: true));
      return;
    }
    // A newer load (language switch) wins over a slower, older one.
    if (generation != _generation || isClosed) return;
    emit(state.copyWith(content: content, error: false));
  }

  @override
  Future<void> close() async {
    await _sub?.cancel();
    return super.close();
  }
}
