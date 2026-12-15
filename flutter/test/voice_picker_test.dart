import 'package:flutter_test/flutter_test.dart';
import 'package:little_explorers/core/audio/voice_picker.dart';

Map<String, String> ios(String name, String locale, String quality, {String gender = 'female', String? id}) => {
  'name': name,
  'locale': locale,
  'quality': quality,
  'gender': gender,
  'identifier': id ?? 'com.apple.voice.$quality.$locale.$name',
};

void main() {
  test('iOS: premium beats enhanced beats the compact default', () {
    final voices = [
      ios('Samantha', 'en-US', 'default'),
      ios('Evan', 'en-US', 'enhanced', gender: 'male'),
      ios('Zoe', 'en-US', 'premium'),
      ios('Anna', 'de-DE', 'premium'),
    ];
    expect(VoicePicker.best(voices, 'en-US')!['name'], 'Zoe');
    expect(VoicePicker.best(voices.take(2).toList(), 'en-US')!['name'], 'Evan');
  });

  test('iOS: joke and Eloquence voices are never chosen, even at "default" quality', () {
    final voices = [
      ios('Bubbles', 'en-US', 'default', id: 'com.apple.speech.synthesis.voice.Bubbles'),
      ios('Grandma', 'en-US', 'default', id: 'com.apple.eloquence.en-US.Grandma'),
      ios('Samantha', 'en-US', 'default'),
    ];
    expect(VoicePicker.best(voices, 'en-US')!['name'], 'Samantha');
    expect(VoicePicker.best(voices.take(2).toList(), 'en-US'), isNull, reason: 'platform default is no worse');
  });

  test('same quality: a warm, liked voice first', () {
    final voices = [
      ios('Fred', 'en-US', 'enhanced', gender: 'male'),
      ios('Ava', 'en-US', 'enhanced'),
      ios('Nicky', 'en-US', 'enhanced'),
    ];
    expect(VoicePicker.best(voices, 'en-US')!['name'], 'Ava');
  });

  test('locale: exact first, then the same language; Android underscores are fine', () {
    final voices = [ios('Daniel', 'en-GB', 'enhanced', gender: 'male'), ios('Ava', 'en-US', 'premium')];
    expect(VoicePicker.best(voices, 'en-GB')!['name'], 'Daniel');
    expect(VoicePicker.best([voices[1]], 'en-GB')!['name'], 'Ava');
    expect(VoicePicker.best(voices, 'ur-PK'), isNull);
    expect(
      VoicePicker.best([
        {'name': 'ur-pk-x-cfn-local', 'locale': 'ur_PK', 'quality': 'high', 'network_required': '0', 'features': ''},
      ], 'ur-PK')!['name'],
      'ur-pk-x-cfn-local',
    );
  });

  test('Android: an offline voice beats a better one that needs the network; missing data is skipped', () {
    final voices = [
      {
        'name': 'de-de-x-deb-network',
        'locale': 'de-DE',
        'quality': 'very high',
        'network_required': '1',
        'features': '',
      },
      {'name': 'de-de-x-dea-local', 'locale': 'de-DE', 'quality': 'high', 'network_required': '0', 'features': ''},
      {
        'name': 'de-de-x-nfh-local',
        'locale': 'de-DE',
        'quality': 'very high',
        'network_required': '0',
        'features': 'notInstalled',
      },
    ];
    expect(VoicePicker.best(voices, 'de-DE')!['name'], 'de-de-x-dea-local');
  });
}
