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
