import 'dart:io';

import 'package:audioplayers/audioplayers.dart';

import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tinla/data/datasources/audio_done_feedback.dart';
import 'package:tinla/data/datasources/wakelock_screen_awake_policy.dart';
import 'package:tinla/domain/services/done_feedback.dart';

void main() {
  group('AudioDoneFeedback', () {
    test('plays the chime and the haptic pulse together', () async {
      final calls = <String>[];
      final feedback = AudioDoneFeedback(
        playChime: () async => calls.add('chime'),
        pulse: () async => calls.add('pulse'),
      );
      await feedback.play();
      expect(calls, unorderedEquals(['chime', 'pulse']));
    });

    test('a failing chime propagates and the pulse still runs', () async {
      final calls = <String>[];
      final feedback = AudioDoneFeedback(
        playChime: () async => throw StateError('no output'),
        pulse: () async => calls.add('pulse'),
      );
      await expectLater(feedback.play(), throwsStateError);
      expect(calls, ['pulse']);
    });

    test('the player context takes no audio focus and marks a UI sound', () {
      final android = doneChimeAudioContext.android;
      expect(android.audioFocus, AndroidAudioFocus.none);
      expect(android.usageType, AndroidUsageType.assistanceSonification);
      expect(android.contentType, AndroidContentType.sonification);
    });

    test('the bundled chime is a mono 16-bit WAV matching its duration', () {
      final bytes = File('assets/$doneChimeAsset').readAsBytesSync();
      final header = bytes.buffer.asByteData();
      expect(String.fromCharCodes(bytes.sublist(0, 4)), 'RIFF');
      expect(header.getUint16(22, Endian.little), 1);
      expect(header.getUint16(34, Endian.little), 16);
      final sampleRate = header.getUint32(24, Endian.little);
      final seconds = header.getUint32(40, Endian.little) / 2 / sampleRate;
      expect(seconds * 1000, closeTo(doneChimeDuration.inMilliseconds, 1));
    });
  });

  group('WakelockScreenAwakePolicy', () {
    test('keepAwake and release toggle the wakelock', () async {
      final toggles = <bool>[];
      final policy = WakelockScreenAwakePolicy(
        toggle: ({required enable}) async => toggles.add(enable),
      );
      await policy.keepAwake();
      await policy.release();
      expect(toggles, [true, false]);
    });
  });
}
