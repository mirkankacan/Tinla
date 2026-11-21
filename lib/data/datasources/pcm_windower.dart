import 'dart:async';
import 'dart:typed_data';

import 'audio_format.dart';

const double _int16Scale = 32768;
const int _int16Range = 65536;
const int _int16SignThreshold = 32768;

/// Cuts little-endian PCM16 [chunks] into [windowSize]-sample windows of floats
/// in [-1, 1), advancing by [hopSize] samples.
///
/// Chunks may split a 2-byte sample; the dangling byte is carried over. Memory
/// is bounded by one window. Each emitted list is a fresh copy. A partial
/// window at the end of the source is dropped. Source errors are forwarded as
/// stream errors. Cancelling the output cancels the source immediately (an
/// `async*` generator would not: it only reacts to cancel at its next yield).
Stream<Float32List> windowPcm16(Stream<Uint8List> chunks) {
  late final StreamController<Float32List> controller;
  StreamSubscription<Uint8List>? subscription;
  final buffer = Float32List(windowSize);
  var filled = 0;
  int? lowByte;

  void addChunk(Uint8List chunk) {
    for (final byte in chunk) {
      if (lowByte == null) {
        lowByte = byte;
        continue;
      }
      var sample = lowByte! | (byte << 8);
      if (sample >= _int16SignThreshold) sample -= _int16Range;
      lowByte = null;
      buffer[filled++] = sample / _int16Scale;

      if (filled == windowSize) {
        controller.add(Float32List.fromList(buffer));
        // setRange handles the overlapping (memmove-style) copy correctly.
        buffer.setRange(0, windowSize - hopSize, buffer, hopSize);
        filled = windowSize - hopSize;
      }
    }
  }

  controller = StreamController<Float32List>(
    onListen: () {
      subscription = chunks.listen(
        addChunk,
        onError: controller.addError,
        onDone: controller.close,
      );
    },
    onPause: () => subscription?.pause(),
    onResume: () => subscription?.resume(),
    onCancel: () => subscription?.cancel(),
  );
  return controller.stream;
}
