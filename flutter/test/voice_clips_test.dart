import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:little_explorers/core/audio/voice_clips.dart';

void main() {
  VoiceClips clips(Map<String, Map<String, String>> indexes) => VoiceClips((path) async {
    final tag = path.split('/')[2];
    final index = indexes[tag];
    if (index == null) throw Exception('no asset $path');
    return jsonEncode(index);
  });

  test('a line with a clip plays it; others are left to text-to-speech', () async {
    final c = clips({
      'ur-PK': {'یہ نہیں!': 'a1.m4a'},
      'en-US': {'Try another letter!': 'b2.m4a'},
    });
    expect(await c.find('یہ نہیں!', 'ur-PK'), 'audio/ur-PK/a1.m4a');
    expect(await c.find('  یہ نہیں! ', 'ur-PK'), 'audio/ur-PK/a1.m4a', reason: 'spacing does not matter');
    expect(await c.find('Something new', 'en-US'), isNull);
    expect(await c.find('Try another letter!', 'de-DE'), isNull, reason: 'no clips: TTS');
  });

  test('British English borrows the American clips', () async {
    final c = clips({
      'en-US': {'Try another letter!': 'b2.m4a'},
    });
    expect(await c.find('Try another letter!', 'en-GB'), 'audio/en-US/b2.m4a');
  });

  test('every clip the app lists is in the app', () {
    for (final dir in Directory('assets/audio').listSync().whereType<Directory>()) {
      final index = jsonDecode(File('${dir.path}/index.json').readAsStringSync()) as Map<String, dynamic>;
      for (final e in index.entries) {
        expect(File('${dir.path}/${e.value}').existsSync(), isTrue, reason: '${dir.path}: ${e.key}');
      }
      final listed = index.values.toSet();
      final files = dir
          .listSync()
          .whereType<File>()
          .map((f) => f.uri.pathSegments.last)
          .where((n) => n.endsWith('.m4a'));
      expect(files.where((f) => !listed.contains(f)), isEmpty, reason: '${dir.path}: clips nothing plays');
    }
  });
}
