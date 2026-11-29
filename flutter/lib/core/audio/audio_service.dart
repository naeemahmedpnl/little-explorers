import 'package:flutter/foundation.dart';

/// Plays narration for instructions and feedback.
///
/// Production: recorded native-speaker audio from
/// `assets/audio/<locale>/<activityId>.<n>.m4a` (PRD §9.2). Until those files
/// exist the app uses [SilentAudioService] so every screen still works.
abstract interface class AudioService {
  Future<void> speak(String text, {required String localeTag});
  Future<void> stop();
}

class SilentAudioService implements AudioService {
  const SilentAudioService();

  @override
  Future<void> speak(String text, {required String localeTag}) async {
    debugPrint('[audio:$localeTag] $text');
  }

  @override
  Future<void> stop() async {}
}
