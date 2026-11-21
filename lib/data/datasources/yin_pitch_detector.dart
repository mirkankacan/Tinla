import 'dart:math';
import 'dart:typed_data';

import '../../domain/entities/pitch_reading.dart';
import '../../domain/services/pitch_detector.dart';
import '../../domain/services/pitch_smoother.dart'
    show maxFrequency, minFrequency;

/// Absolute YIN threshold: the first lag whose normalized difference falls
/// below it is taken as the period.
const double _yinThreshold = 0.15;

/// Windows with a lower RMS than this carry no usable pitch information.
const double _silenceRms = 1e-6;

/// YIN pitch detection (de Cheveigné and Dubnov, 2002) with bounded lags.
///
/// Per window it computes the squared difference function over a fixed
/// integration length `W = window - tauMax`, normalizes it into the
/// cumulative mean normalized difference (CMND), takes the first lag under
/// [_yinThreshold] and walks down to that dip's local minimum, then refines
/// the lag with parabolic interpolation. The frequency is `sampleRate / lag`.
/// When no lag passes the threshold the global CMND minimum is used and
/// `clarity = 1 - cmnd`, so the smoother's clarity gate rejects it.
///
/// Lags are limited to `tauMin = floor(sampleRate / 1000)` (the highest
/// accepted frequency) up to `tauMax = ceil(sampleRate / 55) + 1` (lowest
/// accepted frequency plus one lag for interpolation), never above half the
/// window. The search stops as soon as the first dip is resolved, so clean
/// tones cost a fraction of the worst case (noise, about `tauMax * W`
/// multiply-adds). All working memory is preallocated and reused.
class YinPitchDetector implements PitchDetector {
  Float64List _signal = Float64List(0);
  Float64List _normalized = Float64List(0);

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
    return _estimate(samples, sampleRate);
  }

  PitchReading? _estimate(Float32List samples, int sampleRate) {
    final length = samples.length;
    if (_signal.length != length) {
      _signal = Float64List(length);
      _normalized = Float64List(length ~/ 2 + 2);
    }
    final signal = _signal;
    var sumOfSquares = 0.0;
    for (var index = 0; index < length; index++) {
      final sample = samples[index];
      signal[index] = sample;
      sumOfSquares += sample * sample;
    }
    final level = sqrt(sumOfSquares / length);
    if (level < _silenceRms) {
      return null;
    }

    final tauMin = max(2, (sampleRate / maxFrequency).floor());
    final tauMax = min((sampleRate / minFrequency).ceil() + 1, length ~/ 2);
    final integrationLength = length - tauMax;
    final normalized = _normalized;

    normalized[0] = 1.0;
    var runningSum = 0.0;
    var chosenLag = -1;
    var bestLag = tauMin;
    var bestValue = double.infinity;

    for (var lag = 1; lag <= tauMax; lag++) {
      var difference = 0.0;
      final end = integrationLength;
      for (var index = 0; index < end; index++) {
        final delta = signal[index] - signal[index + lag];
        difference += delta * delta;
      }
      runningSum += difference;
      final value = runningSum == 0 ? 1.0 : difference * lag / runningSum;
      normalized[lag] = value;
      if (lag < tauMin) {
        continue;
      }
      if (value < bestValue) {
        bestValue = value;
        bestLag = lag;
      }
      if (chosenLag < 0) {
        if (value < _yinThreshold) {
          chosenLag = lag;
        }
      } else if (value < normalized[chosenLag]) {
        chosenLag = lag;
      } else {
        // The dip passed its local minimum: the period is resolved.
        break;
      }
    }

    final lag = chosenLag >= 0 ? chosenLag : bestLag;
    final value = normalized[lag];
    final refinedLag = _interpolate(lag, tauMax);
    return PitchReading(
      frequency: sampleRate / refinedLag,
      clarity: (1.0 - value).clamp(0.0, 1.0),
      level: level,
    );
  }

  /// Parabolic interpolation of the CMND minimum around [lag].
  double _interpolate(int lag, int tauMax) {
    if (lag < 2 || lag >= tauMax) {
      return lag.toDouble();
    }
    final before = _normalized[lag - 1];
    final center = _normalized[lag];
    final after = _normalized[lag + 1];
    final denominator = before - 2 * center + after;
    if (denominator <= 0) {
      return lag.toDouble();
    }
    return lag + 0.5 * (before - after) / denominator;
  }
}
