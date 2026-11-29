import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../data/content_repository.dart';
import '../data/progress_repository.dart';
import '../domain/learning_content.dart';
import '../domain/learning_rules.dart';

sealed class ActivityEvent extends Equatable {
  const ActivityEvent();

  @override
  List<Object?> get props => [];
}

class ActivityStarted extends ActivityEvent {
  const ActivityStarted(this.activityId);

  final String activityId;

  @override
  List<Object?> get props => [activityId];
}

class AnswerTapped extends ActivityEvent {
  const AnswerTapped(this.option);

  final String option;

  @override
  List<Object?> get props => [option];
}

class HintDismissed extends ActivityEvent {
  const HintDismissed();
}

class NextQuestionRequested extends ActivityEvent {
  const NextQuestionRequested();
}

enum ActivityStatus { loading, playing, finished, failure }

class ActivityState extends Equatable {
  const ActivityState({
    this.status = ActivityStatus.loading,
    this.activity,
    this.index = 0,
    this.wrong = const {},
    this.solved = false,
    this.showHint = false,
    this.correctFirstTry = 0,
    this.hintsUsed = 0,
    this.result,
  });

  final ActivityStatus status;
  final Activity? activity;
  final int index;

  /// Options already tried and wrong for the current question.
  final Set<String> wrong;
  final bool solved;
  final bool showHint;
  final int correctFirstTry;
  final int hintsUsed;
  final ActivityResult? result;

  Question? get question => activity?.questions[index];
  bool get isLastQuestion => activity != null && index == activity!.questions.length - 1;

  ActivityState copyWith({
    ActivityStatus? status,
    Activity? activity,
    int? index,
    Set<String>? wrong,
    bool? solved,
    bool? showHint,
    int? correctFirstTry,
    int? hintsUsed,
    ActivityResult? result,
  }) => ActivityState(
    status: status ?? this.status,
    activity: activity ?? this.activity,
    index: index ?? this.index,
    wrong: wrong ?? this.wrong,
    solved: solved ?? this.solved,
    showHint: showHint ?? this.showHint,
    correctFirstTry: correctFirstTry ?? this.correctFirstTry,
    hintsUsed: hintsUsed ?? this.hintsUsed,
    result: result ?? this.result,
  );

  @override
  List<Object?> get props => [status, activity, index, wrong, solved, showHint, correctFirstTry, hintsUsed, result];
}

/// Plays any [Activity]: one question at a time, the child keeps trying until
/// correct, and only first-try answers count towards the score.
class ActivityBloc extends Bloc<ActivityEvent, ActivityState> {
  ActivityBloc({
    required this._content,
    required this._progress,
    required this._localeTag,
    required this._profileId,
  }) : super(const ActivityState()) {
    on<ActivityStarted>(_onStarted);
    on<AnswerTapped>(_onAnswer);
    on<HintDismissed>((event, emit) => emit(state.copyWith(showHint: false)));
    on<NextQuestionRequested>(_onNext);
  }

  final ContentRepository _content;
  final ProgressRepository _progress;
  final String _localeTag;
  final String _profileId;

  Future<void> _onStarted(ActivityStarted event, Emitter<ActivityState> emit) async {
    try {
      final content = await _content.load(_localeTag);
      final activity = content.activities[event.activityId];
      if (activity == null) {
        emit(const ActivityState(status: ActivityStatus.failure));
        return;
      }
      emit(ActivityState(status: ActivityStatus.playing, activity: activity));
    } on Object {
      emit(const ActivityState(status: ActivityStatus.failure));
    }
  }

  void _onAnswer(AnswerTapped event, Emitter<ActivityState> emit) {
    final question = state.question;
    if (state.status != ActivityStatus.playing || question == null || state.solved) return;
    if (state.wrong.contains(event.option)) return;

    if (question.isCorrect(event.option)) {
      emit(
        state.copyWith(
          solved: true,
          showHint: false,
          correctFirstTry: state.wrong.isEmpty ? state.correctFirstTry + 1 : state.correctFirstTry,
        ),
      );
    } else {
      emit(state.copyWith(wrong: {...state.wrong, event.option}, showHint: true, hintsUsed: state.hintsUsed + 1));
    }
  }

  Future<void> _onNext(NextQuestionRequested event, Emitter<ActivityState> emit) async {
    final activity = state.activity;
    if (activity == null || !state.solved) return;
    if (!state.isLastQuestion) {
      emit(state.copyWith(index: state.index + 1, wrong: const {}, solved: false, showHint: false));
      return;
    }
    final result = ActivityResult(
      activityId: activity.id,
      worldId: activity.worldId,
      skill: activity.skill,
      correctFirstTry: state.correctFirstTry,
      total: activity.questions.length,
      hintsUsed: state.hintsUsed,
    );
    await _progress.recordAttempt(profileId: _profileId, result: result);
    emit(state.copyWith(status: ActivityStatus.finished, result: result));
  }
}
