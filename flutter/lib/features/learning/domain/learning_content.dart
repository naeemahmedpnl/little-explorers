import 'dart:ui' show Color;

import 'package:equatable/equatable.dart';

/// Activity kinds the engine can play. Matches the `activity_type` enum in Postgres.
enum ActivityType {
  chooseSymbol('choose_symbol'),
  countObjects('count_objects'),
  addObjects('add_objects'),
  subtractObjects('subtract_objects'),
  phonicsPicture('phonics_picture'),
  traceLetter('trace_letter'),

  /// Pick a picture: an emoji, a paint colour or a shape (colours, shapes,
  /// patterns, animals, weather, body).
  pictureChoice('picture_choice');

  const ActivityType(this.code);

  final String code;

  static ActivityType fromCode(String code) =>
      values.firstWhere((t) => t.code == code, orElse: () => throw FormatException('Unknown activity type: $code'));
}

/// Picture objects used in maths questions.
enum CountableObject { apple, car, bird, star, ball }

/// Pictures used as answers in phonics questions ("which one starts with /b/?").
/// Words are localised in content; the picture is the same in every language.
enum PictureWord {
  apple,
  ball,
  sun,
  moon,
  car,
  house,
  star,
  bird,
  cake,
  door,
  egg,
  fire,
  gift,
  key,
  leaf,
  lock,
  pizza,
  rabbit,
  rocket,
  tree,
  umbrella,
  van,
  watch,
  book,
  plane,
  ear,
  anchor,
  cloud,
  train,
  tv,
  phone,
  scissors,
  hand,
  heart,
  chair,
}

/// Shapes drawn by the app for shape and pattern questions.
enum ShapeKind { circle, square, triangle, rectangle, star, heart, oval, diamond }

/// Artwork for a picture-choice option or a picture in a question.
///
/// Content writes one as a short string: `emoji:🐄`, `color:#E5484D` or
/// `shape:circle:#2F6FED`.
sealed class Picture extends Equatable {
  const Picture();

  static Picture parse(String spec) {
    final parts = spec.split(':');
    Color color(String hex) {
      final digits = hex.startsWith('#') ? hex.substring(1) : hex;
      final value = digits.length == 6 ? int.tryParse(digits, radix: 16) : null;
      return value == null ? throw FormatException('Bad colour "$hex" in "$spec"') : Color(0xFF000000 | value);
    }

    return switch (parts) {
      ['emoji', final emoji] when emoji.isNotEmpty => EmojiPicture(emoji),
      ['color', final hex] => ColorPicture(color(hex)),
      ['shape', final name, final hex] => ShapePicture(
        ShapeKind.values.asNameMap()[name] ?? (throw FormatException('Unknown shape "$name"')),
        color(hex),
      ),
      _ => throw FormatException('Unknown picture "$spec"'),
    };
  }
}

class EmojiPicture extends Picture {
  const EmojiPicture(this.emoji);

  final String emoji;

  @override
  List<Object?> get props => [emoji];
}

/// A blob of paint.
class ColorPicture extends Picture {
  const ColorPicture(this.color);

  final Color color;

  @override
  List<Object?> get props => [color];
}

class ShapePicture extends Picture {
  const ShapePicture(this.shape, this.color);

  final ShapeKind shape;
  final Color color;

  @override
  List<Object?> get props => [shape, color];
}

/// A point on the 300 × 300 tracing grid.
typedef TracePoint = ({double x, double y});

/// A stroke is drawn in one finger movement, start to end.
typedef TraceStroke = List<TracePoint>;

/// What is drawn above the answer tiles.
sealed class QuestionVisual extends Equatable {
  const QuestionVisual();

  @override
  List<Object?> get props => [];
}

class NoVisual extends QuestionVisual {
  const NoVisual();
}

class CountVisual extends QuestionVisual {
  const CountVisual(this.object, this.count);

  final CountableObject object;
  final int count;

  @override
  List<Object?> get props => [object, count];
}

class AddVisual extends QuestionVisual {
  const AddVisual(this.object, this.a, this.b);

  final CountableObject object;
  final int a;
  final int b;

  @override
  List<Object?> get props => [object, a, b];
}

class SubtractVisual extends QuestionVisual {
  const SubtractVisual(this.object, this.total, this.takeAway);

  final CountableObject object;
  final int total;
  final int takeAway;

  @override
  List<Object?> get props => [object, total, takeAway];
}

/// Phonics: the sound to listen for, shown as a big letter button.
class PhonicsVisual extends QuestionVisual {
  const PhonicsVisual(this.sound);

  final String sound;

  @override
  List<Object?> get props => [sound];
}

/// Tracing: guide strokes in stroke order. A question is answered by tracing
/// every stroke closely enough; the engine then receives [traceAnswer].
class TraceVisual extends QuestionVisual {
  const TraceVisual(this.letter, this.strokes);

  static const traceAnswer = 'traced';

  final String letter;
  final List<TraceStroke> strokes;

  @override
  List<Object?> get props => [letter, strokes];
}

/// Pictures shown above the answers: one big picture ("Who lives here?"), a
/// sum of colours ("red + yellow = ?") or a pattern ending in a "?" slot.
class PicturesVisual extends QuestionVisual {
  const PicturesVisual(this.items, {this.join, this.answer});

  final List<Picture> items;

  /// Drawn between the items, e.g. "+".
  final String? join;

  /// When set, a "?" slot follows the items and shows this picture once solved.
  final Picture? answer;

  @override
  List<Object?> get props => [items, join, answer];
}

class Question extends Equatable {
  const Question({
    required this.prompt,
    required this.options,
    required this.answer,
    required this.hint,
    required this.praise,
    this.visual = const NoVisual(),
    this.numeric = false,
    this.optionLabels = const {},
    this.pictures = const {},
    this.captions = true,
  });

  final String prompt;

  /// Raw option values ("B", "5"). Numeric options are localised at render time.
  final List<String> options;
  final String answer;
  final String hint;
  final String praise;
  final QuestionVisual visual;
  final bool numeric;

  /// Display words for picture options, e.g. {"ball": "Ball"}.
  final Map<String, String> optionLabels;

  /// Picture-choice artwork for each option.
  final Map<String, Picture> pictures;

  /// Whether picture tiles show their word. Off when the word would give the
  /// answer away ("Find red" with a tile reading "red"); screen readers still
  /// hear it.
  final bool captions;

  bool isCorrect(String option) => option == answer;

  String labelFor(String option) => optionLabels[option] ?? option;

  @override
  List<Object?> get props => [prompt, options, answer, hint, praise, visual, numeric, optionLabels, pictures, captions];
}

class Activity extends Equatable {
  const Activity({
    required this.id,
    required this.worldId,
    required this.moduleId,
    required this.skill,
    required this.type,
    required this.difficulty,
    required this.title,
    required this.questions,
  });

  final String id;
  final String worldId;
  final String moduleId;
  final String skill;
  final ActivityType type;
  final int difficulty;
  final String title;
  final List<Question> questions;

  @override
  List<Object?> get props => [id, worldId, moduleId, skill, type, difficulty, title, questions];
}

class LearningModule extends Equatable {
  const LearningModule({required this.id, required this.title, required this.subtitle, required this.activityIds});

  final String id;
  final String title;
  final String subtitle;
  final List<String> activityIds;

  @override
  List<Object?> get props => [id, title, subtitle, activityIds];
}

class LearningWorld extends Equatable {
  const LearningWorld({required this.id, required this.published, required this.modules});

  final String id;
  final bool published;
  final List<LearningModule> modules;

  List<String> get activityIds => [for (final m in modules) ...m.activityIds];

  @override
  List<Object?> get props => [id, published, modules];
}

/// Everything shipped for one locale (one `content.json`).
class LearningContent extends Equatable {
  const LearningContent({
    required this.localeTag,
    required this.worlds,
    required this.activities,
    this.version = 1,
  });

  /// Content version; a downloaded pack replaces built-in content when newer.
  final int version;

  final String localeTag;
  final List<LearningWorld> worlds;
  final Map<String, Activity> activities;

  LearningWorld? world(String id) {
    for (final w in worlds) {
      if (w.id == id) return w;
    }
    return null;
  }

  @override
  List<Object?> get props => [localeTag, version, worlds, activities];
}
