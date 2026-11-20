import 'dart:typed_data';

import 'package:record/record.dart';

import 'recorder_gateway.dart';

/// Builds the `record` configuration for raw PCM16 capture.
///
/// Source choice: `unprocessed` is the least-processed Android source (no AGC,
/// no noise suppression). This package version has no per-device fallback, so a
/// device without unprocessed support would fail at start; `voiceRecognition`
/// would be the next-best source if that shows up on real hardware. Echo
/// cancel, auto gain and noise suppression are off so the pitch detector sees
/// the raw signal.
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
      audioSource: AndroidAudioSource.unprocessed,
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
