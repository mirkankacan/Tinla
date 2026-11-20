import 'dart:typed_data';

/// Source of microphone audio windows for pitch analysis.
abstract interface class AudioInputRepository {
  /// Starts capture on first listen and emits 4096-sample windows (50% overlap) of floats in [-1, 1]; cancelling the subscription stops capture; a stream error means capture failed; throws [StateError] if a stream is already active.
  Stream<Float32List> windows();

  /// Stops capture and closes the active stream; safe to call when nothing is active.
  Future<void> stop();
}
