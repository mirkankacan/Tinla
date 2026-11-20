import 'dart:typed_data';

/// Thin seam over the platform recorder so the repository is testable.
abstract interface class RecorderGateway {
  /// Starts capturing and returns raw little-endian PCM16 bytes; throws if capture cannot start.
  Future<Stream<Uint8List>> startPcm16Stream({
    required int sampleRate,
    required int channelCount,
  });

  /// Stops capturing and releases the microphone.
  Future<void> stop();
}
