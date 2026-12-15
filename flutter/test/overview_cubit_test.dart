import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:little_explorers/features/learning/bloc/overview_cubit.dart';
import 'package:little_explorers/features/learning/data/content_repository.dart';
import 'package:little_explorers/features/learning/data/progress_repository.dart';
import 'package:little_explorers/features/learning/domain/learning_content.dart';
import 'package:little_explorers/features/learning/domain/learning_rules.dart';
import 'package:little_explorers/features/profile/data/profile_repository.dart';
import 'package:little_explorers/features/profile/domain/profile.dart';

import 'helpers.dart';

/// Content that arrives only when the test says so, like a pack read from disk.
class SlowContentRepository extends ContentRepository {
  final pending = <String, Completer<LearningContent>>{};

  @override
  Future<LearningContent> load(String localeTag) => (pending[localeTag] = Completer()).future;
}

void main() {
  test('progress that arrives while content loads is kept', () async {
    final db = memoryDatabase();
    addTearDown(db.close);
    final profile = await ProfileRepository(db).createProfile(ageBand: AgeBand.fiveToSix, language: AppLanguage.enUS);
    final progress = ProgressRepository(db);
    await progress.recordAttempt(
      profileId: profile.id,
      result: const ActivityResult(
        activityId: 'alphabet_letters_001',
        worldId: 'alphabet_forest',
        skill: 'letter_recognition',
        correctFirstTry: 5,
        total: 5,
        hintsUsed: 0,
      ),
    );
    final content = SlowContentRepository();
    final cubit = OverviewCubit(content: content, progress: progress);
    addTearDown(cubit.close);

    final loading = cubit.load('en-US');
    await pumpEventQueue();
    expect(cubit.state.progress.activitiesCompleted, 1, reason: 'progress streamed in before content');

    content.pending['en-US']!.complete(testContent);
    await loading;
    expect(cubit.state.content, testContent);
    expect(cubit.state.progress.activitiesCompleted, 1);
  });

  test('a slower load for an old language does not overwrite the new one', () async {
    final db = memoryDatabase();
    addTearDown(db.close);
    final content = SlowContentRepository();
    final cubit = OverviewCubit(content: content, progress: ProgressRepository(db));
    addTearDown(cubit.close);

    final first = cubit.load('en-US');
    await pumpEventQueue();
    final second = cubit.load('de-DE');
    await pumpEventQueue();
    const german = LearningContent(localeTag: 'de-DE', worlds: [], activities: {});
    content.pending['de-DE']!.complete(german);
    await second;
    content.pending['en-US']!.complete(testContent);
    await first;
    expect(cubit.state.content, german);
  });

  test('a module card opens the first unfinished activity, then starts over', () {
    const module = LearningModule(id: 'm', title: 'M', subtitle: 's', activityIds: ['a1', 'a2', 'a3']);
    OverviewState done(Set<String> ids) => OverviewState(
      progress: ProgressSummary(totalStars: 0, activitiesCompleted: ids.length, completedActivityIds: ids, skills: []),
    );

    expect(done({}).nextIn(module), 'a1');
    expect(done({'a1'}).nextIn(module), 'a2');
    expect(done({'a1', 'a3'}).nextIn(module), 'a2');
    expect(done({'a1', 'a2', 'a3'}).nextIn(module), 'a1');
  });

  test('steps open one at a time, and the next module once this one is done', () {
    const m1 = LearningModule(id: 'm1', title: 'M1', subtitle: 's', activityIds: ['a1', 'a2', 'a3']);
    const m2 = LearningModule(id: 'm2', title: 'M2', subtitle: 's', activityIds: ['b1', 'b2']);
    const world = LearningWorld(id: 'w', published: true, modules: [m1, m2]);
    OverviewState done(Set<String> ids) => OverviewState(
      progress: ProgressSummary(totalStars: 0, activitiesCompleted: ids.length, completedActivityIds: ids, skills: []),
    );
    List<bool> steps(OverviewState s, LearningModule m) => [
      for (var i = 0; i < m.activityIds.length; i++) s.isStepUnlocked(m, i),
    ];

    expect(steps(done({}), m1), [true, false, false]);
    expect(steps(done({'a1'}), m1), [true, true, false]);
    expect(steps(done({'a1', 'a2'}), m1), [true, true, true]);

    expect(done({}).isModuleUnlocked(world, 0), isTrue);
    expect(done({'a1', 'a2'}).isModuleUnlocked(world, 1), isFalse, reason: 'M1 is not finished');
    expect(done({'a1', 'a2', 'a3'}).isModuleUnlocked(world, 1), isTrue);
    expect(done({'a1', 'b1'}).isModuleUnlocked(world, 1), isTrue, reason: 'progress already made stays open');
  });
}
