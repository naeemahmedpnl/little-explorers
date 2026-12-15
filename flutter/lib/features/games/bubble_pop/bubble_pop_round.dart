import 'dart:math' as math;

/// What happened when a child tapped a bubble.
enum BubbleTap { correct, waveDone, finished, wrong, ignored }

/// Letters for Bubble Pop, per learning language.
///
/// Urdu letters that differ only by their dots (ب پ ت ٹ ث …) share a family:
/// a target's family-mates are never used as distractors, so a 4-year-old
/// is not asked to count dots on a moving bubble.
abstract final class BubbleAlphabet {
  static const _latin = 'ABCDEFGHIKLMNOPRSTUWYZ';
  static const _urduFamilies = [
    ['ا'],
    ['ب', 'پ', 'ت', 'ٹ', 'ث'],
    ['ج', 'چ', 'ح', 'خ'],
    ['د', 'ڈ', 'ذ'],
    ['ر', 'ڑ', 'ز', 'ژ'],
    ['س', 'ش'],
    ['ص', 'ض'],
    ['ط', 'ظ'],
    ['ع', 'غ'],
    ['ف', 'ق'],
    ['ک', 'گ'],
    ['ل'],
    ['م'],
    ['ن'],
    ['و'],
    ['ہ'],
    ['ی', 'ے'],
  ];

  /// All letters a round may use for [languageCode] (`en`, `de`, `ur`).
  static List<String> lettersFor(String languageCode) =>
      languageCode == 'ur' ? [for (final f in _urduFamilies) ...f] : _latin.split('');

  /// Letters that may appear next to [target] as wrong answers.
  static List<String> distractorsFor(String target, String languageCode) {
    final family = languageCode == 'ur'
        ? _urduFamilies.firstWhere((f) => f.contains(target), orElse: () => [target])
        : [target];
    return [
      for (final l in lettersFor(languageCode))
        if (!family.contains(l)) l,
    ];
  }
}

/// The rules of one Bubble Pop round, kept apart from the animation.
///
/// A round has [waves] target letters; in each wave the child finds
/// [targetsPerWave] bubbles carrying the target. Wrong taps never end the
/// round, they only lower the stars.
class BubblePopRound {
  BubblePopRound({required this.languageCode, math.Random? random, this.waves = 3, this.targetsPerWave = 4})
    : _random = random ?? math.Random() {
    final letters = BubbleAlphabet.lettersFor(languageCode)..shuffle(_random);
    // Different letters each wave, and never two family-mates in one round.
    final picked = <String>[];
    for (final l in letters) {
      if (picked.length == waves) break;
      if (picked.every((p) => BubbleAlphabet.distractorsFor(p, languageCode).contains(l))) picked.add(l);
    }
    targets = List.unmodifiable(picked);
  }

  final String languageCode;
  final int waves;
  final int targetsPerWave;
  final math.Random _random;

  late final List<String> targets;
  int wave = 0;
  int foundInWave = 0;
  int mistakes = 0;

  String get target => targets[math.min(wave, waves - 1)];
  bool get finished => wave >= waves;
  int get total => waves * targetsPerWave;
  int get found => math.min(wave, waves) * targetsPerWave + (finished ? 0 : foundInWave);

  /// Right-first-time count for stars: every wrong tap costs one.
  int get correctFirstTry => math.max(0, total - mistakes);

  /// The letter for a new bubble. Keeps at least [minTargets] target bubbles
  /// in play so the child never waits for one to show up.
  String nextLetter({required int targetsInPlay, int minTargets = 2}) {
    if (targetsInPlay < minTargets || _random.nextDouble() < .3) return target;
    final pool = BubbleAlphabet.distractorsFor(target, languageCode);
    return pool[_random.nextInt(pool.length)];
  }

  BubbleTap tap(String letter) {
    if (finished) return BubbleTap.ignored;
    if (letter != target) {
      mistakes++;
      return BubbleTap.wrong;
    }
    foundInWave++;
    if (foundInWave < targetsPerWave) return BubbleTap.correct;
    wave++;
    foundInWave = 0;
    return finished ? BubbleTap.finished : BubbleTap.waveDone;
  }
}
