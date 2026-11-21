import 'dart:async';
import 'dart:typed_data';

import 'package:tinla/domain/entities/pitch_reading.dart';
import 'package:tinla/domain/repositories/audio_input_repository.dart';
import 'package:tinla/domain/services/pitch_detector.dart';

/// Audio input driven by the test: [emit] pushes a window carrying [frequency].
class FakeAudioInputRepository implements AudioInputRepository {
  StreamController<Float32List>? _controller;
  var cancelCount = 0;
  var windowsCallCount = 0;

  bool get isListening => _controller?.hasListener ?? false;

  /// Pushes one window whose first sample encodes the frequency (0 means silence).
  void emit(double frequency) =>
      _controller!.add(Float32List.fromList([frequency]));

  /// Pushes a raw window, for tests that care about its level.
  void emitWindow(Float32List window) => _controller!.add(window);

  void emitError(Object error) => _controller!.addError(error);

  void emitMany(double frequency, int count) {
    for (var i = 0; i < count; i++) {
      emit(frequency);
    }
  }

  @override
  Stream<Float32List> windows() {
    windowsCallCount++;
    _controller = StreamController<Float32List>(onCancel: () => cancelCount++);
    return _controller!.stream;
  }

  @override
  Future<void> stop() async {}
}

/// Decodes the frequency from the first sample; 0 yields no pitch.
class FakePitchDetector implements PitchDetector {
  @override
  Future<PitchReading?> detect(Float32List samples, int sampleRate) async {
    final frequency = samples[0].toDouble();
    if (frequency == 0) return null;
    return PitchReading(frequency: frequency, clarity: 0.95, level: 0.5);
  }
}
