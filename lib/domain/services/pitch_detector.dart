import 'dart:typed_data';

import '../entities/pitch_reading.dart';

/// Estimates the fundamental frequency of one audio window.
abstract interface class PitchDetector {
  /// [samples] are floats in [-1, 1]. Returns null when no pitch is found.
  Future<PitchReading?> detect(Float32List samples, int sampleRate);
}
