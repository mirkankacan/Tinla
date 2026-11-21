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
    expect(reading == null || reading.level < minLevel, isTrue);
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
