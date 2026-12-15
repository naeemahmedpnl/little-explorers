import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../domain/learning_content.dart';

/// Downloaded content, if any, for a locale (see `PackStore`).
typedef DownloadedContentReader = Future<String?> Function(String localeTag);

/// Loads lesson content: a downloaded pack when it is newer than the
/// built-in content, otherwise the content bundled with the app.
class ContentRepository {
  ContentRepository({AssetBundle? bundle, this._downloaded}) : _bundle = bundle ?? rootBundle;

  static const fallbackTag = 'en-US';

  final AssetBundle _bundle;
  final DownloadedContentReader? _downloaded;
  final Map<String, LearningContent> _cache = {};

  /// Forget cached content after a pack is installed or removed.
  void invalidate(String localeTag) => _cache.remove(localeTag);

  Future<LearningContent> load(String localeTag) async {
    final cached = _cache[localeTag];
    if (cached != null) return cached;
    final bundled = await _loadBundled(localeTag);
    var content = bundled;
    final raw = await _downloaded?.call(localeTag);
    if (raw != null) {
      try {
        final pack = ContentParser.parse(raw);
        if (pack.version > bundled.version) content = pack;
      } on FormatException {
        // A broken download must never block learning: keep built-in content.
      }
    }
    _cache[localeTag] = content;
    return content;
  }

  /// Version of the content shipped inside the app for [localeTag].
  Future<int> bundledVersion(String localeTag) async => (await _loadBundled(localeTag)).version;

  Future<LearningContent> _loadBundled(String localeTag) async {
    String raw;
    try {
      raw = await _bundle.loadString('assets/learning_content/$localeTag/content.json');
    } on FlutterError {
      if (localeTag == fallbackTag) rethrow;
      return _loadBundled(fallbackTag);
    }
    return ContentParser.parse(raw);
  }
}

/// Validates and converts `content.json` into domain objects.
abstract final class ContentParser {
  static LearningContent parse(String raw) {
    final json = _map(jsonDecode(raw), 'root');
    final worlds = _list(json['worlds'], 'worlds').map((w) => _world(_map(w, 'world'))).toList();
    final activities = <String, Activity>{};
    for (final a in _list(json['activities'], 'activities')) {
      final activity = _activity(_map(a, 'activity'));
      activities[activity.id] = activity;
    }
    for (final world in worlds) {
      for (final id in world.activityIds) {
        if (!activities.containsKey(id)) throw FormatException('World ${world.id} lists unknown activity $id');
      }
    }
    return LearningContent(
      localeTag: _string(json, 'locale'),
      version: (json['version'] as num?)?.toInt() ?? 1,
      worlds: worlds,
      activities: activities,
    );
  }

  static LearningWorld _world(Map<String, Object?> json) => LearningWorld(
    id: _string(json, 'id'),
    published: json['published'] == true,
    modules: _list(json['modules'], 'modules').map((m) {
      final mod = _map(m, 'module');
      return LearningModule(
        id: _string(mod, 'id'),
        title: _string(mod, 'title'),
        subtitle: _string(mod, 'subtitle'),
        activityIds: _list(mod['activities'], 'activities').cast<String>(),
      );
    }).toList(),
  );

  static Activity _activity(Map<String, Object?> json) {
    final type = ActivityType.fromCode(_string(json, 'type'));
    final questions = _list(json['questions'], 'questions').map((q) => _question(type, _map(q, 'question'))).toList();
    if (questions.isEmpty) throw FormatException('Activity ${json['id']} has no questions');
    return Activity(
      id: _string(json, 'id'),
      worldId: _string(json, 'world'),
      moduleId: _string(json, 'module'),
      skill: _string(json, 'skill'),
      type: type,
      difficulty: (json['difficulty'] as num?)?.toInt() ?? 1,
      title: _string(json, 'title'),
      questions: questions,
    );
  }

  static Question _question(ActivityType type, Map<String, Object?> json) {
    if (type == ActivityType.traceLetter) return _traceQuestion(json);
    final options = _list(json['options'], 'options').map((o) => '$o').toList();
    final answer = '${json['answer']}';
    if (!options.contains(answer)) throw FormatException('Answer "$answer" is not one of the options $options');
    final object = CountableObject.values.byName((json['object'] as String?) ?? 'apple');
    int n(String key) => (json[key] as num).toInt();
    if (type == ActivityType.pictureChoice) return _pictureQuestion(json, options, answer);
    final visual = switch (type) {
      ActivityType.chooseSymbol => const NoVisual(),
      ActivityType.countObjects => CountVisual(object, n('count')),
      ActivityType.addObjects => AddVisual(object, n('a'), n('b')),
      ActivityType.subtractObjects => SubtractVisual(object, n('a'), n('b')),
      ActivityType.phonicsPicture => PhonicsVisual(_string(json, 'sound')),
      ActivityType.traceLetter || ActivityType.pictureChoice => throw StateError('handled above'),
    };
    final labels = <String, String>{};
    if (type == ActivityType.phonicsPicture) {
      final raw = _map(json['labels'], 'labels');
      for (final option in options) {
        PictureWord.values.byName(option); // throws for an unknown picture
        labels[option] = raw[option] is String ? raw[option]! as String : throw FormatException('No label for $option');
      }
    }
    return Question(
      prompt: _string(json, 'prompt'),
      options: options,
      answer: answer,
      hint: _string(json, 'hint'),
      praise: _string(json, 'praise'),
      visual: visual,
      numeric: type != ActivityType.chooseSymbol && type != ActivityType.phonicsPicture,
      optionLabels: labels,
    );
  }

  static Question _pictureQuestion(Map<String, Object?> json, List<String> options, String answer) {
    final specs = _map(json['pictures'], 'pictures');
    final words = _map(json['labels'], 'labels');
    final pictures = <String, Picture>{};
    final labels = <String, String>{};
    for (final option in options) {
      final spec = specs[option];
      pictures[option] = spec is String ? Picture.parse(spec) : throw FormatException('No picture for $option');
      labels[option] = words[option] is String
          ? words[option]! as String
          : throw FormatException('No label for $option');
    }
    final show = (json['show'] as List<Object?>? ?? const []).map((p) => Picture.parse('$p')).toList();
    final next = json['next'] == true;
    if (next && show.isEmpty) throw const FormatException('"next" needs pictures to "show"');
    return Question(
      prompt: _string(json, 'prompt'),
      options: options,
      answer: answer,
      hint: _string(json, 'hint'),
      praise: _string(json, 'praise'),
      visual: show.isEmpty
          ? const NoVisual()
          : PicturesVisual(show, join: json['join'] as String?, answer: next ? pictures[answer] : null),
      optionLabels: labels,
      pictures: pictures,
      captions: json['captions'] != false,
    );
  }

  static Question _traceQuestion(Map<String, Object?> json) {
    final strokes = _list(json['strokes'], 'strokes').map((s) {
      final points = _list(s, 'stroke').map((p) {
        final xy = _list(p, 'point');
        if (xy.length != 2) throw const FormatException('A point needs [x, y]');
        final (x, y) = ((xy[0]! as num).toDouble(), (xy[1]! as num).toDouble());
        if (x < 0 || x > 300 || y < 0 || y > 300) throw FormatException('Point ($x, $y) is outside the 300 × 300 grid');
        return (x: x, y: y);
      }).toList();
      if (points.length < 2) throw const FormatException('A stroke needs at least two points');
      return points;
    }).toList();
    if (strokes.isEmpty) throw const FormatException('A trace question needs strokes');
    return Question(
      prompt: _string(json, 'prompt'),
      options: const [TraceVisual.traceAnswer],
      answer: TraceVisual.traceAnswer,
      hint: _string(json, 'hint'),
      praise: _string(json, 'praise'),
      visual: TraceVisual(_string(json, 'letter'), strokes),
    );
  }

  static Map<String, Object?> _map(Object? value, String what) =>
      value is Map<String, Object?> ? value : throw FormatException('Expected an object for $what');

  static List<Object?> _list(Object? value, String what) =>
      value is List<Object?> ? value : throw FormatException('Expected a list for $what');

  static String _string(Map<String, Object?> json, String key) =>
      json[key] is String ? json[key]! as String : throw FormatException('Missing "$key"');
}
