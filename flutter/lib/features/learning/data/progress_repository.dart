import 'package:drift/drift.dart';
import 'package:equatable/equatable.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/app_database.dart';
import '../domain/learning_rules.dart';

class SkillSummary extends Equatable {
  const SkillSummary({required this.skill, required this.attempts, required this.averageScore});

  final String skill;
  final int attempts;
  final int averageScore;

  @override
  List<Object?> get props => [skill, attempts, averageScore];
}

class ProgressSummary extends Equatable {
  const ProgressSummary({
    required this.totalStars,
    required this.activitiesCompleted,
    required this.completedActivityIds,
    required this.skills,
  });

  static const empty = ProgressSummary(totalStars: 0, activitiesCompleted: 0, completedActivityIds: {}, skills: []);

  final int totalStars;
  final int activitiesCompleted;
  final Set<String> completedActivityIds;
  final List<SkillSummary> skills;

  bool get isEmpty => activitiesCompleted == 0;

  /// Best stars are what the child sees; replays never lower the count.
  @override
  List<Object?> get props => [totalStars, activitiesCompleted, completedActivityIds, skills];
}

/// Stores finished activities on device and aggregates them for the map,
/// rewards and the parent dashboard.
class ProgressRepository {
  ProgressRepository(this._db, {DateTime Function()? clock}) : _clock = clock ?? DateTime.now;

  final AppDatabase _db;
  static const _uuid = Uuid();
  final DateTime Function() _clock;

  Future<void> recordAttempt({required String profileId, required ActivityResult result}) async {
    await _db
        .into(_db.activityAttempts)
        .insert(
          ActivityAttemptsCompanion.insert(
            clientAttemptId: _uuid.v4(),
            profileId: profileId,
            activityId: result.activityId,
            worldId: result.worldId,
            skill: result.skill,
            correctCount: result.correctFirstTry,
            totalCount: result.total,
            hintsUsed: Value(result.hintsUsed),
            stars: result.stars,
            completedAt: _clock().toUtc(),
          ),
        );
  }

  Stream<ProgressSummary> watchSummary() => _db.select(_db.activityAttempts).watch().map(_summarise);

  Future<ProgressSummary> summary() async => _summarise(await _db.select(_db.activityAttempts).get());

  Future<List<AttemptRow>> unsyncedAttempts({int limit = 200}) =>
      (_db.select(_db.activityAttempts)
            ..where((t) => t.synced.equals(false))
            ..orderBy([(t) => OrderingTerm.asc(t.completedAt)])
            ..limit(limit))
          .get();

  Future<void> markSynced(Iterable<String> clientAttemptIds) async {
    final ids = clientAttemptIds.toList();
    if (ids.isEmpty) return;
    await (_db.update(
      _db.activityAttempts,
    )..where((t) => t.clientAttemptId.isIn(ids))).write(const ActivityAttemptsCompanion(synced: Value(true)));
  }

  ProgressSummary _summarise(List<AttemptRow> rows) {
    if (rows.isEmpty) return ProgressSummary.empty;
    final bestStars = <String, int>{};
    final bySkill = <String, List<int>>{};
    for (final r in rows) {
      bestStars.update(r.activityId, (s) => s > r.stars ? s : r.stars, ifAbsent: () => r.stars);
      bySkill
          .putIfAbsent(r.skill, () => [])
          .add(LearningRules.score(correctFirstTry: r.correctCount, total: r.totalCount));
    }
    final skills =
        bySkill.entries
            .map(
              (e) => SkillSummary(
                skill: e.key,
                attempts: e.value.length,
                averageScore: (e.value.reduce((a, b) => a + b) / e.value.length).round(),
              ),
            )
            .toList()
          ..sort((a, b) => a.skill.compareTo(b.skill));
    return ProgressSummary(
      totalStars: bestStars.values.fold(0, (a, b) => a + b),
      activitiesCompleted: bestStars.length,
      completedActivityIds: bestStars.keys.toSet(),
      skills: skills,
    );
  }
}
