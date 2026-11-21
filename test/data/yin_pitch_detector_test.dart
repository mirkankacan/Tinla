import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tinla/data/datasources/yin_pitch_detector.dart';
import 'package:tinla/domain/services/pitch_smoother.dart';

import '../support/synth.dart';

void main() {
  const window = 4096;
  final detector = YinPitchDetector();

  for (final frequency in [82.41, 110.0, 146.83, 196.0, 246.94, 329.63, 108.0]) {
    test('detects a pure $frequency Hz sine within 0.5 Hz', () async {
      final reading = await detector.detect(
        synthTone(frequency: frequency, sampleCount: window),
        44100,
      );
      expect(reading, isNotNull);
      expect(reading!.frequency, closeTo(frequency, 0.5));
      expect(reading.level, closeTo(0.5 / sqrt2, 0.01));
    });
  }

  test('82.41 Hz with strong harmonics reads the fundamental, not the octave',
      () async {
    final reading = await detector.detect(
      synthTone(
        frequency: 82.41,
        sampleCount: window,
        harmonics: const [1.0, 0.9, 0.8, 0.6],
      ),
      44100,
    );
    expect(reading, isNotNull);
    expect(reading!.frequency, closeTo(82.41, 0.5));
  });

  test('all-zero window is unpitched or below the level gate', () async {
    final reading = await detector.detect(Float32List(window), 44100);
    expect(reading == null || reading.level < absoluteMinLevel, isTrue);
  });

  test('white noise is unpitched or below the clarity gate', () async {
    final random = Random(42);
    final noise = Float32List.fromList(
      List<double>.generate(window, (_) => (random.nextDouble() * 2 - 1) * 0.3),
    );
    final reading = await detector.detect(noise, 44100);
    expect(reading == null || reading.clarity < minClarity, isTrue);
  });

  group('bounded-lag YIN', () {
    for (final frequency in [55.0, 1000.0]) {
      test('detects the $frequency Hz edge tone within 0.5 Hz', () async {
        final reading = await YinPitchDetector().detect(
          synthTone(frequency: frequency, sampleCount: window),
          44100,
        );
        expect(reading, isNotNull);
        expect(reading!.frequency, closeTo(frequency, 0.5));
        expect(reading.clarity, greaterThan(minClarity));
      });
    }

    test('196 Hz with a strong 2nd harmonic reads 196, not 392', () async {
      final reading = await YinPitchDetector().detect(
        synthTone(
          frequency: 196,
          sampleCount: window,
          harmonics: const [0.6, 1.0, 0.3],
        ),
        44100,
      );
      expect(reading, isNotNull);
      expect(reading!.frequency, closeTo(196, 0.5));
    });

    test('a low-level 0.02 amplitude tone is still detected', () async {
      final reading = await YinPitchDetector().detect(
        synthTone(frequency: 110, sampleCount: window, amplitude: 0.02),
        44100,
      );
      expect(reading, isNotNull);
      expect(reading!.frequency, closeTo(110, 0.5));
      expect(reading.level, closeTo(0.02 / sqrt2, 0.002));
    });

    test('an amplitude-modulated start is still detected', () async {
      final tone = synthTone(frequency: 146.83, sampleCount: window);
      for (var index = 0; index < 1024; index++) {
        tone[index] = tone[index] * (index / 1024);
      }
      final reading = await YinPitchDetector().detect(tone, 44100);
      expect(reading, isNotNull);
      expect(reading!.frequency, closeTo(146.83, 0.5));
    });

    test('a DC offset does not change the detected frequency', () async {
      final tone = synthTone(frequency: 110, sampleCount: window);
      for (var index = 0; index < tone.length; index++) {
        tone[index] = tone[index] * 0.5 + 0.3;
      }
      final reading = await YinPitchDetector().detect(tone, 44100);
      expect(reading, isNotNull);
      expect(reading!.frequency, closeTo(110, 0.5));
    });

    test('different window sizes and rates on one instance stay correct',
        () async {
      final shared = YinPitchDetector();
      for (final size in [4096, 2048, 8192, 4096, 2048]) {
        final reading = await shared.detect(
          synthTone(frequency: 196, sampleCount: size),
          44100,
        );
        expect(reading, isNotNull, reason: 'window $size');
        expect(reading!.frequency, closeTo(196, 0.5), reason: 'window $size');
      }
      final other = await shared.detect(
        synthTone(frequency: 196, sampleCount: 4096, sampleRate: 22050),
        22050,
      );
      expect(other!.frequency, closeTo(196, 0.5));
    });

    test('repeated calls give identical results', () async {
      final shared = YinPitchDetector();
      final tone = synthTone(frequency: 123.0, sampleCount: window);
      final first = await shared.detect(tone, 44100);
      final second = await shared.detect(tone, 44100);
      expect(second!.frequency, first!.frequency);
      expect(second.clarity, first.clarity);
      expect(second.level, first.level);
    });

    test('a near-zero-energy window is unpitched', () async {
      final tiny = Float32List(window)..fillRange(0, window, 1e-12);
      expect(await YinPitchDetector().detect(tiny, 44100), isNull);
    });
  });

  group('fix round 1', () {
    for (final frequency in [330.0, 147.3]) {
      test('interpolation resolves $frequency Hz within 0.1 Hz', () async {
        final reading = await YinPitchDetector().detect(
          synthTone(frequency: frequency, sampleCount: window),
          44100,
        );
        expect(reading!.frequency, closeTo(frequency, 0.1));
      });
    }

    test('a used instance reads a clean tone exactly like a fresh one',
        () async {
      final random = Random(7);
      final noise = Float32List.fromList(
        List<double>.generate(window, (_) => random.nextDouble() * 0.6 - 0.3),
      );
      final clean = synthTone(frequency: 110, sampleCount: window);
      final used = YinPitchDetector();
      await used.detect(noise, 44100);
      await used.detect(synthTone(frequency: 400, sampleCount: window), 44100);
      final fresh = await YinPitchDetector().detect(clean, 44100);
      final reused = await used.detect(clean, 44100);
      expect(reused!.frequency, closeTo(fresh!.frequency, 1e-9));
      expect(reused.clarity, closeTo(fresh.clarity, 1e-9));
    });

    test('82.41 Hz with a strong 2nd harmonic reads 82.41, not 164.8',
        () async {
      final reading = await YinPitchDetector().detect(
        synthTone(
          frequency: 82.41,
          sampleCount: window,
          harmonics: const [0.6, 1.0, 0.3],
        ),
        44100,
      );
      expect(reading!.frequency, closeTo(82.41, 0.5));
    });

    test('a DC-only window is unpitched', () async {
      final constant = Float32List(window)..fillRange(0, window, 0.4);
      final reading = await YinPitchDetector().detect(constant, 44100);
      expect(reading == null || reading.clarity < minClarity, isTrue);
    });

    test('refineLag ignores a centre that is not the minimum', () {
      expect(YinPitchDetector.refineLag(100, 0.3, 0.5, 0.9), 100.0);
      expect(YinPitchDetector.refineLag(100, 0.9, 0.5, 0.3), 100.0);
      expect(
        YinPitchDetector.refineLag(100, 0.5, 0.1, 0.3),
        closeTo(100 + 0.5 * 0.2 / 0.6, 1e-12),
      );
    });

    test('noise with no dip under the threshold returns null', () async {
      final random = Random(42);
      final noise = Float32List.fromList(
        List<double>.generate(window, (_) => random.nextDouble() - 0.5),
      );
      expect(await YinPitchDetector().detect(noise, 44100), isNull);
    });

    test('a dip between 0.15 and 0.20 is rejected, a cleaner one accepted',
        () async {
      Float32List noisyTone(double noiseAmplitude) {
        final random = Random(3);
        final tone = synthTone(frequency: 110, sampleCount: window);
        for (var index = 0; index < tone.length; index++) {
          tone[index] += (random.nextDouble() * 2 - 1) * noiseAmplitude;
        }
        return tone;
      }

      expect(await YinPitchDetector().detect(noisyTone(0.277), 44100), isNull);
      final clean = await YinPitchDetector().detect(noisyTone(0.05), 44100);
      expect(clean!.frequency, closeTo(110, 1.0));
    });
  });

  group('octave guard', () {
    // Odd harmonics are inverted at half the period, so these read the
    // fundamental even without the guard: regression cases only.
    final regressionHarmonics = <List<double>>[
      [0.25, 1.0, 0.6],
      [0.4, 1.0, 0.2],
      [0.15, 1.0, 0.5, 0.3],
    ];
    // Even harmonics agree at half the period: these need the guard. Weaker
    // fundamentals than this are left to the smoother's octave correction: the
    // guard margin is tuned on real recordings, where a looser margin
    // false-folded a real 110 Hz tone to 55 Hz.
    final weakFundamentals = <List<double>>[
      [0.25, 1.0],
      [0.3, 1.0, 0.0, 0.3],
    ];
    final tooWeakFundamentals = <List<double>>[
      [0.15, 1.0, 0.0, 0.3],
      [0.1, 1.0, 0.0, 0.5, 0.0, 0.2],
    ];
    for (final frequency in [82.41, 110.0]) {
      for (final harmonics in regressionHarmonics) {
        test('regression: $frequency Hz with odd harmonics $harmonics',
            () async {
          final reading = await YinPitchDetector().detect(
            synthTone(
              frequency: frequency,
              sampleCount: window,
              harmonics: harmonics,
            ),
            44100,
          );
          expect(reading!.frequency, closeTo(frequency, 0.5));
        });
      }
      for (final harmonics in weakFundamentals) {
        test('guard: $frequency Hz with harmonics $harmonics reads the '
            'fundamental',
            () async {
          final reading = await YinPitchDetector().detect(
            synthTone(
              frequency: frequency,
              sampleCount: window,
              harmonics: harmonics,
            ),
            44100,
          );
          expect(reading, isNotNull);
          expect(reading!.frequency, closeTo(frequency, 0.5));
        });
      }
    }

    // Real E2 plucks (phone recordings) read 247 Hz, the 3rd harmonic, for
    // the first 0.4 s: the guard also looks at 3 times the chosen lag.
    for (final harmonics in <List<double>>[
      [0.3, 0.0, 1.0],
      [0.4, 0.2, 1.0, 0.1],
    ]) {
      test('guard: 82.41 Hz with dominant 3rd harmonic $harmonics reads the '
          'fundamental',
          () async {
        final reading = await YinPitchDetector().detect(
          synthTone(
            frequency: 82.41,
            sampleCount: window,
            harmonics: harmonics,
          ),
          44100,
        );
        expect(reading!.frequency, closeTo(82.41, 0.5));
      });
    }

    for (final harmonics in tooWeakFundamentals) {
      test('documented limit: 82.41 Hz with harmonics $harmonics reads the '
          'octave (PitchSmoother corrects it)',
          () async {
        final reading = await YinPitchDetector().detect(
          synthTone(
            frequency: 82.41,
            sampleCount: window,
            harmonics: harmonics,
          ),
          44100,
        );
        expect(reading!.frequency, closeTo(2 * 82.41, 1.0));
      });
    }

    for (final frequency in [
      82.41, 110.0, 146.83, 165.0, 196.0, 220.0, 330.0, 1000.0, //
    ]) {
      test('a pure $frequency Hz sine is not folded down', () async {
        final reading = await YinPitchDetector().detect(
          synthTone(frequency: frequency, sampleCount: window),
          44100,
        );
        expect(reading!.frequency, closeTo(frequency, 0.5));
      });
    }

    // Down to a fundamental of 0.35 (about -9 dB under the 2nd harmonic). The
    // guard margin was tightened on real recordings (a loose margin false-folded
    // a real 110 Hz tone), so weaker fundamentals are left to PitchSmoother.
    for (final frequency in [82.41, 110.0]) {
      test('a decaying $frequency Hz fundamental never jumps an octave',
          () async {
        final shared = YinPitchDetector();
        for (var step = 0; step <= 13; step++) {
          final fundamental = 1.0 - step * 0.05;
          final reading = await shared.detect(
            synthTone(
              frequency: frequency,
              sampleCount: window,
              harmonics: [fundamental, 1.0, 0.0, 0.3],
            ),
            44100,
          );
          expect(reading, isNotNull, reason: 'step $step');
          expect(
            reading!.frequency,
            closeTo(frequency, 0.5),
            reason: 'fundamental amplitude $fundamental',
          );
        }
      });
    }

    test('48 kHz weak-fundamental 82.41 Hz reads the fundamental', () async {
      final reading = await YinPitchDetector().detect(
        synthTone(
          frequency: 82.41,
          sampleCount: 4096,
          sampleRate: 48000,
          harmonics: const [0.2, 1.0],
        ),
        48000,
      );
      expect(reading!.frequency, closeTo(82.41, 0.5));
    });

    test('documented limit: a 50 Hz fundamental under a dominant 2nd '
        'harmonic reads 100 Hz (guard range ends at 55 Hz)', () async {
      final reading = await YinPitchDetector().detect(
        synthTone(
          frequency: 50,
          sampleCount: 8192,
          harmonics: const [0.2, 1.0],
        ),
        44100,
      );
      expect(reading!.frequency, closeTo(100, 1.0));
    });

    for (final frequency in [110.0, 146.83]) {
      test('a pure $frequency Hz tone with 1-5% seeded noise is not folded',
          () async {
        for (final noiseAmplitude in [0.01, 0.03, 0.05]) {
          for (var seed = 0; seed < 20; seed++) {
            final random = Random(seed);
            final tone = synthTone(frequency: frequency, sampleCount: window);
            // Band-limited-ish noise: a 4-sample moving average of white noise.
            final white = List<double>.generate(
              window + 3,
              (_) => random.nextDouble() * 2 - 1,
            );
            for (var index = 0; index < window; index++) {
              final smooth = (white[index] +
                      white[index + 1] +
                      white[index + 2] +
                      white[index + 3]) /
                  4;
              tone[index] += smooth * noiseAmplitude * 2;
            }
            final reading = await YinPitchDetector().detect(tone, 44100);
            expect(
              reading!.frequency,
              closeTo(frequency, 1.0),
              reason: 'noise $noiseAmplitude seed $seed',
            );
          }
        }
      });
    }

    test('stale buffer contents never change the result', () async {
      // A slightly inharmonic 2nd partial pushes the folded lag towards the
      // edge of the guard window; the result must not depend on call history.
      Float32List stretched(double stretch) {
        final tone = Float32List(window);
        for (var index = 0; index < window; index++) {
          final time = index / 44100;
          tone[index] = (0.2 * sin(2 * pi * 82.41 * time) +
                  sin(2 * pi * 2 * 82.41 * stretch * time)) *
              0.3;
        }
        return tone;
      }

      final random = Random(5);
      final dirty = Float32List.fromList(
        List<double>.generate(window, (_) => random.nextDouble() - 0.5),
      );
      final other = synthTone(frequency: 300, sampleCount: window);
      for (var step = 0; step <= 40; step++) {
        final tone = stretched(1.0 + step * 0.0005);
        final fresh = await YinPitchDetector().detect(tone, 44100);
        final used = YinPitchDetector();
        await used.detect(step.isEven ? dirty : other, 44100);
        final reused = await used.detect(tone, 44100);
        expect(reused?.frequency, fresh?.frequency, reason: 'step $step');
        expect(reused?.clarity, fresh?.clarity, reason: 'step $step');
      }
    });
  });

  group('argument validation', () {
    test('empty samples throw', () {
      expect(
        () => detector.detect(Float32List(0), 44100),
        throwsArgumentError,
      );
    });

    test('non-positive sample rate throws', () {
      expect(
        () => detector.detect(Float32List(window), 0),
        throwsArgumentError,
      );
    });

    test('a window shorter than two 55 Hz periods throws', () {
      expect(
        () => detector.detect(Float32List(1000), 44100),
        throwsA(
          isA<ArgumentError>().having(
            (error) => error.message,
            'message',
            contains('1604'),
          ),
        ),
      );
    });
  });
}
