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

  /// A module opens once the previous module in its world has been completed.
  bool isModuleUnlocked(LearningWorld world, int moduleIndex) {
    if (moduleIndex == 0) return true;
    final previous = world.modules[moduleIndex - 1];
    return previous.activityIds.any(progress.completedActivityIds.contains);
  }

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

  Future<void> load(String localeTag) async {
    await _sub?.cancel();
    _sub = _progress.watchSummary().listen((p) => emit(state.copyWith(progress: p)));
    try {
      emit(state.copyWith(content: await _content.load(localeTag), error: false));
    } on Object {
      emit(state.copyWith(error: true));
    }
  }

  @override
  Future<void> close() async {
    await _sub?.cancel();
    return super.close();
  }
}
