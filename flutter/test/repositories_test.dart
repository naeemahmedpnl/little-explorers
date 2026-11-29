import 'package:flutter_test/flutter_test.dart';
import 'package:little_explorers/core/database/app_database.dart';
import 'package:little_explorers/features/learning/data/progress_repository.dart';
import 'package:little_explorers/features/learning/domain/learning_rules.dart';
import 'package:little_explorers/features/profile/data/profile_repository.dart';
import 'package:little_explorers/features/profile/domain/profile.dart';

import 'helpers.dart';

void main() {
  late AppDatabase db;
  late ProfileRepository profiles;
  late ProgressRepository progress;

  setUp(() {
    db = memoryDatabase();
    profiles = ProfileRepository(db);
    progress = ProgressRepository(db);
  });

  tearDown(() => db.close());

  ActivityResult result(String id, int correct, {String skill = 'counting'}) => ActivityResult(
    activityId: id,
    worldId: 'number_city',
    skill: skill,
    correctFirstTry: correct,
    total: 5,
    hintsUsed: 5 - correct,
  );

  group('ProfileRepository', () {
    test('stores no empty nickname', () async {
      final p = await profiles.createProfile(ageBand: AgeBand.fourToFive, language: AppLanguage.urPK, nickname: '  ');
      expect(p.nickname, isNull);
      expect(await profiles.currentProfile(), p);
    });

    test('settings default to privacy-preserving values', () async {
      final s = await profiles.settings();
      expect(s.cloudBackup, isFalse);
      expect(s.voiceOn, isTrue);
    });

    test('deleting learning data removes profile and attempts and turns backup off', () async {
      final p = await profiles.createProfile(ageBand: AgeBand.fiveToSix, language: AppLanguage.enUS);
      await profiles.saveSettings(const AppSettings(cloudBackup: true));
      await progress.recordAttempt(profileId: p.id, result: result('a', 5));

      await profiles.deleteAllLearningData();

      expect(await profiles.currentProfile(), isNull);
      expect((await progress.summary()).isEmpty, isTrue);
      expect((await profiles.settings()).cloudBackup, isFalse);
    });
  });

  group('ProgressRepository', () {
    test('summary keeps best stars per activity and averages skills', () async {
      final p = await profiles.createProfile(ageBand: AgeBand.fiveToSix, language: AppLanguage.enUS);
      await progress.recordAttempt(profileId: p.id, result: result('count', 2)); // 40% → 1 star
      await progress.recordAttempt(profileId: p.id, result: result('count', 5)); // 100% → 3 stars
      await progress.recordAttempt(
        profileId: p.id,
        result: result('add', 4, skill: 'addition'),
      ); // 80% → 2

      final s = await progress.summary();
      expect(s.activitiesCompleted, 2);
      expect(s.totalStars, 5);
      expect(s.skills.firstWhere((k) => k.skill == 'counting').averageScore, 70);
    });

    test('markSynced removes attempts from the upload queue', () async {
      final p = await profiles.createProfile(ageBand: AgeBand.fiveToSix, language: AppLanguage.enUS);
      await progress.recordAttempt(profileId: p.id, result: result('count', 3));
      final pending = await progress.unsyncedAttempts();
      await progress.markSynced(pending.map((a) => a.clientAttemptId));
      expect(await progress.unsyncedAttempts(), isEmpty);
    });
  });
}
