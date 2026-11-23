import 'package:flutter_test/flutter_test.dart';
import 'package:tinla/domain/entities/tuning.dart';
import 'package:tinla/domain/tunings.dart';
import 'package:tinla/presentation/mascot/mascot_mood.dart';
import 'package:tinla/presentation/tuner_state.dart';

import '../../support/fake_tuner_notifier.dart';

final _guitar = standardTuning;
final _baglama = defaultTuningFor(Instrument.baglama);

Listening _listening({Set<int> done = const {}, Tuning? tuning}) => Listening(
  tuning: tuning ?? _guitar,
  manualStringIndex: null,
  doneIndices: done,
);

Detected _detected(
  double cents, {
  Set<int> done = const {},
  bool stale = false,
  Tuning? tuning,
  int string = 0,
}) => detectedState(
  tuning: tuning ?? _guitar,
  stringIndex: string,
  cents: cents,
  doneIndices: done,
  stale: stale,
);

Set<int> _all(Tuning tuning) => {
  for (var i = 0; i < tuning.strings.length; i++) i,
};

const _noPermission = PermissionRequired(permanentlyDenied: false);

void main() {
  late MascotMoodPolicy policy;

  setUp(() => policy = MascotMoodPolicy());

  /// Feeds [state] [times] times and returns the mood after the last one.
  MascotMood feed(TunerState state, [int times = 1]) {
    var mood = policy.mood;
    for (var i = 0; i < times; i++) {
      mood = policy.onState(state);
    }
    return mood;
  }

  /// The running dwell ends (the owner's timer fired).
  MascotMood elapse() => policy.holdElapsed();

  group('basic moods', () {
    test('starts idle with no timer', () {
      expect(policy.mood, MascotMood.idle);
      expect(policy.onState(_listening()), MascotMood.idle);
      expect(policy.hold, isNull);
    });

    test('a live reading makes the cat curious for at least 1 s', () {
      expect(policy.onState(_detected(10)), MascotMood.curious);
      expect(policy.hold, mascotCuriousDwell);
      expect(mascotCuriousDwell, const Duration(milliseconds: 1000));
    });

    test('losing the display during the dwell waits for its end', () {
      policy.onState(_detected(10));
      expect(policy.onState(_listening()), MascotMood.curious);
      expect(elapse(), MascotMood.idle);
      expect(policy.hold, isNull);
    });

    test('after the dwell the display emptying relaxes at once', () {
      policy.onState(_detected(10));
      expect(elapse(), MascotMood.curious, reason: 'the reading goes on');
      expect(policy.onState(_listening()), MascotMood.idle);
    });

    test('permission and microphone states are idle at once, no timer', () {
      policy.onState(_detected(10));
      final generation = policy.holdGeneration;
      expect(policy.onState(_noPermission), MascotMood.idle);
      expect(policy.hold, isNull);
      expect(policy.holdGeneration, greaterThan(generation));
      policy.onState(_detected(10));
      expect(policy.onState(const MicUnavailable(error: 'x')), MascotMood.idle);
      expect(policy.hold, isNull);
    });
  });

  group('spooked', () {
    test('needs 6 consecutive frames at 35 cents, not 5', () {
      expect(feed(_detected(35), 5), MascotMood.curious);
      expect(feed(_detected(35)), MascotMood.spooked);
      expect(policy.hold, mascotSpookedDwell);
      expect(mascotSpookedDwell, const Duration(milliseconds: 1500));
    });

    test('34 cents never spooks, the sign does not matter', () {
      expect(feed(_detected(34), 20), MascotMood.curious);
      policy = MascotMoodPolicy();
      expect(feed(_detected(-35), 6), MascotMood.spooked);
    });

    test('a calmer frame resets the entering count', () {
      feed(_detected(40), 5);
      feed(_detected(34));
      expect(feed(_detected(40), 5), MascotMood.curious);
      expect(feed(_detected(40)), MascotMood.spooked);
    });

    test('hysteresis: stays spooked between 25 and 35 cents', () {
      feed(_detected(50), 6);
      feed(_detected(25), 30);
      expect(elapse(), MascotMood.spooked, reason: '25 is not below 25');
      feed(_detected(30), 30);
      expect(elapse(), MascotMood.spooked);
    });

    test('leaves after 6 consecutive frames below 25, not 5', () {
      feed(_detected(50), 6);
      feed(_detected(24), 5);
      expect(elapse(), MascotMood.spooked);
      feed(_detected(24));
      expect(elapse(), MascotMood.curious);
    });

    test('an in-between frame resets the leaving count', () {
      feed(_detected(50), 6);
      feed(_detected(10), 5);
      feed(_detected(30));
      feed(_detected(10), 5);
      expect(elapse(), MascotMood.spooked);
      feed(_detected(10));
      expect(elapse(), MascotMood.curious);
    });

    test('a first stale reading never spooks', () {
      expect(feed(_detected(60, stale: true), 20), MascotMood.idle);
    });
  });

  group('the cat follows the displayed reading (stale hold)', () {
    test('a held reading keeps spooked, however long it is held', () {
      feed(_detected(60), 6);
      expect(feed(_detected(60, stale: true), 40), MascotMood.spooked);
      expect(elapse(), MascotMood.spooked);
    });

    test('a held reading near the target does not relax a spooked cat', () {
      feed(_detected(60), 6);
      feed(_detected(3, stale: true), 30);
      expect(elapse(), MascotMood.spooked);
    });

    test('a held reading keeps curious, no timer after the dwell', () {
      feed(_detected(10));
      feed(_detected(10, stale: true), 40);
      expect(elapse(), MascotMood.curious);
      expect(policy.hold, isNull);
    });

    test('stale frames neither count nor reset the entering streak', () {
      feed(_detected(60), 3);
      feed(_detected(60, stale: true), 10);
      expect(feed(_detected(60), 2), MascotMood.curious, reason: '5 live');
      expect(feed(_detected(60)), MascotMood.spooked, reason: '6th live');
    });

    test('stale frames neither count nor reset the leaving streak', () {
      feed(_detected(60), 6);
      feed(_detected(10), 3);
      feed(_detected(60, stale: true), 10);
      feed(_detected(10), 3);
      expect(elapse(), MascotMood.curious, reason: '3 + 3 calm live frames');
    });

    test('when the hold expires (listening) the cat relaxes to idle', () {
      feed(_detected(60), 6);
      feed(_detected(60, stale: true), 10);
      expect(policy.onState(_listening()), MascotMood.spooked, reason: 'dwell');
      expect(elapse(), MascotMood.idle);
    });

    test('losing the display resets both counters', () {
      feed(_detected(60), 5);
      feed(_listening());
      elapse();
      expect(feed(_detected(60), 5), MascotMood.curious);
      expect(feed(_detected(60)), MascotMood.spooked);
    });
  });

  group('minimum dwell and priority', () {
    test('every mood announces its dwell and a new generation', () {
      var generation = policy.holdGeneration;
      policy.onState(_detected(10));
      expect(policy.hold, mascotCuriousDwell);
      expect(policy.holdGeneration, greaterThan(generation));
      generation = policy.holdGeneration;
      feed(_detected(60), 6);
      expect(policy.hold, mascotSpookedDwell);
      expect(policy.holdGeneration, greaterThan(generation));
      generation = policy.holdGeneration;
      feed(_detected(60, done: {1}));
      expect(policy.hold, mascotDoneHold);
      expect(policy.holdGeneration, greaterThan(generation));
      generation = policy.holdGeneration;
      feed(_detected(60, done: _all(_guitar)));
      expect(policy.hold, mascotCelebrationHold);
      expect(mascotCelebrationHold, const Duration(milliseconds: 2500));
      expect(policy.holdGeneration, greaterThan(generation));
    });

    test('a curious request within the spooked dwell waits', () {
      feed(_detected(60), 6);
      final generation = policy.holdGeneration;
      expect(feed(_detected(5), 6), MascotMood.spooked);
      expect(policy.holdGeneration, generation, reason: 'timer untouched');
      expect(elapse(), MascotMood.curious);
      expect(policy.hold, mascotCuriousDwell, reason: 'curious dwells too');
    });

    test('a queued mood is dropped when the request goes away', () {
      feed(_detected(60), 6);
      feed(_detected(5), 6);
      feed(_detected(60), 6);
      expect(elapse(), MascotMood.spooked);
    });

    test('spooked interrupts curious at once', () {
      feed(_detected(10));
      expect(feed(_detected(60), 6), MascotMood.spooked);
      expect(policy.hold, mascotSpookedDwell);
    });

    test('done interrupts spooked at once, then spooked resumes', () {
      feed(_detected(60), 6);
      expect(feed(_detected(60, done: {1})), MascotMood.done);
      expect(policy.hold, mascotDoneHold);
      expect(elapse(), MascotMood.spooked);
      expect(policy.hold, mascotSpookedDwell, reason: 'a fresh dwell');
    });

    test('celebration interrupts curious at once', () {
      feed(_detected(5));
      expect(feed(_detected(5, done: _all(_guitar))), MascotMood.celebration);
      expect(elapse(), MascotMood.curious);
    });

    test('celebration interrupts done', () {
      feed(_detected(5));
      feed(_detected(5, done: {0}));
      expect(policy.mood, MascotMood.done);
      expect(feed(_detected(5, done: _all(_guitar))), MascotMood.celebration);
    });

    test('spooked does not interrupt done or celebration, it waits', () {
      feed(_detected(5));
      feed(_detected(5, done: {0}));
      expect(feed(_detected(60, done: {0}), 6), MascotMood.done);
      expect(elapse(), MascotMood.spooked);
      policy = MascotMoodPolicy();
      feed(_listening());
      feed(_listening(done: _all(_guitar)));
      expect(
        feed(_detected(60, done: _all(_guitar)), 6),
        MascotMood.celebration,
      );
      expect(elapse(), MascotMood.spooked);
    });

    test('a lower event does not cut a running celebration short', () {
      feed(_listening());
      feed(_listening(done: _all(_guitar)));
      final generation = policy.holdGeneration;
      feed(_listening());
      expect(feed(_listening(done: {2})), MascotMood.celebration);
      expect(policy.holdGeneration, generation, reason: 'timer untouched');
    });

    test('a second done restarts the done dwell', () {
      feed(_listening());
      feed(_listening(done: {0}));
      final generation = policy.holdGeneration;
      expect(feed(_listening(done: {0, 1})), MascotMood.done);
      expect(policy.holdGeneration, greaterThan(generation));
    });

    test('the dwell ending falls back to the live mood', () {
      feed(_detected(5));
      feed(_detected(5, done: {0}));
      expect(elapse(), MascotMood.curious);
    });
  });

  group('plucks of other strings', () {
    for (final (name, tuning) in [('guitar', _guitar), ('baglama', _baglama)]) {
      group(name, () {
        test('another string far out of tune continues spooked', () {
          feed(_detected(60, tuning: tuning, string: 0), 6);
          feed(_detected(60, tuning: tuning, stale: true), 8);
          final generation = policy.holdGeneration;
          expect(
            policy.onState(
              _detected(55, tuning: tuning, string: tuning.strings.length - 1),
            ),
            MascotMood.spooked,
          );
          expect(policy.holdGeneration, generation, reason: 'no restart');
          expect(elapse(), MascotMood.spooked);
        });

        test('the same deviation gives the same mood on every string', () {
          for (var string = 0; string < tuning.strings.length; string++) {
            policy = MascotMoodPolicy();
            expect(
              feed(_detected(40, tuning: tuning, string: string), 6),
              MascotMood.spooked,
              reason: 'string $string',
            );
            policy = MascotMoodPolicy();
            expect(
              feed(_detected(20, tuning: tuning, string: string), 6),
              MascotMood.curious,
              reason: 'string $string',
            );
          }
        });

        test('the entering streak survives a hold between plucks', () {
          feed(_detected(60, tuning: tuning, string: 0), 3);
          feed(_detected(60, tuning: tuning, stale: true), 10);
          expect(
            feed(_detected(60, tuning: tuning, string: 2), 3),
            MascotMood.spooked,
          );
        });

        test('the leaving streak survives a hold between plucks', () {
          feed(_detected(60, tuning: tuning), 6);
          feed(_detected(2, tuning: tuning, string: 1), 3);
          feed(_detected(2, tuning: tuning, stale: true), 10);
          feed(_detected(2, tuning: tuning, string: 1), 3);
          expect(elapse(), MascotMood.curious);
        });
      });
    }
  });

  group('done and celebration', () {
    test('a new string in doneIndices makes the cat happy for 1.5 s', () {
      policy.onState(_detected(1));
      expect(policy.onState(_detected(1, done: {2})), MascotMood.done);
      expect(policy.hold, mascotDoneHold);
      expect(mascotDoneHold, const Duration(milliseconds: 1500));
      expect(elapse(), MascotMood.curious);
    });

    test('the same done set again is not an event', () {
      policy.onState(_detected(1));
      policy.onState(_detected(1, done: {2}));
      elapse();
      expect(policy.onState(_detected(1, done: {2})), MascotMood.curious);
    });

    test('the first state may already carry done strings: baseline', () {
      expect(policy.onState(_detected(1, done: {0, 1})), MascotMood.curious);
    });

    test('a released string that is done again is a new event', () {
      policy.onState(_listening());
      policy.onState(_listening(done: {1}));
      elapse();
      policy.onState(_listening());
      expect(policy.onState(_listening(done: {1})), MascotMood.done);
    });

    test('a smaller set is not an event', () {
      policy.onState(_listening());
      policy.onState(_listening(done: {1, 2}));
      elapse();
      expect(policy.onState(_listening(done: {1})), MascotMood.idle);
    });

    test('all strings done celebrates for 2.5 s', () {
      policy.onState(_listening());
      policy.onState(_listening(done: {..._all(_guitar)}..remove(5)));
      elapse();
      expect(
        policy.onState(_listening(done: _all(_guitar))),
        MascotMood.celebration,
      );
      expect(policy.hold, mascotCelebrationHold);
      expect(elapse(), MascotMood.idle);
    });

    test('three of three baglama strings celebrate, two do not', () {
      policy.onState(_listening(tuning: _baglama));
      expect(
        policy.onState(_listening(tuning: _baglama, done: {0, 1})),
        MascotMood.done,
      );
      expect(
        policy.onState(_listening(tuning: _baglama, done: {0, 1, 2})),
        MascotMood.celebration,
      );
    });

    test('celebration beats done beats spooked beats curious', () {
      feed(_detected(60), 6);
      expect(policy.mood, MascotMood.spooked);
      expect(feed(_detected(60, done: {1}), 2), MascotMood.done);
      expect(feed(_detected(60, done: _all(_guitar))), MascotMood.celebration);
      expect(elapse(), MascotMood.spooked);
    });
  });

  group('resets', () {
    test('a new tuning clears the mood, the timer and the baseline', () {
      policy.onState(_listening());
      policy.onState(_listening(done: {0}));
      expect(policy.mood, MascotMood.done);
      final generation = policy.holdGeneration;
      expect(policy.onState(_listening(tuning: _baglama)), MascotMood.idle);
      expect(policy.hold, isNull);
      expect(policy.holdGeneration, greaterThan(generation));
      expect(
        policy.onState(_listening(tuning: _baglama, done: {1})),
        MascotMood.done,
      );
    });

    test('a new tuning also drops a spooked mood and its counters', () {
      feed(_detected(60), 6);
      feed(_detected(60, tuning: _baglama), 5);
      expect(policy.mood, MascotMood.curious, reason: '5 frames: not enough');
    });

    test('the same tuning shifted by the saz offset counts as new', () {
      policy.onState(_listening(tuning: _baglama));
      policy.onState(_listening(tuning: _baglama, done: {0}));
      expect(
        policy.onState(_listening(tuning: _baglama.transposedBy(5), done: {0})),
        MascotMood.idle,
      );
    });

    test('MicUnavailable mid-spooked is idle at once and starts over', () {
      feed(_detected(60), 6);
      expect(policy.onState(const MicUnavailable(error: 'x')), MascotMood.idle);
      expect(policy.hold, isNull);
      expect(feed(_detected(60), 5), MascotMood.curious, reason: 'counters 0');
      expect(feed(_detected(60)), MascotMood.spooked);
    });

    test(
      'PermissionRequired mid-celebration ends it and forgets the baseline',
      () {
        feed(_listening());
        feed(_listening(done: _all(_guitar)));
        expect(policy.onState(_noPermission), MascotMood.idle);
        expect(policy.hold, isNull);
        expect(
          policy.onState(_listening(done: _all(_guitar))),
          MascotMood.idle,
          reason: 'baseline again, no event',
        );
      },
    );
  });

  group('constants', () {
    test('thresholds, frame counts and dwell times', () {
      expect(mascotSpookedEnterCents, 35);
      expect(mascotSpookedExitCents, 25);
      expect(mascotSpookedEnterFrames, 6);
      expect(mascotSpookedExitFrames, 6);
      expect(mascotSpookedDwell, const Duration(milliseconds: 1500));
      expect(mascotCuriousDwell, const Duration(milliseconds: 1000));
    });
  });
}
