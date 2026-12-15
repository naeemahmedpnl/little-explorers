/// Picks the most natural-sounding text-to-speech voice a device has for a
/// language.
///
/// Asking only for a language gets the platform's default voice, which on
/// iOS is the small "compact" one and sounds robotic. Most phones also carry
/// better voices: iOS "Enhanced" and "Premium" voices (downloadable in
/// Settings › Accessibility › Spoken Content › Voices), and Google's
/// high-quality voices on Android. This ranks what `flutter_tts` reports and
/// returns the best one.
abstract final class VoicePicker {
  /// iOS joke voices (Bubbles, Zarvox, Whisper …) and the old Eloquence
  /// voices (Eddy, Flo, Grandma …): both sound like machines.
  static const _machineVoiceMarks = ['speech.synthesis.voice', 'eloquence'];

  /// Warm, clear voices, where a platform has several of the same quality.
  static const _liked = {
    'en': ['ava', 'zoe', 'samantha', 'allison', 'susan', 'serena', 'kate', 'stephanie', 'martha'],
    'de': ['anna', 'petra', 'helena', 'marlene'],
    'ur': <String>[],
  };

  /// The best voice for [localeTag] (`en-US`, `de-DE`, `ur-PK` …) among
  /// [voices], or null to leave the platform's default.
  ///
  /// [voices] are the maps `FlutterTts.getVoices` returns: `name`, `locale`,
  /// and on iOS `quality`, `gender`, `identifier`; on Android `quality`,
  /// `network_required`, `features`.
  static Map<String, String>? best(List<Map<String, String>> voices, String localeTag) {
    final tag = _norm(localeTag);
    final language = tag.split('-').first;

    final usable = [
      for (final v in voices)
        if (_usable(v)) v,
    ];
    var pool = [
      for (final v in usable)
        if (_norm(v['locale'] ?? '') == tag) v,
    ];
    // en-GB falls back to another English rather than to a robotic default.
    if (pool.isEmpty) {
      pool = [
        for (final v in usable)
          if (_norm(v['locale'] ?? '').split('-').first == language) v,
      ];
    }
    if (pool.isEmpty) return null;

    final liked = _liked[language] ?? const [];
    int score(Map<String, String> v) {
      final name = (v['name'] ?? '').toLowerCase();
      var s = _quality(v['quality']) * 100;
      // An offline app: a voice that needs the network goes silent without it.
      if (v['network_required'] == '1') s -= 250;
      if (v['gender'] == 'female') s += 10;
      final i = liked.indexWhere(name.contains);
      if (i >= 0) s += 30 - i;
      return s;
    }

    pool.sort((a, b) => score(b).compareTo(score(a)));
    return pool.first;
  }

  static bool _usable(Map<String, String> v) {
    final id = '${v['identifier'] ?? ''} ${v['name'] ?? ''}'.toLowerCase();
    if (_machineVoiceMarks.any(id.contains)) return false;
    // Android lists voices whose data is not downloaded yet.
    if ((v['features'] ?? '').contains('notInstalled')) return false;
    return true;
  }

  static int _quality(String? q) => switch (q) {
    'premium' || 'very high' => 3,
    'enhanced' || 'high' => 2,
    'default' || 'normal' => 1,
    _ => 0,
  };

  static String _norm(String locale) => locale.replaceAll('_', '-').toLowerCase();
}
