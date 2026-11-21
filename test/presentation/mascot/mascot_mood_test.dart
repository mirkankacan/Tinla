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
}) => detectedState(
  tuning: tuning ?? _guitar,
  stringIndex: 0,
  cents: cents,
  doneIndices: done,
  stale: stale,
);

MascotMood _feed(MascotMoodPolicy policy, Iterable<TunerState> states) {
  var mood = policy.mood;
  for (final state in states) {
    mood = policy.onState(state);
  }
  return mood;
}

Set<int> _all(Tuning tuning) => {
  for (var i = 0; i < tuning.strings.length; i++) i,
};

void main() {
  late MascotMoodPolicy policy;

  setUp(() => policy = MascotMoodPolicy());

  group('basic moods', () {
    test('starts idle and stays idle without a pitch', () {
      expect(policy.mood, MascotMood.idle);
      expect(policy.onState(_listening()), MascotMood.idle);
    });

    test('a live reading makes the cat curious, losing it makes it idle', () {
      expect(policy.onState(_detected(10)), MascotMood.curious);
      expect(policy.onState(_listening()), MascotMood.idle);
    });

    test('permission and microphone states are idle', () {
      policy.onState(_detected(10));
      expect(
        policy.onState(const PermissionRequired(permanentlyDenied: false)),
        MascotMood.idle,
      );
      policy.onState(_detected(10));
      expect(policy.onState(const MicUnavailable(error: 'x')), MascotMood.idle);
    });
  });

  group('spooked', () {
    test('needs 6 consecutive frames at 35 cents, not 5', () {
      final frames = List.generate(5, (_) => _detected(35));
      expect(_feed(policy, frames), MascotMood.curious);
      expect(policy.onState(_detected(35)), MascotMood.spooked);
    });

    test('34 cents never spooks, the sign does not matter', () {
      expect(
        _feed(policy, List.generate(20, (_) => _detected(34))),
        MascotMood.curious,
      );
      policy = MascotMoodPolicy();
      expect(
        _feed(policy, List.generate(6, (_) => _detected(-35))),
        MascotMood.spooked,
      );
    });

    test('a calmer frame resets the entering count', () {
      _feed(policy, List.generate(5, (_) => _detected(40)));
      policy.onState(_detected(34));
      expect(
        _feed(policy, List.generate(5, (_) => _detected(40))),
        MascotMood.curious,
      );
      expect(policy.onState(_detected(40)), MascotMood.spooked);
    });

    test('hysteresis: stays spooked between 25 and 35 cents', () {
      _feed(policy, List.generate(6, (_) => _detected(50)));
      expect(
        _feed(policy, List.generate(30, (_) => _detected(25))),
        MascotMood.spooked,
        reason: '25 cents is not below 25',
      );
      expect(
        _feed(policy, List.generate(30, (_) => _detected(30))),
        MascotMood.spooked,
      );
    });

    test('leaves after 6 consecutive frames below 25, not 5', () {
      _feed(policy, List.generate(6, (_) => _detected(50)));
      expect(
        _feed(policy, List.generate(5, (_) => _detected(24))),
        MascotMood.spooked,
      );
      expect(policy.onState(_detected(24)), MascotMood.curious);
    });

    test('an in-between frame resets the leaving count', () {
      _feed(policy, List.generate(6, (_) => _detected(50)));
      _feed(policy, List.generate(5, (_) => _detected(10)));
      policy.onState(_detected(30));
      expect(
        _feed(policy, List.generate(5, (_) => _detected(10))),
        MascotMood.spooked,
      );
      expect(policy.onState(_detected(10)), MascotMood.curious);
    });

    test('a stale reading never spooks and ends spooked', () {
      expect(
        _feed(policy, List.generate(20, (_) => _detected(60, stale: true))),
        MascotMood.idle,
      );
      _feed(policy, List.generate(6, (_) => _detected(60)));
      expect(policy.mood, MascotMood.spooked);
      expect(policy.onState(_detected(60, stale: true)), MascotMood.idle);
    });

    test('stale frames do not count toward spooked', () {
      _feed(policy, List.generate(5, (_) => _detected(60)));
      policy.onState(_detected(60, stale: true));
      expect(
        _feed(policy, List.generate(5, (_) => _detected(60))),
        MascotMood.curious,
      );
    });

    test('losing the pitch resets the counters', () {
      _feed(policy, List.generate(5, (_) => _detected(60)));
      policy.onState(_listening());
      expect(
        _feed(policy, List.generate(5, (_) => _detected(60))),
        MascotMood.curious,
      );
    });
  });

  group('done and celebration', () {
    test('a new string in doneIndices makes the cat happy for 1.5 s', () {
      policy.onState(_detected(1));
      expect(policy.onState(_detected(1, done: {2})), MascotMood.done);
      expect(policy.hold, mascotDoneHold);
      expect(mascotDoneHold, const Duration(milliseconds: 1500));
      expect(policy.holdElapsed(), MascotMood.curious);
      expect(policy.hold, isNull);
    });

    test('the same done set again is not an event', () {
      policy.onState(_detected(1));
      policy.onState(_detected(1, done: {2}));
      policy.holdElapsed();
      expect(policy.onState(_detected(1, done: {2})), MascotMood.curious);
      expect(policy.hold, isNull);
    });

    test('the first state may already carry done strings: baseline', () {
      expect(policy.onState(_detected(1, done: {0, 1})), MascotMood.curious);
      expect(policy.hold, isNull);
    });

    test('a released string that is done again is a new event', () {
      policy.onState(_listening());
      policy.onState(_listening(done: {1}));
      policy.holdElapsed();
      policy.onState(_listening());
      expect(policy.onState(_listening(done: {1})), MascotMood.done);
    });

    test('a smaller set is not an event', () {
      policy.onState(_listening());
      policy.onState(_listening(done: {1, 2}));
      policy.holdElapsed();
      expect(policy.onState(_listening(done: {1})), MascotMood.idle);
    });

    test('all strings done celebrates for 2.5 s', () {
      policy.onState(_listening());
      policy.onState(_listening(done: {..._all(_guitar)}..remove(5)));
      policy.holdElapsed();
      expect(
        policy.onState(_listening(done: _all(_guitar))),
        MascotMood.celebration,
      );
      expect(policy.hold, mascotCelebrationHold);
      expect(mascotCelebrationHold, const Duration(milliseconds: 2500));
      expect(policy.holdElapsed(), MascotMood.idle);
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
      _feed(policy, List.generate(6, (_) => _detected(60)));
      expect(policy.mood, MascotMood.spooked);
      expect(policy.onState(_detected(60, done: {1})), MascotMood.done);
      expect(policy.onState(_detected(60, done: {1})), MascotMood.done);
      expect(
        policy.onState(_detected(60, done: _all(_guitar))),
        MascotMood.celebration,
      );
      expect(policy.holdElapsed(), MascotMood.spooked);
    });

    test('the hold ending falls back to the live mood', () {
      policy.onState(_detected(5));
      policy.onState(_detected(5, done: {0}));
      expect(policy.holdElapsed(), MascotMood.curious);
    });

    test('a new tuning resets the baseline and any hold', () {
      policy.onState(_listening());
      policy.onState(_listening(done: {0}));
      expect(policy.mood, MascotMood.done);
      expect(
        policy.onState(_listening(tuning: _baglama)),
        MascotMood.idle,
        reason: 'a new tuning clears the hold',
      );
      expect(policy.hold, isNull);
      expect(
        policy.onState(_listening(tuning: _baglama, done: {1})),
        MascotMood.done,
      );
    });

    test('the same tuning shifted by the saz offset counts as new', () {
      policy.onState(_listening(tuning: _baglama));
      policy.onState(_listening(tuning: _baglama, done: {0}));
      expect(
        policy.onState(_listening(tuning: _baglama.transposedBy(5), done: {0})),
        MascotMood.idle,
      );
    });
  });

  group('constants', () {
    test('thresholds and frame counts', () {
      expect(mascotSpookedEnterCents, 35);
      expect(mascotSpookedExitCents, 25);
      expect(mascotSpookedEnterFrames, 6);
      expect(mascotSpookedExitFrames, 6);
    });
  });
}
