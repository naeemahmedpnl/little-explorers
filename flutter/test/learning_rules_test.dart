import 'package:flutter_test/flutter_test.dart';
import 'package:little_explorers/features/learning/domain/learning_rules.dart';

void main() {
  group('LearningRules.recommend (PRD §4.3 thresholds)', () {
    const cases = {
      0: Recommendation.repeatEasier,
      40: Recommendation.repeatEasier,
      41: Recommendation.morePractice,
      70: Recommendation.morePractice,
      71: Recommendation.continueNormally,
      89: Recommendation.continueNormally,
      90: Recommendation.offerHarder,
      100: Recommendation.offerHarder,
    };
    cases.forEach((score, expected) {
      test('$score% → ${expected.name}', () => expect(LearningRules.recommend(score), expected));
    });
  });

  group('LearningRules.stars', () {
    test('always rewards effort with at least one star', () => expect(LearningRules.stars(0), 1));
    test('2 stars from 71%', () => expect(LearningRules.stars(71), 2));
    test('3 stars from 90%', () => expect(LearningRules.stars(90), 3));
  });

  group('LearningRules.score', () {
    test('rounds to a whole percent', () => expect(LearningRules.score(correctFirstTry: 2, total: 3), 67));
    test('guards against empty activities', () => expect(LearningRules.score(correctFirstTry: 0, total: 0), 0));
  });

  test('ActivityResult derives score, stars and recommendation', () {
    const result = ActivityResult(
      activityId: 'a',
      worldId: 'w',
      skill: 's',
      correctFirstTry: 4,
      total: 5,
      hintsUsed: 1,
    );
    expect(result.score, 80);
    expect(result.stars, 2);
    expect(result.recommendation, Recommendation.continueNormally);
  });
}
