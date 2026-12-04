import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tinla/data/datasources/audio_format.dart';
import 'package:tinla/domain/entities/pitch_reading.dart';
import 'package:tinla/domain/entities/saz_settings.dart';
import 'package:tinla/domain/entities/tuning.dart';
import 'package:tinla/domain/repositories/mic_permission_repository.dart';
import 'package:tinla/domain/repositories/saz_settings_repository.dart';
import 'package:tinla/domain/repositories/tuning_repository.dart';
import 'package:tinla/domain/services/done_feedback.dart';
import 'package:tinla/domain/services/pitch_detector.dart';
import 'package:tinla/domain/services/pitch_smoother.dart';
import 'package:tinla/domain/tunings.dart';
import 'package:tinla/domain/usecases/listen_to_pitch.dart';
import 'package:tinla/presentation/providers.dart';
import 'package:tinla/presentation/tuner_notifier.dart';
import 'package:tinla/presentation/tuner_state.dart';

import '../support/fake_audio.dart';
import '../support/fake_entitlement.dart';

/// Window of [frequency, level]; a frequency of 0 is unpitched.
class _LevelDetector implements PitchDetector {
  @override
  Future<PitchReading?> detect(Float32List samples, int sampleRate) async =>
      samples[0] == 0
      ? null
      : PitchReading(
          frequency: samples[0].toDouble(),
          clarity: 0.95,
          level: samples[1].toDouble(),
        );
}

class _FakeTuningRepository implements TuningRepository {
  String? id;

  @override
  Future<String?> readTuningId() async => id;

  @override
  Future<void> writeTuningId(String id) async => this.id = id;
}

class _FakeSazSettingsRepository implements SazSettingsRepository {
  SazSettings settings = const SazSettings();

  @override
  Future<SazSettings> read() async => settings;

  @override
  Future<void> write(SazSettings settings) async => this.settings = settings;
}

class _FakeMicPermissionRepository implements MicPermissionRepository {
  MicPermissionState result = MicPermissionState.granted;
  Completer<MicPermissionState>? gate;

  @override
  Future<MicPermissionState> request() => gate?.future ?? Future.value(result);

  @override
  Future<void> openSettings() async {}
}

class _FakeDoneFeedback implements DoneFeedback {
  int playCount = 0;
  int prepareCount = 0;
  Object? failure;
  Completer<void>? gate;

  @override
  Future<void> prepare() async => prepareCount++;

  @override
  Future<void> play() async {
    playCount++;
    final error = failure;
    if (error != null) throw error;
    await gate?.future;
  }
}

Tuning _byId(String id) => allTunings.firstWhere((tuning) => tuning.id == id);

void main() {
  late FakeAudioInputRepository input;
  late _FakeTuningRepository tuningRepository;
  late _FakeSazSettingsRepository sazRepository;
  late _FakeMicPermissionRepository permission;
  late _FakeDoneFeedback feedback;
  late Duration now;
  late ProviderContainer container;

  ProviderContainer newContainer({
    int acquisitionFrames = 1,
    PitchDetector? detector,
  }) {
    final created = ProviderContainer(
      overrides: [
        audioInputRepositoryProvider.overrideWithValue(input),
        pitchDetectorProvider.overrideWithValue(FakePitchDetector()),
        // These tests script one frame at a time: skip the acquisition delay.
        listenToPitchProvider.overrideWithValue(
          ListenToPitch(
            input,
            detector ?? FakePitchDetector(),
            sampleRate: micSampleRate,
            acquisitionFrames: acquisitionFrames,
          ),
        ),
        micPermissionRepositoryProvider.overrideWithValue(permission),
        tuningRepositoryProvider.overrideWithValue(tuningRepository),
        sazSettingsRepositoryProvider.overrideWithValue(sazRepository),
        doneFeedbackProvider.overrideWithValue(feedback),
        entitlementRepositoryProvider.overrideWithValue(
          FakeEntitlementRepository(),
        ),
        clockProvider.overrideWithValue(() => now),
        feedbackMuteProvider.overrideWithValue(
          const Duration(milliseconds: 500),
        ),
      ],
    );
    addTearDown(created.dispose);
    return created;
  }

  TunerState readState() => container.read(tunerProvider);
  TunerNotifier controller() => container.read(tunerProvider.notifier);

  Future<void> feed(double frequency, [int count = 1]) async {
    input.emitMany(frequency, count);
    await pumpEventQueue();
  }

  setUp(() {
    input = FakeAudioInputRepository();
    feedback = _FakeDoneFeedback();
    now = Duration.zero;
    tuningRepository = _FakeTuningRepository();
    sazRepository = _FakeSazSettingsRepository();
    permission = _FakeMicPermissionRepository();
    container = newContainer();
  });

  test(
    'granted permission gives Listening, then a 110 Hz frame is Detected',
    () async {
      await controller().start();
      expect(readState(), isA<Listening>());

      await feed(110);
      final state = readState() as Detected;
      expect(state.match.stringIndex, 1);
      expect(state.frequency, closeTo(110, 0.001));
      expect(state.tuning.id, 'standard');
    },
  );

  test('silence after a pitch returns to Listening', () async {
    await controller().start();
    await feed(110, 2);
    await feed(0, 6 + displayHoldFrames);
    expect(readState(), isA<Listening>());
  });

  test(
    'denied permission is PermissionRequired(permanentlyDenied: false)',
    () async {
      permission.result = MicPermissionState.denied;
      await controller().start();
      final state = readState() as PermissionRequired;
      expect(state.permanentlyDenied, isFalse);
      expect(input.windowsCallCount, 0);
    },
  );

  test('permanently denied permission sets the flag', () async {
    permission.result = MicPermissionState.permanentlyDenied;
    await controller().start();
    expect((readState() as PermissionRequired).permanentlyDenied, isTrue);
  });

  test('start twice cancels the first stream and listens once', () async {
    final notifier = controller();
    await notifier.start();
    await notifier.start();
    expect(input.cancelCount, 1);
    expect(input.isListening, isTrue);
  });

  test(
    'selectTuning recomputes the match immediately and persists the id',
    () async {
      final notifier = controller();
      await notifier.start();
      await feed(73.42, 3);
      final before = readState() as Detected;
      expect(before.match.isInTune, isFalse);

      await notifier.selectTuning(_byId('drop-d'));

      final after = readState() as Detected;
      expect(after.tuning.id, 'drop-d');
      expect(after.match.stringIndex, 0);
      expect(after.match.cents.abs(), lessThan(1));
      expect(tuningRepository.id, 'drop-d');
    },
  );

  test('selectString uses matchManual, clearString returns to auto', () async {
    final notifier = controller();
    await notifier.start();
    await feed(110, 2);

    notifier.selectString(3);
    final manual = readState() as Detected;
    expect(manual.manualStringIndex, 3);
    expect(manual.match.stringIndex, 3);
    expect(manual.match.cents, lessThan(-900));

    notifier.clearString();
    final auto = readState() as Detected;
    expect(auto.manualStringIndex, isNull);
    expect(auto.match.stringIndex, 1);
  });

  test('selectString out of range throws ArgumentError', () async {
    final notifier = controller();
    await notifier.start();
    expect(() => notifier.selectString(6), throwsArgumentError);
    expect(() => notifier.selectString(-1), throwsArgumentError);
  });

  test('selectString while Listening keeps the lock without a match', () async {
    final notifier = controller();
    await notifier.start();
    notifier.selectString(2);
    expect((readState() as Listening).manualStringIndex, 2);
  });

  group('baglama and saz size', () {
    Future<TunerNotifier> startBozuk() async {
      final notifier = controller();
      await notifier.start();
      await notifier.selectInstrument(Instrument.baglama);
      return notifier;
    }

    test(
      'kisaSap puts 146.83 Hz in tune on course 0, uzunSap does not',
      () async {
        final notifier = await startBozuk();
        await feed(146.83, 3);
        final uzun = readState() as Detected;
        expect(uzun.match.isInTune && uzun.match.stringIndex == 0, isFalse);

        await notifier.selectSazSize(SazSize.kisaSap);
        final kisa = readState() as Detected;
        expect(kisa.match.stringIndex, 0);
        expect(kisa.match.isInTune, isTrue);
        expect(kisa.tuning.strings.first.label, 'La (A)');
      },
    );

    test(
      'shiftSaz(-1) on kisaSap gives offset 4 and survives a restart',
      () async {
        final notifier = await startBozuk();
        await notifier.selectSazSize(SazSize.kisaSap);
        await notifier.shiftSaz(-1);
        expect(sazRepository.settings.totalOffset, 4);

        container = newContainer();
        await controller().start();
        await feed(110, 1);
        final state = readState() as Detected;
        expect(state.sazSettings.size, SazSize.kisaSap);
        expect(state.sazSettings.totalOffset, 4);
        expect(state.tuning.id, 'baglama-bozuk');
        expect(
          state.tuning.strings.first.note.frequency,
          closeTo(110 * 1.259921, 0.05),
        );
      },
    );

    test(
      'selectInstrument(baglama) selects Bozuk, clears the string, persists',
      () async {
        final notifier = controller();
        await notifier.start();
        notifier.selectString(2);
        await notifier.selectInstrument(Instrument.baglama);

        final state = readState() as Listening;
        expect(state.tuning.id, 'baglama-bozuk');
        expect(state.manualStringIndex, isNull);
        expect(tuningRepository.id, 'baglama-bozuk');

        container = newContainer();
        await controller().start();
        expect((readState() as Listening).tuning.id, 'baglama-bozuk');
      },
    );
  });

  test('guitar results ignore the saz offset', () async {
    sazRepository.settings = const SazSettings(size: SazSize.kisaSap);
    await controller().start();
    await feed(110, 3);
    final state = readState() as Detected;
    expect(state.match.stringIndex, 1);
    expect(state.match.isInTune, isTrue);
    expect(state.tuning.strings[1].note.frequency, closeTo(110, 0.01));
  });

  test('a stored tuning id is restored on start', () async {
    tuningRepository.id = 'drop-d';
    await controller().start();
    expect((readState() as Listening).tuning.id, 'drop-d');
  });

  test('an unknown stored id falls back to standard', () async {
    tuningRepository.id = 'does-not-exist';
    await controller().start();
    expect((readState() as Listening).tuning.id, 'standard');
  });

  test('stopListening cancels the mic stream and clears the pitch', () async {
    final notifier = controller();
    await notifier.start();
    await feed(110, 2);
    await notifier.stopListening();
    expect(input.cancelCount, 1);
    expect(readState(), isA<Listening>());
    expect((readState() as Listening).doneIndices, isEmpty);
  });

  test('start after stopListening resumes listening', () async {
    final notifier = controller();
    await notifier.start();
    await notifier.stopListening();
    await notifier.start();
    expect(input.windowsCallCount, 2);
    await feed(110, 1);
    expect(readState(), isA<Detected>());
  });

  group('done tracking', () {
    test('held in tune for 13 frames marks the string done', () async {
      await controller().start();
      await feed(110, 13);
      expect((readState() as Detected).doneIndices, {1});
    });

    test('every selection change and stop resets it', () async {
      final notifier = controller();
      await notifier.start();
      await feed(110, 13);
      expect((readState() as Detected).doneIndices, {1});
      await notifier.selectTuning(_byId('drop-d'));
      expect((readState() as Detected).doneIndices, isEmpty);
      await feed(110);
      expect((readState() as Detected).doneIndices, isEmpty);

      await feed(110, 13);
      await notifier.selectSazSize(SazSize.kisaSap);
      expect((readState() as Detected).doneIndices, isEmpty);
      await feed(110);
      expect((readState() as Detected).doneIndices, isEmpty);

      await feed(110, 13);
      await notifier.shiftSaz(1);
      expect((readState() as Detected).doneIndices, isEmpty);
      await feed(110);
      expect((readState() as Detected).doneIndices, isEmpty);

      await feed(110, 13);
      await notifier.selectInstrument(Instrument.baglama);
      expect((readState() as Detected).doneIndices, isEmpty);
      await feed(110);
      expect((readState() as Detected).doneIndices, isEmpty);

      await feed(110, 13);
      await notifier.stopListening();
      await notifier.start();
      await feed(110, 1);
      expect((readState() as Detected).doneIndices, isEmpty);
    });
  });

  group('new sound at the default acquisition', () {
    Future<void> feedPluck(double frequency, double level, int count) async {
      for (var i = 0; i < count; i++) {
        input.emitWindow(Float32List.fromList([frequency, level]));
      }
      await pumpEventQueue();
    }

    setUp(() {
      container = newContainer(
        acquisitionFrames: defaultAcquisitionFrames,
        detector: _LevelDetector(),
      );
    });

    test(
      'nothing is shown until the pitch is stable, then the string',
      () async {
        await controller().start();
        await feedPluck(110, 0.1, defaultAcquisitionFrames - 1);
        expect(readState(), isA<Listening>());
        await feedPluck(110, 0.1, 1);
        expect((readState() as Detected).match.stringIndex, 1);
      },
    );

    // 7g reverses the 561bd6d behaviour (a pluck ended the hold) at the
    // user's request: plucking the same string again must not restart from
    // "Dinleniyor".
    test('a new pluck of the same string keeps the reading, stale', () async {
      await controller().start();
      await feedPluck(110, 0.1, defaultWarmMinLockFrames + 4);
      await feedPluck(110, 0.5, 1);
      final held = readState() as Detected;
      expect(held.stale, isTrue);
      expect(held.match.stringIndex, 1);
      // Warm start: once the attack frames are over, two stable frames lock
      // the same string again.
      await feedPluck(110, 0.5, defaultWarmAttackSkipFrames);
      expect((readState() as Detected).stale, isTrue);
      await feedPluck(110, 0.5, 1);
      final live = readState() as Detected;
      expect(live.stale, isFalse);
      expect(live.match.stringIndex, 1);
    });

    test(
      'a new pluck of another string shows the old one stale, then switches',
      () async {
        await controller().start();
        await feedPluck(110, 0.1, defaultWarmMinLockFrames + 4);
        await feedPluck(146.83, 0.5, 1);
        expect((readState() as Detected).stale, isTrue);
        expect((readState() as Detected).match.stringIndex, 1);
        await feedPluck(146.83, 0.5, defaultAcquisitionFrames - 2);
        expect((readState() as Detected).stale, isTrue);
        await feedPluck(146.83, 0.5, 1);
        final detected = readState() as Detected;
        expect(detected.match.stringIndex, 2);
        expect(detected.stale, isFalse);
      },
    );

    test('a new pluck restarts the hold counter', () async {
      await controller().start();
      await feedPluck(110, 0.1, defaultAcquisitionFrames);
      // Lose the pitch and let the hold run almost out.
      await feedPluck(0, 0.001, 6 + displayHoldFrames - 3);
      expect((readState() as Detected).stale, isTrue);
      // A pluck that does not lock yet restarts the full hold.
      await feedPluck(300, 0.5, 1);
      await feedPluck(0, 0.001, displayHoldFrames - 2);
      expect((readState() as Detected).stale, isTrue);
    });

    test(
      'a done string stays done through a new pluck, with no new chime',
      () async {
        await controller().start();
        await feedPluck(110, 0.1, defaultAcquisitionFrames + 13);
        expect((readState() as Detected).doneIndices, {1});
        expect(feedback.playCount, 1);
        now += const Duration(seconds: 1);
        await feedPluck(110, 0.5, 1);
        final held = readState() as Detected;
        expect(held.stale, isTrue);
        expect(held.doneIndices, {1});
        expect(feedback.playCount, 1);
      },
    );

    test('a 1.3x level wobble in the ring keeps the reading on screen', () async {
      await controller().start();
      await feedPluck(110, 0.1, defaultAcquisitionFrames);
      // The smoother drops its lock (rise >= newNoteLevelRatio) but this is no
      // pluck: the held reading stays until the pitch is acquired again.
      await feedPluck(110, 0.13, 1);
      final held = readState() as Detected;
      expect(held.stale, isTrue);
      expect(held.match.stringIndex, 1);
      await feedPluck(110, 0.13, defaultAcquisitionFrames - 1);
      expect((readState() as Detected).stale, isFalse);
    });

    // 112 Hz is 31 cents sharp of A: never in the done band, so no chime mutes
    // the frames.
    /// Pitchless frames alternating 0.02 and 0.05 (a rise of 2.5x every other
    /// frame): taps, syllables or handling noise.
    Future<void> noisyFrames(int count) async {
      for (var i = 0; i < count; i++) {
        await feedPluck(0, i.isEven ? 0.02 : 0.05, 1);
      }
    }

    test(
      'repeated pitchless plucks end in Listening after the warm memory',
      () async {
        await controller().start();
        await feedPluck(112, 0.1, defaultWarmMinLockFrames + 4);
        await noisyFrames(defaultWarmMemoryFrames - 10);
        expect((readState() as Detected).stale, isTrue);
        await noisyFrames(10 + displayHoldFrames + 12);
        expect(readState(), isA<Listening>());
      },
    );

    test('a real frequency resets the cap', () async {
      await controller().start();
      await feedPluck(112, 0.1, defaultWarmMinLockFrames + 4);
      await noisyFrames(defaultWarmMemoryFrames - 10);
      // The string rings again: a fresh lock (cold, 5 stable frames).
      await feedPluck(112, 0.1, defaultAcquisitionFrames);
      expect((readState() as Detected).stale, isFalse);
      await noisyFrames(defaultWarmMemoryFrames - 10);
      expect((readState() as Detected).stale, isTrue);
    });

    test('a same-string repeat every 2.5 s is unaffected by the cap', () async {
      await controller().start();
      for (var round = 0; round < 3; round++) {
        await feedPluck(112, 0.1, defaultWarmMinLockFrames + 4);
        expect((readState() as Detected).stale, isFalse, reason: '$round');
        // 55 frames of silence: the hold runs out, then the next pluck.
        await feedPluck(0, 0.001, 55);
        expect(readState(), isA<Listening>(), reason: '$round');
        await feedPluck(112, 0.5, 1);
      }
    });

    for (final (name, action)
        in <(String, Future<void> Function(TunerNotifier))>[
          ('selectTuning', (n) => n.selectTuning(_byId('drop-d'))),
          ('selectString', (n) async => n.selectString(2)),
          ('clearString', (n) async => n.clearString()),
          ('stopListening', (n) => n.stopListening()),
        ]) {
      test('$name ends a hold that a pluck restarted', () async {
        final notifier = controller();
        await notifier.start();
        await feedPluck(112, 0.1, defaultWarmMinLockFrames + 4);
        await feedPluck(0, 0.001, 6 + displayHoldFrames - 2);
        await feedPluck(0, 0.5, 1);
        expect((readState() as Detected).stale, isTrue);
        await action(notifier);
        expect(readState(), isA<Listening>());
      });
    }

    test('a plain loss still holds the last reading', () async {
      await controller().start();
      await feedPluck(110, 0.1, defaultAcquisitionFrames);
      await feedPluck(0, 0.1, 6);
      expect((readState() as Detected).stale, isTrue);
    });
  });

  group('display hold', () {
    // The smoother drops a pitch after 6 empty frames; the hold starts there.
    const dropout = 6;

    test(
      'keeps the last reading, stale, for exactly the hold frames',
      () async {
        await controller().start();
        await feed(110, 3);
        expect((readState() as Detected).stale, isFalse);
        await feed(0, dropout - 1);
        expect((readState() as Detected).stale, isFalse);
        // Loss frame and the next hold-1 frames are held.
        await feed(0, displayHoldFrames);
        final held = readState() as Detected;
        expect(held.stale, isTrue);
        expect(held.frequency, closeTo(110, 0.001));
        expect(held.match.stringIndex, 1);
        await feed(0);
        expect(readState(), isA<Listening>());
      },
    );

    test('one frame short of the hold is still shown', () async {
      await controller().start();
      await feed(110, 3);
      await feed(0, dropout + displayHoldFrames - 1);
      expect((readState() as Detected).stale, isTrue);
    });

    test('a new real reading replaces it at once', () async {
      await controller().start();
      await feed(110, 3);
      await feed(0, dropout + 5);
      await feed(82.41);
      final state = readState() as Detected;
      expect(state.stale, isFalse);
      expect(state.frequency, closeTo(82.41, 0.001));
    });

    test('the hold restarts for each loss', () async {
      await controller().start();
      await feed(110, 3);
      await feed(0, dropout + displayHoldFrames);
      expect(readState(), isA<Listening>());
      await feed(110, 3);
      await feed(0, dropout + displayHoldFrames - 1);
      expect((readState() as Detected).stale, isTrue);
    });

    test('does not feed the done tracker or chime', () async {
      await controller().start();
      // 7 real frames plus 5 carried by the smoother are 12 in-tune frames.
      await feed(110, 7);
      // Loss: the held frames must not add the 13th in-tune frame.
      await feed(0, dropout + displayHoldFrames - 1);
      expect((readState() as Detected).doneIndices, isEmpty);
      expect(feedback.playCount, 0);
      // The tracker was broken by the null frames: 12 more is not enough.
      await feed(110, 12);
      expect((readState() as Detected).doneIndices, isEmpty);
      expect(feedback.playCount, 0);
    });

    test('a held reading after done does not chime again', () async {
      await controller().start();
      await feed(110, 13);
      expect(feedback.playCount, 1);
      now += const Duration(seconds: 1);
      await feed(0, dropout + displayHoldFrames - 1);
      expect(feedback.playCount, 1);
    });

    for (final (name, action)
        in <(String, Future<void> Function(TunerNotifier))>[
          ('selectTuning', (n) => n.selectTuning(_byId('drop-d'))),
          ('selectString', (n) async => n.selectString(2)),
          ('clearString', (n) async => n.clearString()),
          ('stopListening', (n) => n.stopListening()),
          ('start', (n) => n.start()),
        ]) {
      test('$name ends it immediately', () async {
        final notifier = controller();
        await notifier.start();
        await feed(110, 3);
        await feed(0, dropout + 3);
        expect((readState() as Detected).stale, isTrue);
        await action(notifier);
        expect(readState(), isA<Listening>());
        if (name != 'stopListening') {
          // Resuming listening must not resurrect the held reading.
          await feed(0);
          expect(readState(), isA<Listening>());
        }
      });
    }
  });

  group('done feedback', () {
    test(
      'plays once when a string first becomes done, not while it stays',
      () async {
        await controller().start();
        await feed(110, 12);
        expect(feedback.playCount, 0);
        await feed(110);
        expect(feedback.playCount, 1);
        now += const Duration(seconds: 1);
        await feed(110, 30);
        expect(feedback.playCount, 1);
      },
    );

    test('plays again only after a reset and a fresh done', () async {
      await controller().start();
      await feed(110, 13);
      expect(feedback.playCount, 1);
      controller().selectString(1);
      await controller().selectTuning(standardTuning);
      now += const Duration(seconds: 1);
      await feed(110, 13);
      expect(feedback.playCount, 2);
    });

    test(
      'frames inside the mute window change nothing and skip the tracker',
      () async {
        await controller().start();
        await feed(110, 13);
        expect(readState(), isA<Detected>());
        // Silence and a wrong pitch arrive while the chime sounds.
        await feed(0, 5);
        await feed(220, 5);
        final during = readState() as Detected;
        expect(during.frequency, 110);
        expect(during.doneIndices, {1});
        now += const Duration(milliseconds: 499);
        await feed(0, 6);
        expect(readState(), isA<Detected>());
        // The window ends: the stream is trusted again.
        now += const Duration(milliseconds: 1);
        await feed(0, 6 + displayHoldFrames);
        expect(readState(), isA<Listening>());
      },
    );

    test('muted frames do not count toward a later done', () async {
      await controller().start();
      await feed(110, 13);
      await controller().selectTuning(standardTuning);
      // reset: no mute change, still inside the window of the first chime
      await feed(82.41, 20);
      expect(feedback.playCount, 1);
      now += const Duration(milliseconds: 500);
      await feed(82.41, 12);
      expect(feedback.playCount, 1);
      await feed(82.41);
      expect(feedback.playCount, 2);
    });

    test(
      'a slow first play keeps frames muted until it completes plus cooldown',
      () async {
        feedback.gate = Completer<void>();
        await controller().start();
        await feed(110, 13);
        now += const Duration(seconds: 2); // far past the first window
        await feed(0, 6);
        expect(readState(), isA<Detected>());
        feedback.gate!.complete();
        await pumpEventQueue();
        now += const Duration(milliseconds: 499);
        await feed(0, 6);
        expect(readState(), isA<Detected>());
        now += const Duration(milliseconds: 1);
        await feed(0, 6 + displayHoldFrames);
        expect(readState(), isA<Listening>());
      },
    );

    test('prepare runs once per start, before any chime', () async {
      await controller().start();
      await pumpEventQueue();
      expect(feedback.prepareCount, 1);
      expect(feedback.playCount, 0);
    });

    test('a new session starts trusting the microphone at once', () async {
      await controller().start();
      await feed(110, 13);
      await controller().stopListening();
      await controller().start();
      await feed(110);
      expect(readState(), isA<Detected>());
    });

    test('a failing chime is reported, tuning keeps working', () async {
      feedback.failure = StateError('no audio output');
      final reported = <FlutterErrorDetails>[];
      final previous = FlutterError.onError;
      FlutterError.onError = reported.add;
      addTearDown(() => FlutterError.onError = previous);
      await controller().start();
      await feed(110, 13);
      expect(reported, hasLength(1));
      expect(reported.single.exception, isA<StateError>());
      expect((readState() as Detected).doneIndices, {1});
      now += const Duration(seconds: 1);
      await feed(0, 6 + displayHoldFrames);
      expect(readState(), isA<Listening>());
    });
  });

  group('state kind is kept without a microphone', () {
    test('selection changes keep PermissionRequired', () async {
      permission.result = MicPermissionState.denied;
      final notifier = controller();
      await notifier.start();
      await notifier.selectTuning(_byId('drop-d'));
      await notifier.selectSazSize(SazSize.kisaSap);
      await notifier.shiftSaz(1);
      notifier.clearString();
      expect(readState(), isA<PermissionRequired>());
      expect(tuningRepository.id, 'drop-d');
      expect(sazRepository.settings.totalOffset, 6);
    });

    test('selection changes keep MicUnavailable', () async {
      final notifier = controller();
      await notifier.start();
      input.emitError(StateError('mic'));
      await pumpEventQueue();
      await notifier.selectTuning(_byId('drop-d'));
      notifier.selectString(2);
      expect(readState(), isA<MicUnavailable>());
    });

    test(
      'start after a denial and a grant leaves PermissionRequired',
      () async {
        permission.result = MicPermissionState.denied;
        final notifier = controller();
        await notifier.start();
        permission.result = MicPermissionState.granted;
        await notifier.start();
        expect(readState(), isA<Listening>());
      },
    );
  });

  group('mic errors', () {
    test('a stream error is exposed as MicUnavailable and cleans up', () async {
      final notifier = controller();
      await notifier.start();
      await feed(110, 2);
      final error = StateError('unprocessed refused');
      input.emitError(error);
      await pumpEventQueue();

      final state = readState() as MicUnavailable;
      expect(state.error, same(error));
      expect(input.cancelCount, 1);
    });

    test('start after MicUnavailable listens again', () async {
      final notifier = controller();
      await notifier.start();
      input.emitError(StateError('mic'));
      await pumpEventQueue();
      await notifier.start();
      expect(readState(), isA<Listening>());
      expect(input.windowsCallCount, 2);
    });
  });

  group('races', () {
    test('stopListening while start awaits permission wins', () async {
      final gate = Completer<MicPermissionState>();
      permission.gate = gate;
      final pending = controller().start();
      await pumpEventQueue();
      await controller().stopListening();
      gate.complete(MicPermissionState.granted);
      await pending;
      expect(input.windowsCallCount, 0);
    });

    test('concurrent start calls listen once', () async {
      final gate = Completer<MicPermissionState>();
      permission.gate = gate;
      final first = controller().start();
      final second = controller().start();
      await pumpEventQueue();
      gate.complete(MicPermissionState.granted);
      await Future.wait([first, second]);
      expect(input.windowsCallCount, 1);
      expect(input.isListening, isTrue);
    });

    test('disposing the container cancels the subscription', () async {
      await controller().start();
      expect(input.isListening, isTrue);
      container.dispose();
      expect(input.cancelCount, 1);
    });
  });
}
