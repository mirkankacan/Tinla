import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tinla/data/datasources/yin_pitch_detector.dart';

import '../support/synth.dart';

/// Skipped by default. Run with `YIN_BENCHMARK=1 flutter test <this file>`.
void main() {
  const window = 4096;
  const sampleRate = 44100;
  const runs = 200;
  final skipReason = Platform.environment['YIN_BENCHMARK'] == null
      ? 'set YIN_BENCHMARK=1 to run'
      : null;

  Future<double> averageMilliseconds(Float32List samples) async {
    final detector = YinPitchDetector();
    for (var warmup = 0; warmup < 10; warmup++) {
      await detector.detect(samples, sampleRate);
    }
    final stopwatch = Stopwatch()..start();
    for (var run = 0; run < runs; run++) {
      await detector.detect(samples, sampleRate);
    }
    stopwatch.stop();
    return stopwatch.elapsedMicroseconds / 1000 / runs;
  }

  final random = Random(42);
  final inputs = <String, Float32List>{
    'sine 110 Hz': synthTone(frequency: 110, sampleCount: window),
    'silence': Float32List(window),
    'white noise': Float32List.fromList(
      List<double>.generate(window, (_) => (random.nextDouble() * 2 - 1) * 0.3),
    ),
  };

  for (final entry in inputs.entries) {
    test('benchmark ${entry.key}', () async {
      final milliseconds = await averageMilliseconds(entry.value);
      // ignore: avoid_print
      print('BENCH ${entry.key}: ${milliseconds.toStringAsFixed(3)} ms/detect');
    }, skip: skipReason);
  }
}
