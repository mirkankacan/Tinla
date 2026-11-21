import 'dart:typed_data';

import 'package:record/record.dart';

import 'recorder_gateway.dart';

/// Builds the `record` configuration for raw PCM16 capture.
///
/// Source choice: plain `mic` with echo cancel, auto gain and noise
/// suppression off. Measured on a Xiaomi (Android 16) with the same plucks:
/// `unprocessed` peaks at RMS 0.020 (noise floor 0.77e-3, peak/floor 25),
/// `mic` at 0.341 (floor 1.59e-3, peak/floor 215), `camcorder` at 0.329
/// (floor 9.65e-3, peak/floor 34). `mic` + AGC + noise suppression pumps the
/// amplitude, so processing stays off. `unprocessed` is about 17x quieter
/// here with 8x worse signal-to-noise, so a ringing string fell under the
/// detector sooner. The level gate is relative to the tracked noise floor
/// because `mic`'s floor is above any sensible absolute threshold.
RecordConfig buildRecordConfig({
  required int sampleRate,
  required int channelCount,
}) {
  return RecordConfig(
    encoder: AudioEncoder.pcm16bits,
    sampleRate: sampleRate,
    numChannels: channelCount,
    echoCancel: false,
    autoGain: false,
    noiseSuppress: false,
    androidConfig: const AndroidRecordConfig(
      audioSource: AndroidAudioSource.mic,
    ),
  );
}

/// [RecorderGateway] backed by the `record` package.
class RecordPackageRecorderGateway implements RecorderGateway {
  RecordPackageRecorderGateway([AudioRecorder? recorder])
    : _recorder = recorder ?? AudioRecorder();

  final AudioRecorder _recorder;

  @override
  Future<Stream<Uint8List>> startPcm16Stream({
    required int sampleRate,
    required int channelCount,
  }) {
    return _recorder.startStream(
      buildRecordConfig(sampleRate: sampleRate, channelCount: channelCount),
    );
  }

  @override
  Future<void> stop() => _recorder.stop();
}
