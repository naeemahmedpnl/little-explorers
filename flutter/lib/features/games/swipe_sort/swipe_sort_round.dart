import 'dart:math' as math;

/// What a picture card asks about.
enum SwipeQuestion { fruit, animal, yellow, flies }

/// One card: a picture with a yes/no question, or a sum that is right or wrong.
sealed class SwipeCard {
  const SwipeCard();

  /// The right answer.
  bool get yes;
}

class PictureCard extends SwipeCard {
  const PictureCard(this.question, this.emoji, {required this.yes});

  final SwipeQuestion question;
  final String emoji;

  @override
  final bool yes;
}

/// "a + b = shown": right when shown is the sum.
class SumCard extends SwipeCard {
  const SumCard(this.a, this.b, this.shown);

  final int a;
  final int b;
  final int shown;

  int get sum => a + b;

  @override
  bool get yes => shown == sum;
}

/// Pictures for each question, sorted into clear yes and clear no.
///
/// Only pictures a 4-year-old would answer the same way are used: no
/// butterfly as "an animal", no lion as "yellow", no corn as "a fruit". The
/// emoji are ones the app already shows, or older and drawn alike on every
/// platform.
abstract final class SwipeDeck {
  static const pictures = <SwipeQuestion, ({List<String> yes, List<String> no})>{
    SwipeQuestion.fruit: (
      yes: ['🍎', '🍌', '🍇', '🍓', '🍋', '🍐'],
      no: ['🥕', '🚗', '🐶', '🌳', '🎁', '⚽', '🐟', '🥚'],
    ),
    SwipeQuestion.animal: (
      yes: ['🐄', '🐱', '🐶', '🦁', '🐸', '🐟', '🐧', '🐒', '🐘', '🐢'],
      no: ['🍎', '🚲', '🌳', '🎁', '🚗', '⭐', '🍌', '🏠'],
    ),
    SwipeQuestion.yellow: (
      yes: ['🍌', '🌞', '⭐', '🐥', '🍋'],
      no: ['🍎', '🐸', '🍇', '🍓', '🌳', '🚗', '🐧', '🥕'],
    ),
    SwipeQuestion.flies: (
      yes: ['🐦', '✈️', '🚁', '🦋', '🐝', '🚀'],
      no: ['🐄', '🐟', '🐢', '🐘', '🚗', '🐧', '🍎', '🐱'],
    ),
  };
}

/// One round of Swipe Sort: eight cards, half "yes" and half "no".
///
/// Each card is answered once and the round moves on, right or wrong, so a
/// round lasts about a minute. Two of the cards are sums.
class SwipeSortRound {
  SwipeSortRound({required this.random, this.total = 8, this.sums = 2}) {
    _deal();
  }

  final math.Random random;
  final int total;
  final int sums;

  final List<SwipeCard> cards = [];
  int index = 0;
  int right = 0;

  bool get finished => index >= cards.length;

  /// The card on top, or the last one once the round is over.
  SwipeCard get card => cards[math.min(index, cards.length - 1)];

  /// Answers the top card. Returns whether the answer was right.
  bool answer({required bool yes}) {
    if (finished) throw StateError('The round is over');
    final ok = cards[index].yes == yes;
    if (ok) right++;
    index++;
    return ok;
  }

  void _deal() {
    final answers = _answers();
    final sumAt = ([for (var i = 0; i < total; i++) i]..shuffle(random)).take(sums).toSet();
    final used = <String>{};
    SwipeQuestion? last;
    for (var i = 0; i < total; i++) {
      final yes = answers[i];
      if (sumAt.contains(i)) {
        cards.add(_sum(yes: yes));
        continue;
      }
      // A new question each card where possible, so the child has to read it.
      final questions = SwipeQuestion.values.where((q) => q != last).toList();
      final question = questions[random.nextInt(questions.length)];
      final pool = yes ? SwipeDeck.pictures[question]!.yes : SwipeDeck.pictures[question]!.no;
      final fresh = pool.where((e) => !used.contains(e)).toList();
      final emoji = (fresh.isEmpty ? pool : fresh)[random.nextInt((fresh.isEmpty ? pool : fresh).length)];
      used.add(emoji);
      last = question;
      cards.add(PictureCard(question, emoji, yes: yes));
    }
  }

  /// Half yes, half no, never three alike in a row, so guessing one side does
  /// not pay.
  List<bool> _answers() {
    while (true) {
      final list = [for (var i = 0; i < total; i++) i < total ~/ 2]..shuffle(random);
      var run = 1;
      var ok = true;
      for (var i = 1; i < list.length && ok; i++) {
        run = list[i] == list[i - 1] ? run + 1 : 1;
        if (run > 2) ok = false;
      }
      if (ok) return list;
    }
  }

  /// Sums up to 5 + 5. A wrong one is off by one or two, never below zero.
  SumCard _sum({required bool yes}) {
    final a = random.nextInt(6);
    final b = 1 + random.nextInt(5);
    if (yes) return SumCard(a, b, a + b);
    final offsets = [-2, -1, 1, 2].where((d) => a + b + d >= 0).toList();
    return SumCard(a, b, a + b + offsets[random.nextInt(offsets.length)]);
  }
}
