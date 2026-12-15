// Lists every line the app speaks, per language, for recorded audio.
//
//   flutter test tool/voice/collect_lines_test.dart
//
// Writes tool/voice/lines/<tag>.json. `make_clips.py` turns ElevenLabs
// recordings of those lines into assets/audio/<tag>/.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_explorers/features/games/bubble_pop/bubble_pop_page.dart';
import 'package:little_explorers/features/games/feed_pip/feed_pip_page.dart';
import 'package:little_explorers/features/games/swipe_sort/swipe_sort_page.dart';
import 'package:little_explorers/features/games/word_train/word_train_page.dart';
import 'package:little_explorers/features/profile/domain/profile.dart';
import 'package:little_explorers/l10n/l10n.dart';

void main() {
  test('collect spoken lines', () async {
    final out = Directory('tool/voice/lines')..createSync(recursive: true);
    for (final language in AppLanguage.values) {
      final locale = language.locale;
      final l10n = await AppLocalizations.delegate.load(locale);
      final games = <String>{
        ...BubblePopPage.spokenLines(l10n, locale),
        ...SwipeSortPage.spokenLines(l10n, locale),
        ...FeedPipPage.spokenLines(l10n, locale),
        ...WordTrainPage.spokenLines(l10n, locale),
      };
      final lessons = <String>{};
      void walk(Object? o) {
        if (o is Map) {
          for (final e in o.entries) {
            if (e.key == 'prompt' && e.value is String) {
              lessons.add(e.value as String);
            } else {
              walk(e.value);
            }
          }
        } else if (o is List) {
          o.forEach(walk);
        }
      }

      walk(jsonDecode(File('assets/learning_content/${language.tag}/content.json').readAsStringSync()));
      final file = File('${out.path}/${language.tag}.json');
      file.writeAsStringSync(
        const JsonEncoder.withIndent('  ').convert({'games': games.toList(), 'lessons': lessons.toList()}),
      );
      final chars = games.fold<int>(0, (n, s) => n + s.length);
      debugPrint('${language.tag}: ${games.length} game lines ($chars chars), ${lessons.length} lesson lines');
    }
  });
}
