import 'package:equatable/equatable.dart';

/// Activity kinds the engine can play. Matches the `activity_type` enum in Postgres.
enum ActivityType {
  chooseSymbol('choose_symbol'),
  countObjects('count_objects'),
  addObjects('add_objects'),
  subtractObjects('subtract_objects'),
  phonicsPicture('phonics_picture'),
  traceLetter('trace_letter');

  const ActivityType(this.code);

  final String code;

  static ActivityType fromCode(String code) =>
      values.firstWhere((t) => t.code == code, orElse: () => throw FormatException('Unknown activity type: $code'));
}

/// Picture objects used in maths questions.
enum CountableObject { apple, car, bird, star, ball }

/// Pictures used as answers in phonics questions ("which one starts with /b/?").
/// Words are localised in content; the picture is the same in every language.
enum PictureWord { apple, ball, sun, moon, car, house, star, bird }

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

  bool isCorrect(String option) => option == answer;

  String labelFor(String option) => optionLabels[option] ?? option;

  @override
  List<Object?> get props => [prompt, options, answer, hint, praise, visual, numeric, optionLabels];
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
