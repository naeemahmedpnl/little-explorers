import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_explorers/core/database/app_database.dart';
import 'package:little_explorers/features/learning/bloc/activity_bloc.dart';
import 'package:little_explorers/features/learning/data/progress_repository.dart';
import 'package:little_explorers/features/profile/data/profile_repository.dart';
import 'package:little_explorers/features/profile/domain/profile.dart';

import 'helpers.dart';

void main() {
  late AppDatabase db;
  late ProgressRepository progress;
  late String profileId;

  setUp(() async {
    db = memoryDatabase();
    progress = ProgressRepository(db);
    final profile = await ProfileRepository(db).createProfile(ageBand: AgeBand.fiveToSix, language: AppLanguage.enUS);
    profileId = profile.id;
  });

  tearDown(() => db.close());

  ActivityBloc build() => ActivityBloc(
    content: FakeContentRepository(testContent),
    progress: progress,
    localeTag: 'en-US',
    profileId: profileId,
  );

  blocTest<ActivityBloc, ActivityState>(
    'loads the activity and starts at the first question',
    build: build,
    act: (b) => b.add(const ActivityStarted('alphabet_letters_001')),
    verify: (b) {
      expect(b.state.status, ActivityStatus.playing);
      expect(b.state.question!.prompt, 'Find B');
    },
  );

  blocTest<ActivityBloc, ActivityState>(
    'unknown activity id fails gracefully',
    build: build,
    act: (b) => b.add(const ActivityStarted('nope')),
    verify: (b) => expect(b.state.status, ActivityStatus.failure),
  );

  blocTest<ActivityBloc, ActivityState>(
    'a wrong answer shows a hint; only first-try answers score',
    build: build,
    act: (b) async {
      b.add(const ActivityStarted('alphabet_letters_001'));
      await Future<void>.delayed(Duration.zero);
      b
        ..add(const AnswerTapped('D')) // wrong
        ..add(const AnswerTapped('D')) // same wrong option again: ignored
        ..add(const AnswerTapped('B')); // right, but not first try
    },
    verify: (b) {
      expect(b.state.wrong, {'D'});
      expect(b.state.hintsUsed, 1);
      expect(b.state.solved, isTrue);
      expect(b.state.showHint, isFalse);
      expect(b.state.correctFirstTry, 0);
    },
  );

  test('finishing records the attempt with stars and recommendation', () async {
    final bloc = build()..add(const ActivityStarted('alphabet_letters_001'));
    await Future<void>.delayed(Duration.zero);
    bloc
      ..add(const AnswerTapped('B'))
      ..add(const NextQuestionRequested())
      ..add(const AnswerTapped('H'))
      ..add(const AnswerTapped('A'))
      ..add(const NextQuestionRequested());
    await expectLater(bloc.stream, emitsThrough(predicate<ActivityState>((s) => s.status == ActivityStatus.finished)));

    final result = bloc.state.result!;
    expect(result.correctFirstTry, 1);
    expect(result.total, 2);
    expect(result.score, 50);
    expect(result.stars, 1);

    final summary = await progress.summary();
    expect(summary.activitiesCompleted, 1);
    expect(summary.totalStars, 1);
    expect((await progress.unsyncedAttempts()).single.hintsUsed, 1);
    await bloc.close();
  });
}
