import 'package:flutter_test/flutter_test.dart';
import 'package:record/record.dart';
import 'package:tinla/data/datasources/audio_format.dart';
import 'package:tinla/data/datasources/record_package_recorder_gateway.dart';

void main() {
  test('the real recorder config is PCM16, 44100 Hz, mono, plain mic with all processing off', () {
    final config = buildRecordConfig(
      sampleRate: micSampleRate,
      channelCount: 1,
    );

    expect(config.encoder, AudioEncoder.pcm16bits);
    expect(config.sampleRate, 44100);
    expect(config.numChannels, 1);
    expect(config.androidConfig.audioSource, AndroidAudioSource.mic);
    expect(config.echoCancel, isFalse);
    expect(config.autoGain, isFalse);
    expect(config.noiseSuppress, isFalse);
  });
}
