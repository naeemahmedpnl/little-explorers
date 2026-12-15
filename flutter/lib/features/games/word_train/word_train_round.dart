import 'dart:math' as math;

import '../bubble_pop/bubble_pop_round.dart';

/// A word the train can carry: its letters, a picture, and how to say it.
class TrainWord {
  const TrainWord(this.letters, this.emoji, this.spoken);

  /// One letter per wagon, in reading order.
  final List<String> letters;
  final String emoji;

  /// The word as a voice should say it ("cat", not "C-A-T").
  final String spoken;

  /// The word as it is written: in Urdu the letters join up.
  String get written => letters.join();
}

/// Short words with a clear picture, per learning language.
abstract final class WordDeck {
  static List<TrainWord> _latin(Map<String, (String, String)> words) => [
    for (final e in words.entries) TrainWord(e.key.split(''), e.value.$1, e.value.$2),
  ];

  static final _en = _latin(const {
    'CAT': ('🐱', 'cat'),
    'DOG': ('🐶', 'dog'),
    'SUN': ('☀️', 'sun'),
    'BUS': ('🚌', 'bus'),
    'PIG': ('🐷', 'pig'),
    'FOX': ('🦊', 'fox'),
    'BEE': ('🐝', 'bee'),
    'EGG': ('🥚', 'egg'),
    'ANT': ('🐜', 'ant'),
    'COW': ('🐮', 'cow'),
    'OWL': ('🦉', 'owl'),
    'BOX': ('📦', 'box'),
    'KEY': ('🔑', 'key'),
    'BED': ('🛏️', 'bed'),
    'HEN': ('🐔', 'hen'),
  });

  static final _de = _latin(const {
    'KUH': ('🐮', 'Kuh'),
    'BUS': ('🚌', 'Bus'),
    'ZUG': ('🚆', 'Zug'),
    'HUT': ('👒', 'Hut'),
    'EIS': ('🍦', 'Eis'),
    'BAUM': ('🌳', 'Baum'),
    'MAUS': ('🐭', 'Maus'),
    'AUTO': ('🚗', 'Auto'),
    'BALL': ('⚽', 'Ball'),
    'ROSE': ('🌹', 'Rose'),
    'IGEL': ('🦔', 'Igel'),
    'ENTE': ('🦆', 'Ente'),
    'HAND': ('✋', 'Hand'),
    'MOND': ('🌙', 'Mond'),
    'HUND': ('🐶', 'Hund'),
  });

  // Written with letters a child meets one by one, and no joined
  // two-letter sounds (پھ, تھ …), so each wagon holds one plain letter.
  static const _ur = [
    TrainWord(['ب', 'ل', 'ی'], '🐱', 'بلی'),
    TrainWord(['ک', 'ت', 'ا'], '🐶', 'کتا'),
    TrainWord(['س', 'ی', 'ب'], '🍎', 'سیب'),
    TrainWord(['م', 'و', 'ر'], '🦚', 'مور'),
    TrainWord(['ب', 'س'], '🚌', 'بس'),
    TrainWord(['چ', 'ا', 'ن', 'د'], '🌙', 'چاند'),
    TrainWord(['ک', 'ی', 'ل', 'ا'], '🍌', 'کیلا'),
    TrainWord(['ا', 'ن', 'ڈ', 'ا'], '🥚', 'انڈا'),
    TrainWord(['ش', 'ی', 'ر'], '🦁', 'شیر'),
    TrainWord(['گ', 'ا', 'ج', 'ر'], '🥕', 'گاجر'),
    TrainWord(['ت', 'ا', 'ر', 'ا'], '⭐', 'تارا'),
    TrainWord(['د', 'ل'], '❤️', 'دل'),
    TrainWord(['ب', 'ط', 'خ'], '🦆', 'بطخ'),
    TrainWord(['ا', 'و', 'ن', 'ٹ'], '🐪', 'اونٹ'),
    TrainWord(['س', 'و', 'ر', 'ج'], '☀️', 'سورج'),
  ];

  /// Words for [languageCode] (`en`, `de`, `ur`); English for anything else.
  static List<TrainWord> wordsFor(String languageCode) => switch (languageCode) {
    'de' => _de,
    'ur' => _ur,
    _ => _en,
  };
}

enum TrainPick { placed, wordDone, finished, wrong, ignored }

/// A round of Word Train: five pictures, each spelled by loading its
/// letters onto the train in order. For every empty wagon the tray offers
/// the right letter and three others.
class WordTrainRound {
  WordTrainRound({required this.languageCode, required this.random, int wordCount = 5, this.choices = 4}) {
    final deck = [...WordDeck.wordsFor(languageCode)]..shuffle(random);
    words = List.unmodifiable(deck.take(wordCount));
    total = words.fold(0, (n, w) => n + w.letters.length);
    _deal();
  }

  final String languageCode;
  final math.Random random;
  final int choices;

  late final List<TrainWord> words;
  late final int total;

  int index = 0;

  /// Letters already on the train for the current word.
  int loaded = 0;

  /// Letters offered for the next empty wagon.
  List<String> tray = const [];

  int mistakes = 0;

  /// Wagons where the first letter tried was wrong.
  int _missed = 0;
  bool _missedHere = false;

  bool get finished => index >= words.length;
  TrainWord get word => words[math.min(index, words.length - 1)];
  String get needed => word.letters[loaded];

  /// Letters loaded so far across the round.
  int get placed {
    var n = loaded;
    for (var i = 0; i < math.min(index, words.length); i++) {
      n += words[i].letters.length;
    }
    return finished ? total : n;
  }

  int get correctFirstTry => total - _missed;

  void _deal() {
    if (finished) {
      tray = const [];
      return;
    }
    // Never offer another letter of the same word, nor (in Urdu) one that
    // differs from it only by dots: the wrong ones should look wrong.
    var pool = BubbleAlphabet.lettersFor(languageCode).toSet();
    for (final l in word.letters) {
      pool = pool.intersection(BubbleAlphabet.distractorsFor(l, languageCode).toSet());
    }
    final others = pool.toList()..shuffle(random);
    tray = ([needed, ...others.take(choices - 1)]..shuffle(random));
    _missedHere = false;
  }

  /// The child puts the letter at [slot] of the tray onto the train.
  TrainPick pick(int slot) {
    if (finished || slot < 0 || slot >= tray.length) return TrainPick.ignored;
    if (tray[slot] != needed) {
      mistakes++;
      if (!_missedHere) {
        _missedHere = true;
        _missed++;
      }
      return TrainPick.wrong;
    }
    loaded++;
    if (loaded < word.letters.length) {
      _deal();
      return TrainPick.placed;
    }
    index++;
    loaded = 0;
    _deal();
    return finished ? TrainPick.finished : TrainPick.wordDone;
  }
}
