import 'dart:math' as math;

/// Food Pip eats. The picture is the same in every language.
enum Food {
  apple('🍎'),
  banana('🍌'),
  strawberry('🍓'),
  carrot('🥕'),
  cookie('🍪');

  const Food(this.emoji);

  final String emoji;
}

/// One ask: "Give Pip 3 apples!" with a tray of six things to choose from.
class FeedTask {
  FeedTask({required this.food, required this.count, required this.tray});

  final Food food;
  final int count;

  /// What is on the tray, left to right. Holds [count] of [food], usually one
  /// more, so the child has to stop at the right number.
  final List<Food> tray;

  /// Tray places already eaten.
  final eaten = <int>{};

  int get fed => eaten.length;
  bool get done => fed >= count;
}

enum FeedOutcome { ate, taskDone, finished, wrong, ignored }

/// A round of Feed Pip: four asks for 2, 3, 4 and 5 of something, in a
/// random order. Wrong food is never eaten; it only costs the
/// right-first-time count.
class FeedPipRound {
  FeedPipRound({required this.random, this.traySize = 6}) {
    final counts = [2, 3, 4, 5]..shuffle(random);
    final foods = [...Food.values]..shuffle(random);
    for (var i = 0; i < counts.length; i++) {
      tasks.add(_task(foods[i % foods.length], counts[i]));
    }
  }

  final math.Random random;
  final int traySize;

  final List<FeedTask> tasks = [];
  int index = 0;
  int mistakes = 0;

  FeedTask get task => tasks[math.min(index, tasks.length - 1)];
  bool get finished => index >= tasks.length;

  /// Every piece of food asked for in the round.
  int get total => tasks.fold(0, (sum, t) => sum + t.count);
  int get fed => tasks.fold(0, (sum, t) => sum + t.fed);
  int get correctFirstTry => math.max(0, total - mistakes);

  /// The child gives Pip what is at tray place [slot].
  FeedOutcome give(int slot) {
    if (finished) return FeedOutcome.ignored;
    final t = task;
    if (slot < 0 || slot >= t.tray.length || t.eaten.contains(slot)) return FeedOutcome.ignored;
    if (t.tray[slot] != t.food) {
      mistakes++;
      return FeedOutcome.wrong;
    }
    t.eaten.add(slot);
    if (!t.done) return FeedOutcome.ate;
    index++;
    return finished ? FeedOutcome.finished : FeedOutcome.taskDone;
  }

  FeedTask _task(Food food, int count) {
    final extra = count < traySize - 1 ? 1 : 0;
    final others = Food.values.where((f) => f != food).toList()..shuffle(random);
    final tray = [
      for (var i = 0; i < count + extra; i++) food,
      // One or two other foods fill the rest.
      for (var i = 0; i < traySize - count - extra; i++) others[i % 2],
    ]..shuffle(random);
    return FeedTask(food: food, count: count, tray: tray);
  }
}
