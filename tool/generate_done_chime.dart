// Generates assets/sounds/done_chime.wav: a two-note rising chime (E5 then A5).
//
// Synthesised from scratch with sine waves, so the asset contains no
// third-party material and is covered by the project's own licence.
// Deterministic: the same script always writes the same bytes.
//
// Run from the repo root: dart run tool/generate_done_chime.dart
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

const _sampleRate = 44100;
const _peak = 0.5;
const _attackSeconds = 0.008;
const _noteSeconds = 0.14;
const _noteStarts = [0.0, 0.11];
const _noteFrequencies = [659.2551, 880.0]; // E5, A5
const _totalSeconds = 0.28;
const _decayPerSecond = 9.0;
const _harmonicGain = 0.25;
const _fadeOutSeconds = 0.03;

void main() {
  final length = (_totalSeconds * _sampleRate).round();
  final samples = List<double>.filled(length, 0);
  for (var note = 0; note < _noteFrequencies.length; note++) {
    final startSample = (_noteStarts[note] * _sampleRate).round();
    final noteLength = (_noteSeconds * _sampleRate).round();
    for (var i = 0; i < noteLength && startSample + i < length; i++) {
      final t = i / _sampleRate;
      final attack = math.min(1.0, t / _attackSeconds);
      final fadeOut = math.min(1.0, (_noteSeconds - t) / _fadeOutSeconds);
      final envelope = attack * math.exp(-_decayPerSecond * t) * fadeOut;
      final phase = 2 * math.pi * _noteFrequencies[note] * t;
      samples[startSample + i] +=
          envelope * (math.sin(phase) + _harmonicGain * math.sin(2 * phase));
    }
  }
  final maxAbs = samples.map((s) => s.abs()).reduce(math.max);
  final scale = _peak / maxAbs;
  final data = ByteData(length * 2);
  for (var i = 0; i < length; i++) {
    data.setInt16(i * 2, (samples[i] * scale * 32767).round(), Endian.little);
  }
  File('assets/sounds/done_chime.wav').writeAsBytesSync(_wav(data));
}

Uint8List _wav(ByteData pcm) {
  final header = ByteData(44);
  void tag(int offset, String text) {
    for (var i = 0; i < text.length; i++) {
      header.setUint8(offset + i, text.codeUnitAt(i));
    }
  }

  tag(0, 'RIFF');
  header.setUint32(4, 36 + pcm.lengthInBytes, Endian.little);
  tag(8, 'WAVE');
  tag(12, 'fmt ');
  header.setUint32(16, 16, Endian.little);
  header.setUint16(20, 1, Endian.little); // PCM
  header.setUint16(22, 1, Endian.little); // mono
  header.setUint32(24, _sampleRate, Endian.little);
  header.setUint32(28, _sampleRate * 2, Endian.little);
  header.setUint16(32, 2, Endian.little);
  header.setUint16(34, 16, Endian.little);
  tag(36, 'data');
  header.setUint32(40, pcm.lengthInBytes, Endian.little);
  return Uint8List.fromList([
    ...header.buffer.asUint8List(),
    ...pcm.buffer.asUint8List(),
  ]);
}
