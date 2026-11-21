import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tinla/data/datasources/audio_done_feedback.dart';
import 'package:tinla/domain/services/done_feedback.dart';

class _FakePlayer implements ChimePlayer {
  _FakePlayer(this.log, {this.configureFailure, this.gate});

  final List<String> log;
  final Object? configureFailure;
  final Completer<void>? gate;

  @override
  Future<void> configure() async {
    log.add('configure');
    await gate?.future;
    final failure = configureFailure;
    if (failure != null) throw failure;
  }

  @override
  Future<void> play() async => log.add('play');

  @override
  Future<void> dispose() async => log.add('dispose');
}

/// Models SoundPool: a finished stream keeps its id, so `resume` replays
/// nothing until `stop` has dropped it.
/// Models audioplayers_android 5.3.0: with the default release mode a native
/// `stop()` (also the one on completion) releases the player for good, after
/// which `resume()` plays nothing; `ReleaseMode.stop` only stops and rewinds.
class _FakeVoice implements SoundVoice {
  int sounded = 0;
  bool _hasStream = false;
  bool _keepAfterStop = false;
  bool _released = false;
  final calls = <String>[];

  @override
  Future<void> setContext(AudioContext context) async => calls.add('context');

  @override
  Future<void> setLowLatency() async => calls.add('mode');

  @override
  Future<void> keepAfterStop() async {
    calls.add('keep');
    _keepAfterStop = true;
  }

  @override
  Future<void> load(String asset) async => calls.add('load');

  @override
  Future<void> stop() async {
    calls.add('stop');
    _hasStream = false;
    if (!_keepAfterStop) _released = true;
  }

  @override
  Future<void> resume() async {
    calls.add('resume');
    if (_released || _hasStream) return;
    _hasStream = true;
    sounded++;
  }

  @override
  Future<void> dispose() async => calls.add('dispose');
}

void main() {
  group('AudioplayersChimePlayer', () {
    test('configures context, mode, release mode and asset in that order', () async {
      final voice = _FakeVoice();
      await AudioplayersChimePlayer(voice).configure();
      expect(voice.calls, ['context', 'mode', 'keep', 'load']);
    });

    test(
      'every play sounds the chime again, after it finished or not',
      () async {
        final voice = _FakeVoice();
        final player = AudioplayersChimePlayer(voice);
        await player.configure();
        await player.play();
        await player.play(); // finished stream
        await player.play(); // possibly still running
        expect(voice.sounded, 3);
      },
    );
  });

  group('AudioDoneFeedback', () {
    test('plays the chime and the haptic pulse together', () async {
      final log = <String>[];
      final feedback = AudioDoneFeedback(
        createPlayer: () => _FakePlayer(log),
        pulse: () async => log.add('pulse'),
      );
      await feedback.play();
      expect(log, containsAll(['configure', 'play', 'pulse']));
    });

    test('prepare configures once; later plays reuse the player', () async {
      final log = <String>[];
      final feedback = AudioDoneFeedback(
        createPlayer: () => _FakePlayer(log),
        pulse: () async {},
      );
      await feedback.prepare();
      await feedback.play();
      await feedback.play();
      expect(log.where((entry) => entry == 'configure'), hasLength(1));
      expect(log.where((entry) => entry == 'play'), hasLength(2));
    });

    test('concurrent first calls share one configuration', () async {
      final log = <String>[];
      final gate = Completer<void>();
      final feedback = AudioDoneFeedback(
        createPlayer: () => _FakePlayer(log, gate: gate),
        pulse: () async {},
      );
      final first = feedback.play();
      final second = feedback.play();
      gate.complete();
      await Future.wait([first, second]);
      expect(log.where((entry) => entry == 'configure'), hasLength(1));
      expect(log.where((entry) => entry == 'play'), hasLength(2));
    });

    test(
      'a failed configuration is disposed and retried, never played',
      () async {
        final log = <String>[];
        var attempts = 0;
        final feedback = AudioDoneFeedback(
          createPlayer: () => _FakePlayer(
            log,
            configureFailure: ++attempts == 1 ? StateError('context') : null,
          ),
          pulse: () async {},
        );
        await expectLater(feedback.play(), throwsStateError);
        expect(log, ['configure', 'dispose']);
        log.clear();
        await feedback.play();
        expect(log, ['configure', 'play']);
      },
    );

    test('a failing chime propagates and the pulse still runs', () async {
      final log = <String>[];
      final feedback = AudioDoneFeedback(
        createPlayer: () => _FakePlayer(log, configureFailure: StateError('x')),
        pulse: () async => log.add('pulse'),
      );
      await expectLater(feedback.play(), throwsStateError);
      expect(log, contains('pulse'));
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
}
