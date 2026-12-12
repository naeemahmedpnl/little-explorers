import 'package:flutter/foundation.dart';

/// Short feedback sounds played during activities.
enum SoundEffect { correct, wrong, complete }

/// Plays narration for instructions and feedback, plus short sound effects.
///
/// Production target: recorded native-speaker audio from
/// `assets/audio/<locale>/<activityId>.<n>.m4a` (PRD §9.2). Until those files
/// exist, [DeviceAudioService] (in `device_audio_service.dart`) reads text with
/// the device's text-to-speech voice. Tests and previews use
/// [SilentAudioService].
abstract interface class AudioService {
  Future<void> speak(String text, {required String localeTag});
  Future<void> play(SoundEffect effect);
  Future<void> stop();
}

class SilentAudioService implements AudioService {
  const SilentAudioService();

  @override
  Future<void> speak(String text, {required String localeTag}) async {
    debugPrint('[audio:$localeTag] $text');
  }

  @override
  Future<void> play(SoundEffect effect) async {
    debugPrint('[audio:effect] ${effect.name}');
  }

  @override
  Future<void> stop() async {}
}
