import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:little_explorers/features/learning/data/content_repository.dart';
import 'package:little_explorers/features/learning/domain/learning_content.dart';
import 'package:little_explorers/features/profile/domain/profile.dart';

void main() {
  group('bundled content', () {
    for (final language in AppLanguage.values) {
      test('${language.tag} parses and every answer is an option', () {
        final raw = File('assets/learning_content/${language.tag}/content.json').readAsStringSync();
        final content = ContentParser.parse(raw);

        expect(content.localeTag, language.tag);
        expect(content.worlds.where((w) => w.published), isNotEmpty);
        for (final activity in content.activities.values) {
          expect(activity.questions, isNotEmpty, reason: activity.id);
          for (final q in activity.questions) {
            expect(q.options, contains(q.answer), reason: '${activity.id}: ${q.prompt}');
            expect(q.options.toSet().length, q.options.length, reason: 'duplicate options in ${activity.id}');
          }
        }
      });
    }

    test('every locale ships the same activity ids (keeps sync consistent)', () {
      Set<String> ids(String tag) =>
          ContentParser.parse(File('assets/learning_content/$tag/content.json').readAsStringSync()).activities.keys
              .toSet();
      final reference = ids('en-US');
      for (final language in AppLanguage.values) {
        expect(ids(language.tag), reference, reason: language.tag);
      }
    });

    test('Urdu prose uses Urdu digits, never 0–9', () {
      final content = ContentParser.parse(File('assets/learning_content/ur-PK/content.json').readAsStringSync());
      for (final q in content.activities.values.expand((a) => a.questions)) {
        for (final text in [q.prompt, q.hint, q.praise]) {
          expect(RegExp('[0-9]').hasMatch(text), isFalse, reason: text);
        }
      }
    });

    test('maths visuals agree with the answer', () {
      final content = ContentParser.parse(File('assets/learning_content/en-US/content.json').readAsStringSync());
      for (final q in content.activities.values.expand((a) => a.questions)) {
        final expected = switch (q.visual) {
          CountVisual(:final count) => count,
          AddVisual(:final a, :final b) => a + b,
          SubtractVisual(:final total, :final takeAway) => total - takeAway,
          NoVisual() || PhonicsVisual() || TraceVisual() => null,
        };
        if (expected != null) expect(q.answer, '$expected', reason: q.prompt);
      }
    });
  });

  group('ContentParser validation', () {
    test('rejects an answer that is not an option', () {
      const raw = '''
{"locale":"en-US","worlds":[],"activities":[{"id":"x","world":"w","module":"m","skill":"s",
 "type":"choose_symbol","title":"t","questions":[{"prompt":"p","options":["A","B"],"answer":"C","hint":"h","praise":"p"}]}]}''';
      expect(() => ContentParser.parse(raw), throwsFormatException);
    });

    test('rejects a world that lists an unknown activity', () {
      const raw = '''
{"locale":"en-US","worlds":[{"id":"w","published":true,"modules":[{"id":"m","title":"t","subtitle":"s","activities":["missing"]}]}],"activities":[]}''';
      expect(() => ContentParser.parse(raw), throwsFormatException);
    });
  });
}
