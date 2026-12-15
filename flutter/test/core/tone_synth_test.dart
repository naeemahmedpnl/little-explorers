import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:little_explorers/core/audio/audio_service.dart';
import 'package:little_explorers/core/audio/tone_synth.dart';

void main() {
  test('each sound effect is a valid 16-bit mono WAV', () {
    for (final effect in SoundEffect.values) {
      final bytes = ToneSynth.wav(effect);
      final b = ByteData.sublistView(bytes);
      expect(String.fromCharCodes(bytes.sublist(0, 4)), 'RIFF');
      expect(String.fromCharCodes(bytes.sublist(8, 12)), 'WAVE');
      expect(b.getUint16(22, Endian.little), 1, reason: 'mono');
      expect(b.getUint32(24, Endian.little), ToneSynth.sampleRate);
      expect(b.getUint32(40, Endian.little), bytes.length - 44);
      // Short and gentle: under one second, never clipping.
      expect((bytes.length - 44) / 2 / ToneSynth.sampleRate, lessThan(1));
      var peak = 0;
      for (var i = 44; i < bytes.length; i += 2) {
        peak = b.getInt16(i, Endian.little).abs() > peak ? b.getInt16(i, Endian.little).abs() : peak;
      }
      expect(peak, inInclusiveRange(1000, 32767 ~/ 2));
    }
  });
}
