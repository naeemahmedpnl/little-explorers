import 'dart:convert';

import 'package:flutter/foundation.dart';

/// Recorded voice clips that ship with the app: `assets/audio/<tag>/`, with
/// an `index.json` mapping each line, exactly as the app speaks it, to its
/// file. Made by `tool/voice/make_clips.py`.
///
/// A line with no clip is left to text-to-speech, so the app keeps talking
/// while recordings are still being added.
class VoiceClips {
  VoiceClips(this._load);

  /// Reads an asset as text, e.g. `rootBundle.loadString`.
  final Future<String> Function(String path) _load;

  final _indexes = <String, Map<String, String>>{};

  /// Languages that borrow clips when they have none of their own.
  static const _fallback = {'en-GB': 'en-US'};

  /// The asset path (under `assets/`) of the clip for [text] in [tag], or
  /// null when there is none.
  Future<String?> find(String text, String tag) async {
    final key = text.trim();
    for (final t in [tag, ?_fallback[tag]]) {
      final file = (await _index(t))[key];
      if (file != null) return 'audio/$t/$file';
    }
    return null;
  }

  Future<Map<String, String>> _index(String tag) async {
    if (_indexes[tag] case final index?) return index;
    var index = const <String, String>{};
    try {
      final raw = jsonDecode(await _load('assets/audio/$tag/index.json'));
      if (raw is Map) index = {for (final e in raw.entries) '${e.key}': '${e.value}'};
    } catch (e) {
      debugPrint('[audio] no recorded clips for $tag');
    }
    return _indexes[tag] = index;
  }
}
