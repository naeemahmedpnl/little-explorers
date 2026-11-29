import 'package:equatable/equatable.dart';

/// What the app suggests after an activity (PRD §4.3).
enum Recommendation {
  /// 0–40 %: repeat with simpler visual guidance.
  repeatEasier,

  /// 41–70 %: another practice activity at the same level.
  morePractice,

  /// 71–89 %: continue normal progression.
  continueNormally,

  /// 90–100 %: offer a slightly harder activity.
  offerHarder,
}

/// Deterministic learning rules. Thresholds are the PRD's initial assumptions
/// and should be recalibrated after educational testing.
abstract final class LearningRules {
  static Recommendation recommend(int scorePercent) {
    assert(scorePercent >= 0 && scorePercent <= 100, 'score must be 0–100');
    if (scorePercent <= 40) return Recommendation.repeatEasier;
    if (scorePercent <= 70) return Recommendation.morePractice;
    if (scorePercent <= 89) return Recommendation.continueNormally;
    return Recommendation.offerHarder;
  }

  /// Every finished activity earns at least one star (effort is rewarded).
  static int stars(int scorePercent) {
    if (scorePercent >= 90) return 3;
    if (scorePercent >= 71) return 2;
    return 1;
  }

  /// Share of questions answered correctly on the first try, 0–100.
  static int score({required int correctFirstTry, required int total}) {
    if (total <= 0) return 0;
    return ((correctFirstTry / total) * 100).round().clamp(0, 100);
  }
}

class ActivityResult extends Equatable {
  const ActivityResult({
    required this.activityId,
    required this.worldId,
    required this.skill,
    required this.correctFirstTry,
    required this.total,
    required this.hintsUsed,
  });

  final String activityId;
  final String worldId;
  final String skill;
  final int correctFirstTry;
  final int total;
  final int hintsUsed;

  int get score => LearningRules.score(correctFirstTry: correctFirstTry, total: total);
  int get stars => LearningRules.stars(score);
  Recommendation get recommendation => LearningRules.recommend(score);

  @override
  List<Object?> get props => [activityId, worldId, skill, correctFirstTry, total, hintsUsed];
}
