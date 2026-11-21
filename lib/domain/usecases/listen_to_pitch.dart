import '../repositories/audio_input_repository.dart';
import '../services/pitch_detector.dart';
import '../services/pitch_smoother.dart';

/// Turns microphone windows into a smoothed frequency stream.
class ListenToPitch {
  ListenToPitch(
    this._input,
    this._detector, {
    required this.sampleRate,
  });

  final AudioInputRepository _input;
  final PitchDetector _detector;
  /// Sample rate of the windows, in Hz.
  final int sampleRate;

  /// Starts capture on first listen. Emits the smoothed frequency, or null when
  /// there is no usable pitch. Cancelling the stream stops the input.
  Stream<double?> call() {
    final smoother = PitchSmoother();
    return _input.windows().asyncMap(
      (window) async =>
          smoother.add(await _detector.detect(window, sampleRate)),
    );
  }
}
