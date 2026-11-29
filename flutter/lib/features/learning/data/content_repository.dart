import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../domain/learning_content.dart';

/// Loads lesson content bundled with the app (offline-first).
///
/// Downloaded content packs can later be read from app storage through the
/// same [ContentParser], so screens never care where content came from.
class ContentRepository {
  ContentRepository({AssetBundle? bundle}) : _bundle = bundle ?? rootBundle;

  static const fallbackTag = 'en-US';

  final AssetBundle _bundle;
  final Map<String, LearningContent> _cache = {};

  Future<LearningContent> load(String localeTag) async {
    final cached = _cache[localeTag];
    if (cached != null) return cached;
    String raw;
    try {
      raw = await _bundle.loadString('assets/learning_content/$localeTag/content.json');
    } on FlutterError {
      if (localeTag == fallbackTag) rethrow;
      return load(fallbackTag);
    }
    final content = ContentParser.parse(raw);
    _cache[localeTag] = content;
    return content;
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
    return LearningContent(localeTag: _string(json, 'locale'), worlds: worlds, activities: activities);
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
    final options = _list(json['options'], 'options').map((o) => '$o').toList();
    final answer = '${json['answer']}';
    if (!options.contains(answer)) throw FormatException('Answer "$answer" is not one of the options $options');
    final object = CountableObject.values.byName((json['object'] as String?) ?? 'apple');
    int n(String key) => (json[key] as num).toInt();
    final visual = switch (type) {
      ActivityType.chooseSymbol => const NoVisual(),
      ActivityType.countObjects => CountVisual(object, n('count')),
      ActivityType.addObjects => AddVisual(object, n('a'), n('b')),
      ActivityType.subtractObjects => SubtractVisual(object, n('a'), n('b')),
    };
    return Question(
      prompt: _string(json, 'prompt'),
      options: options,
      answer: answer,
      hint: _string(json, 'hint'),
      praise: _string(json, 'praise'),
      visual: visual,
      numeric: type != ActivityType.chooseSymbol,
    );
  }

  static Map<String, Object?> _map(Object? value, String what) =>
      value is Map<String, Object?> ? value : throw FormatException('Expected an object for $what');

  static List<Object?> _list(Object? value, String what) =>
      value is List<Object?> ? value : throw FormatException('Expected a list for $what');

  static String _string(Map<String, Object?> json, String key) =>
      json[key] is String ? json[key]! as String : throw FormatException('Missing "$key"');
}
