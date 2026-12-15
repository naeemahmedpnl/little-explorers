import 'dart:math' as math;
import 'dart:typed_data';

import 'audio_service.dart';

/// Builds the sound effects in code as small 16-bit mono WAV files, so the app
/// needs no audio assets. Each note is a soft sine with a quick fade in and a
/// longer fade out, which keeps the sounds gentle for young children.
abstract final class ToneSynth {
  static const sampleRate = 22050;

  /// (frequency in Hz, length in seconds) for each note of an effect.
  static const _notes = <SoundEffect, List<(double, double)>>{
    // Rising major third: bright and happy.
    SoundEffect.correct: [(659.25, .11), (987.77, .2)],
    // Two soft low notes: "try again", never harsh.
    SoundEffect.wrong: [(392.0, .12), (329.63, .2)],
    // Little fanfare: C E G C.
    SoundEffect.complete: [(523.25, .12), (659.25, .12), (783.99, .12), (1046.5, .32)],
  };

  static Uint8List wav(SoundEffect effect, {double volume = .35}) {
    final samples = <int>[];
    for (final (freq, seconds) in _notes[effect]!) {
      final n = (seconds * sampleRate).round();
      final attack = (0.01 * sampleRate).round();
      for (var i = 0; i < n; i++) {
        final env = i < attack ? i / attack : math.pow(1 - (i - attack) / (n - attack), 2).toDouble();
        final t = i / sampleRate;
        // A quiet octave overtone makes the tone rounder than a bare sine.
        final s = math.sin(2 * math.pi * freq * t) + .25 * math.sin(4 * math.pi * freq * t);
        samples.add((s / 1.25 * env * volume * 32767).round().clamp(-32768, 32767));
      }
    }
    return _encode(samples);
  }

  static Uint8List _encode(List<int> samples) {
    final dataBytes = samples.length * 2;
    final b = ByteData(44 + dataBytes);
    void ascii(int offset, String s) {
      for (var i = 0; i < s.length; i++) {
        b.setUint8(offset + i, s.codeUnitAt(i));
      }
    }

    ascii(0, 'RIFF');
    b.setUint32(4, 36 + dataBytes, Endian.little);
    ascii(8, 'WAVE');
    ascii(12, 'fmt ');
    b.setUint32(16, 16, Endian.little); // PCM chunk size
    b.setUint16(20, 1, Endian.little); // PCM format
    b.setUint16(22, 1, Endian.little); // mono
    b.setUint32(24, sampleRate, Endian.little);
    b.setUint32(28, sampleRate * 2, Endian.little); // byte rate
    b.setUint16(32, 2, Endian.little); // block align
    b.setUint16(34, 16, Endian.little); // bits per sample
    ascii(36, 'data');
    b.setUint32(40, dataBytes, Endian.little);
    for (var i = 0; i < samples.length; i++) {
      b.setInt16(44 + i * 2, samples[i], Endian.little);
    }
    return b.buffer.asUint8List();
  }
}
