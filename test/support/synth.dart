import 'dart:math';
import 'dart:typed_data';

/// Deterministic test tone: [frequency] plus harmonics weighted by
/// [harmonics] (index 0 is the fundamental), scaled so the peak is [amplitude].
Float32List synthTone({
  required double frequency,
  required int sampleCount,
  int sampleRate = 44100,
  List<double> harmonics = const [1.0],
  double amplitude = 0.5,
}) {
  final raw = List<double>.generate(sampleCount, (index) {
    final time = index / sampleRate;
    var sum = 0.0;
    for (var harmonic = 0; harmonic < harmonics.length; harmonic++) {
      sum += harmonics[harmonic] *
          sin(2 * pi * frequency * (harmonic + 1) * time);
    }
    return sum;
  });
  final peak = raw.fold<double>(0, (best, value) => max(best, value.abs()));
  final scale = peak == 0 ? 0.0 : amplitude / peak;
  return Float32List.fromList([for (final value in raw) value * scale]);
}
