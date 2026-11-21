import '../repositories/audio_input_repository.dart';
import '../services/pitch_detector.dart';
import '../services/signal_level.dart';
import '../services/pitch_smoother.dart';

/// Turns microphone windows into a smoothed frequency stream.
class ListenToPitch {
  ListenToPitch(
    this._input,
    this._detector, {
    required this.sampleRate,
    this.acquisitionFrames = defaultAcquisitionFrames,
  });

  final AudioInputRepository _input;
  final PitchDetector _detector;

  /// Sample rate of the windows, in Hz.
  final int sampleRate;

  /// Stable frames the smoother needs before it emits a pitch.
  final int acquisitionFrames;

  /// Starts capture on first listen. Emits the smoothed frequency, or null when
  /// there is no usable pitch. Cancelling the stream stops the input.
  Stream<double?> call() {
    final smoother = PitchSmoother(acquisitionFrames: acquisitionFrames);
    return _input.windows().asyncMap((window) async {
      final reading = await _detector.detect(window, sampleRate);
      // Unpitched windows carry no reading but still show the room level.
      return smoother.add(
        reading,
        level: reading == null ? rootMeanSquare(window) : null,
      );
    });
  }
}
