import 'dart:math';
import 'dart:typed_data';

/// Root mean square of [samples], or 0 for an empty window.
double rootMeanSquare(Float32List samples) {
  if (samples.isEmpty) return 0;
  var sumOfSquares = 0.0;
  for (final sample in samples) {
    sumOfSquares += sample * sample;
  }
  return sqrt(sumOfSquares / samples.length);
}
