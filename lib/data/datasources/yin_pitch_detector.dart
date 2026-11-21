import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show visibleForTesting;

import '../../domain/entities/pitch_reading.dart';
import '../../domain/services/pitch_detector.dart';
import '../../domain/services/pitch_smoother.dart'
    show maxFrequency, minFrequency;

/// Absolute YIN threshold: the first lag whose normalized difference falls
/// below it is taken as the period.
const double _yinThreshold = 0.15;

/// How much lower the CMND at twice the chosen lag must be to prefer it.
///
/// A pure tone has near-equal CMND at tau and 2 tau, so it keeps tau. A
/// decaying low string whose 2nd harmonic dominates has a clearly deeper dip
/// at 2 tau (its true period).
const double _octaveMargin = 0.01;

/// The CMND at twice the chosen lag must also be below this to be accepted.
const double _octaveThreshold = 0.10;

/// Half-width in lags of the search around twice the chosen lag.
const int _octaveSearchRadius = 2;

/// Windows with a lower RMS than this carry no usable pitch information.
const double _silenceRms = 1e-6;

/// YIN pitch detection (de Cheveigné and Dubnov, 2002) with bounded lags.
///
/// Per window it computes the squared difference function over a fixed
/// integration length `W = window - tauMax`, normalizes it into the
/// cumulative mean normalized difference (CMND), takes the first lag under
/// [_yinThreshold] and walks down to that dip's local minimum, then refines
/// the lag with parabolic interpolation. The frequency is `sampleRate / lag`.
/// When no lag passes the threshold the window is unpitched and the result is
/// null.
///
/// Lags are limited to `tauMin = floor(sampleRate / 1000)` (the highest
/// accepted frequency) up to `tauMax = ceil(sampleRate / 55) + 1` (lowest
/// accepted frequency plus one lag for interpolation), never above half the
/// window. Once the first dip is resolved the loop continues only up to
/// `min(2 * tau + 3, tauMax)` for the octave guard, which inspects the CMND
/// around twice the chosen lag and prefers it when it is clearly deeper, so a
/// decayed fundamental under a strong 2nd harmonic is not read an octave high.
/// High tones therefore stay cheap, while a low tone (tau near 400) costs up
/// to about the worst case, roughly twice the unguarded cost (desktop JIT,
/// 110 Hz sine: 1.7 ms before, 3.2 ms after); noise stays bounded by about
/// `tauMax * W` multiply-adds. The guard is skipped when twice the lag would
/// exceed tauMax, which only happens for a fundamental below 55 Hz; such a
/// tone with a dominant 2nd harmonic reads that harmonic (documented limit).
/// All working memory is preallocated and reused.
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
    var resolved = false;
    var lastLag = tauMax;

    for (var lag = 1; lag <= lastLag; lag++) {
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
      if (resolved) {
        continue;
      }
      if (chosenLag < 0) {
        if (value < _yinThreshold) {
          chosenLag = lag;
        }
      } else if (value < normalized[chosenLag]) {
        chosenLag = lag;
      } else {
        // The dip passed its local minimum: the period is resolved. Keep
        // computing up to the octave guard's search range plus one lag, so
        // the interpolation neighbour of its best lag is always fresh.
        resolved = true;
        lastLag = min(2 * chosenLag + _octaveSearchRadius + 1, tauMax);
      }
    }

    if (chosenLag < 0) {
      return null;
    }
    if (resolved) {
      chosenLag = _octaveGuard(chosenLag, lastLag);
    }
    final lag = chosenLag;
    final value = normalized[lag];
    final refinedLag = lag >= 2 && lag < tauMax
        ? refineLag(lag, normalized[lag - 1], value, normalized[lag + 1])
        : lag.toDouble();
    return PitchReading(
      frequency: sampleRate / refinedLag,
      clarity: (1.0 - value).clamp(0.0, 1.0),
      level: level,
    );
  }

  /// Returns the deepest CMND lag near twice [lag] when clearly better.
  int _octaveGuard(int lag, int lastLag) {
    final normalized = _normalized;
    final first = 2 * lag - _octaveSearchRadius;
    if (first > lastLag) {
      return lag;
    }
    var best = first;
    final last = min(2 * lag + _octaveSearchRadius, lastLag);
    for (var candidate = first + 1; candidate <= last; candidate++) {
      if (normalized[candidate] < normalized[best]) {
        best = candidate;
      }
    }
    final value = normalized[best];
    if (value < _octaveThreshold && value < normalized[lag] - _octaveMargin) {
      return best;
    }
    return lag;
  }

  /// Parabolic interpolation around [lag]; only when the centre is the minimum.
  @visibleForTesting
  static double refineLag(int lag, double before, double center, double after) {
    final denominator = before - 2 * center + after;
    if (center > before || center > after || denominator <= 0) {
      return lag.toDouble();
    }
    return lag + 0.5 * (before - after) / denominator;
  }
}
