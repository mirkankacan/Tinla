import 'dart:math';
import 'dart:typed_data';

import 'package:pitch_detector_dart/pitch_detector.dart' as yin;

import '../../domain/entities/pitch_reading.dart';
import '../../domain/services/pitch_detector.dart';
import '../../domain/services/pitch_smoother.dart' show minFrequency;

/// YIN pitch detection backed by `pitch_detector_dart`.
///
/// The package fixes the YIN threshold at 0.20 and scans lags up to half the
/// window, which covers 55 Hz for any window of at least two periods.
class YinPitchDetector implements PitchDetector {
  yin.PitchDetector? _engine;
  int _engineSampleRate = 0;
  int _engineWindow = 0;

  @override
  Future<PitchReading?> detect(Float32List samples, int sampleRate) async {
    if (samples.isEmpty) {
      throw ArgumentError.value(samples, 'samples', 'must not be empty');
    }
    if (sampleRate <= 0) {
      throw ArgumentError.value(sampleRate, 'sampleRate', 'must be positive');
    }
    final minimumLength = (2 * sampleRate / minFrequency).ceil();
    if (samples.length < minimumLength) {
      throw ArgumentError.value(
        samples.length,
        'samples',
        'window needs at least $minimumLength samples '
            '(two periods of $minFrequency Hz at $sampleRate Hz)',
      );
    }

    final result = await _engineFor(samples.length, sampleRate)
        .getPitchFromFloatBuffer(samples);
    if (!result.pitched) {
      return null;
    }
    return PitchReading(
      frequency: result.pitch,
      clarity: result.probability,
      level: _rms(samples),
    );
  }

  yin.PitchDetector _engineFor(int window, int sampleRate) {
    final cached = _engine;
    if (cached != null &&
        _engineWindow == window &&
        _engineSampleRate == sampleRate) {
      return cached;
    }
    _engineWindow = window;
    _engineSampleRate = sampleRate;
    return _engine = yin.PitchDetector(
      audioSampleRate: sampleRate.toDouble(),
      bufferSize: window,
    );
  }

  static double _rms(Float32List samples) {
    var sumOfSquares = 0.0;
    for (final sample in samples) {
      sumOfSquares += sample * sample;
    }
    return sqrt(sumOfSquares / samples.length);
  }
}
