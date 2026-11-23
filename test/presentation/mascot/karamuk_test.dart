import 'dart:ui' show SemanticsAction;
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tinla/domain/entities/tuning.dart';
import 'package:tinla/domain/tunings.dart';
import 'package:tinla/presentation/mascot/karamuk.dart';
import 'package:tinla/presentation/mascot/mascot_mood.dart';
import 'package:tinla/presentation/mascot/mascot_painter.dart';
import 'package:tinla/presentation/mascot/mascot_pose.dart';
import 'package:tinla/presentation/mascot/mascot_purr_motion.dart';
import 'package:tinla/presentation/providers.dart';
import 'package:tinla/presentation/tuner_state.dart';

import '../../support/fake_tuner_notifier.dart';

final _guitar = standardTuning;

Listening _listening({Set<int> done = const {}}) =>
    Listening(tuning: _guitar, manualStringIndex: null, doneIndices: done);

Detected _detected(
  double cents, {
  Set<int> done = const {},
  bool stale = false,
}) => detectedState(
  tuning: _guitar,
  stringIndex: 0,
  cents: cents,
  doneIndices: done,
  stale: stale,
);

Future<FakeTunerNotifier> _pump(
  WidgetTester tester, {
  bool reduceMotion = false,
}) async {
  final notifier = FakeTunerNotifier(_listening());
  await tester.pumpWidget(
    ProviderScope(
      overrides: [tunerProvider.overrideWith(() => notifier)],
      child: MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: reduceMotion),
          child: Scaffold(
            body: Center(child: Karamuk(random: Random(1))),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  return notifier;
}

/// A clock the test moves by hand; `reads` counts how often the cat asked.
class _FakeClock {
  Duration now = Duration.zero;
  int reads = 0;

  Duration call() {
    reads++;
    return now;
  }

  Future<void> advance(WidgetTester tester, Duration by) async {
    now += by;
    await tester.pump(by);
  }
}

class _Env {
  _Env({this.reduceMotion = false, this.tickers = true});

  bool reduceMotion;
  bool tickers;
}

/// Pumps the cat in a tree whose reduce-motion and TickerMode flags the test
/// can flip at runtime through [env].
Future<FakeTunerNotifier> _pumpEnv(
  WidgetTester tester,
  ValueNotifier<_Env> env,
  _FakeClock clock,
) async {
  final notifier = FakeTunerNotifier(_listening());
  await tester.pumpWidget(
    ProviderScope(
      overrides: [tunerProvider.overrideWith(() => notifier)],
      child: MaterialApp(
        home: ValueListenableBuilder<_Env>(
          valueListenable: env,
          builder: (context, value, _) => MediaQuery(
            data: MediaQueryData(disableAnimations: value.reduceMotion),
            child: TickerMode(
              enabled: value.tickers,
              child: Scaffold(
                body: Center(
                  child: Karamuk(random: Random(1), clock: clock.call),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  return notifier;
}

MascotPose _pose(WidgetTester tester) {
  final paint = tester.widget<CustomPaint>(
    find.descendant(
      of: find.byType(Karamuk),
      matching: find.byType(CustomPaint),
    ),
  );
  return (paint.painter! as KaramukPainter).pose;
}

/// Lets the tween (at most 300 ms) finish.
Future<void> _settle(WidgetTester tester) =>
    tester.pump(const Duration(milliseconds: 400));

/// Removes the cat so its timers are cancelled before the test ends.
Future<void> _unmount(WidgetTester tester) =>
    tester.pumpWidget(const SizedBox());

Future<void> _spook(WidgetTester tester, FakeTunerNotifier notifier) async {
  for (var i = 0; i < 6; i++) {
    notifier.emit(_detected(45));
    await tester.pump();
  }
}

void main() {
  testWidgets('starts calm', (tester) async {
    await _pump(tester);
    final pose = _pose(tester);
    expect(pose.tuftPop, 0);
    expect(pose.curiosity, 0);
    expect(pose.slowBlink, 0);
    expect(pose.purr, 0);
    await _unmount(tester);
  });

  testWidgets('a pitch makes it curious', (tester) async {
    final notifier = await _pump(tester);
    notifier.emit(_detected(10));
    await tester.pump();
    await _settle(tester);
    final pose = _pose(tester);
    expect(pose.curiosity, 1);
    expect(pose.headTilt, 6);
    expect(pose.pupilDilation, closeTo(0.31, 1e-9));
    await _unmount(tester);
  });

  testWidgets('losing the pitch calms it down after the curious dwell', (
    tester,
  ) async {
    final notifier = await _pump(tester);
    notifier.emit(_detected(10));
    await tester.pump();
    await _settle(tester);
    notifier.emit(_listening());
    await tester.pump();
    await _settle(tester);
    expect(_pose(tester).curiosity, 1, reason: '1 s minimum, 0.4 s so far');
    await tester.pump(const Duration(milliseconds: 700));
    await _settle(tester);
    expect(_pose(tester).curiosity, 0);
    await _unmount(tester);
  });

  group('the mood follows the displayed reading', () {
    const everyString = {0, 1, 2, 3, 4, 5};

    testWidgets('a held reading keeps curious for as long as it is shown', (
      tester,
    ) async {
      final notifier = await _pump(tester);
      notifier.emit(_detected(10));
      await tester.pump();
      for (var i = 0; i < 30; i++) {
        notifier.emit(_detected(10, stale: true));
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(_pose(tester).curiosity, 1, reason: '3 s of held reading');
      notifier.emit(_listening());
      await tester.pump();
      await _settle(tester);
      expect(_pose(tester).curiosity, 0, reason: 'the display emptied');
      await _unmount(tester);
    });

    testWidgets('a held reading keeps spooked, plucks of others continue it', (
      tester,
    ) async {
      final notifier = await _pump(tester);
      await _spook(tester, notifier);
      for (var i = 0; i < 30; i++) {
        notifier.emit(_detected(45, stale: true));
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(_pose(tester).tuftPop, 1);
      notifier.emit(_detected(40));
      await tester.pump();
      expect(_pose(tester).tuftPop, 1, reason: 'no restart, no relax');
      notifier.emit(_listening());
      await tester.pump();
      await _settle(tester);
      expect(_pose(tester).tuftPop, 0);
      await _unmount(tester);
    });

    testWidgets('spooked stays at least 1.5 s, a calm reading waits', (
      tester,
    ) async {
      final notifier = await _pump(tester);
      await _spook(tester, notifier);
      await tester.pump(const Duration(milliseconds: 200));
      for (var i = 0; i < 6; i++) {
        notifier.emit(_detected(5));
        await tester.pump();
      }
      await tester.pump(const Duration(milliseconds: 1200));
      expect(_pose(tester).tuftPop, 1, reason: '1.4 s in');
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 100));
      expect(_pose(tester).tuftPop, lessThan(1));
      await _settle(tester);
      expect(_pose(tester).tuftPop, 0);
      expect(_pose(tester).curiosity, 1, reason: 'curious next');
      await _unmount(tester);
    });

    testWidgets('celebration interrupts curious, then curious resumes', (
      tester,
    ) async {
      final notifier = await _pump(tester);
      notifier.emit(_detected(10, done: {0, 1, 2, 3, 4}));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      notifier.emit(_detected(10, done: everyString));
      await tester.pump();
      await _settle(tester);
      expect(_pose(tester).purr, 1);
      await tester.pump(mascotCelebrationDwell);
      await _settle(tester);
      expect(_pose(tester).purr, 0);
      expect(_pose(tester).curiosity, 1);
      await _unmount(tester);
    });

    testWidgets('done interrupts the spooked dwell, spooked resumes after', (
      tester,
    ) async {
      final notifier = await _pump(tester);
      await _spook(tester, notifier);
      await tester.pump(const Duration(milliseconds: 300));
      notifier.emit(_detected(45, done: {2}));
      await tester.pump();
      await _settle(tester);
      expect(_pose(tester).slowBlink, 1);
      await tester.pump(mascotDoneDwell);
      await _settle(tester);
      expect(_pose(tester).slowBlink, 0);
      expect(_pose(tester).tuftPop, 1, reason: 'the live mood is spooked');
      await _unmount(tester);
    });

    testWidgets('MicUnavailable resets at once and leaves no timer behind', (
      tester,
    ) async {
      final notifier = await _pump(tester);
      await _spook(tester, notifier);
      notifier.emit(const MicUnavailable(error: 'x'));
      await tester.pump();
      await _settle(tester);
      expect(_pose(tester).tuftPop, 0);
      await tester.pump(const Duration(milliseconds: 200));
      // A new spooked dwell starts at 0.6 s; calm readings wait behind it.
      await _spook(tester, notifier);
      for (var i = 0; i < 6; i++) {
        notifier.emit(_detected(5));
        await tester.pump();
      }
      // 1.6 s: past the old spooked timer (1.5 s), inside the new dwell
      // (0.6 s to 2.1 s). A stray old timer would end it early.
      await tester.pump(const Duration(milliseconds: 1000));
      expect(_pose(tester).tuftPop, 1, reason: 'the new dwell is untouched');
      await tester.pump(const Duration(milliseconds: 600));
      await _settle(tester);
      expect(_pose(tester).tuftPop, 0, reason: 'then the queued calm look');
      expect(_pose(tester).purr, 0);
      expect(_pose(tester).slowBlink, 0);
      await _unmount(tester);
    });

    testWidgets('a new tuning clears a running celebration', (tester) async {
      final notifier = await _pump(tester);
      notifier.emit(_listening(done: {0, 1, 2, 3, 4}));
      await tester.pump();
      notifier.emit(_listening(done: everyString));
      await tester.pump();
      await _settle(tester);
      expect(_pose(tester).purr, 1);
      notifier.emit(
        Listening(
          tuning: defaultTuningFor(Instrument.baglama),
          manualStringIndex: null,
          doneIndices: const {},
        ),
      );
      await tester.pump();
      await _settle(tester);
      expect(_pose(tester).purr, 0);
      await _unmount(tester);
    });
  });

  testWidgets('six far frames spook it, the fur stands up', (tester) async {
    final notifier = await _pump(tester);
    await _spook(tester, notifier);
    await _settle(tester);
    final pose = _pose(tester);
    expect(pose.tuftPop, 1);
    expect(pose.pupilDilation, 1);
    expect(pose.furrowLeft, 1);
    await _unmount(tester);
  });

  testWidgets('spooked goes in over 150 ms and out over 300 ms', (
    tester,
  ) async {
    final notifier = await _pump(tester);
    await _spook(tester, notifier);
    await tester.pump(const Duration(milliseconds: 75));
    expect(_pose(tester).tuftPop, inExclusiveRange(0.1, 0.95));
    await tester.pump(const Duration(milliseconds: 100));
    expect(_pose(tester).tuftPop, 1);
    for (var i = 0; i < 6; i++) {
      notifier.emit(_detected(5));
      await tester.pump();
    }
    // The calm look waits for the 1.5 s dwell (175 ms are gone).
    await tester.pump(const Duration(milliseconds: 1200));
    expect(_pose(tester).tuftPop, 1);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 150));
    expect(_pose(tester).tuftPop, inExclusiveRange(0.05, 0.95));
    await tester.pump(const Duration(milliseconds: 200));
    expect(_pose(tester).tuftPop, 0);
    await _unmount(tester);
  });

  testWidgets('a string becoming done: slow blink held 1.5 s, then back', (
    tester,
  ) async {
    final notifier = await _pump(tester);
    notifier.emit(_listening(done: {2}));
    await tester.pump();
    await _settle(tester);
    expect(_pose(tester).slowBlink, 1);
    expect(_pose(tester).relaxed, 1);
    await tester.pump(const Duration(milliseconds: 1000));
    expect(_pose(tester).slowBlink, 1);
    await tester.pump(mascotDoneDwell);
    await _settle(tester);
    expect(_pose(tester).slowBlink, 0);
    await _unmount(tester);
  });

  testWidgets('done runs the slow blink in 350 ms, and back the same way', (
    tester,
  ) async {
    final notifier = await _pump(tester);
    notifier.emit(_listening(done: {2}));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(_pose(tester).slowBlink, inExclusiveRange(0.05, 0.6));
    await tester.pump(const Duration(milliseconds: 100));
    expect(_pose(tester).slowBlink, inExclusiveRange(0.4, 0.99));
    await tester.pump(const Duration(milliseconds: 160));
    expect(_pose(tester).slowBlink, 1);
    // Leaving: the hold ends 1.5 s after it began, the lids come back up.
    await tester.pump(mascotDoneDwell);
    await tester.pump(const Duration(milliseconds: 175));
    expect(_pose(tester).slowBlink, inExclusiveRange(0.05, 0.95));
    await tester.pump(const Duration(milliseconds: 200));
    expect(_pose(tester).slowBlink, 0);
    await _unmount(tester);
  });

  testWidgets('every string done: celebration for 2.5 s', (tester) async {
    final notifier = await _pump(tester);
    notifier.emit(_listening(done: {0, 1, 2, 3, 4}));
    await tester.pump();
    notifier.emit(_listening(done: {0, 1, 2, 3, 4, 5}));
    await tester.pump();
    await _settle(tester);
    expect(_pose(tester).purr, 1);
    await tester.pump(mascotCelebrationDwell);
    await _settle(tester);
    expect(_pose(tester).purr, 0);
    await _unmount(tester);
  });

  testWidgets('a stale reading does not spook it', (tester) async {
    final notifier = await _pump(tester);
    for (var i = 0; i < 10; i++) {
      notifier.emit(_detected(60, stale: true));
      await tester.pump();
    }
    await _settle(tester);
    expect(_pose(tester).tuftPop, 0);
    expect(_pose(tester).curiosity, 0);
    await _unmount(tester);
  });

  group('reduce motion', () {
    testWidgets('shows the static pose at once, no tween', (tester) async {
      final notifier = await _pump(tester, reduceMotion: true);
      notifier.emit(_detected(10));
      await tester.pump();
      expect(_pose(tester), MascotPose.curious);
      expect(tester.hasRunningAnimations, isFalse);
      await _unmount(tester);
    });

    testWidgets('does not idle-animate: the pose never changes by itself', (
      tester,
    ) async {
      await _pump(tester, reduceMotion: true);
      await tester.pump(const Duration(seconds: 30));
      expect(_pose(tester), MascotPose.idle);
      await _unmount(tester);
    });

    testWidgets('celebration holds the static purr frame, no timer at all', (
      tester,
    ) async {
      final notifier = await _pump(tester, reduceMotion: true);
      notifier.emit(_listening(done: {0, 1, 2, 3, 4}));
      await tester.pump();
      notifier.emit(_listening(done: {0, 1, 2, 3, 4, 5}));
      await tester.pump();
      expect(_pose(tester), MascotPose.celebration);
      await tester.pump(const Duration(seconds: 2));
      expect(_pose(tester), MascotPose.celebration, reason: 'no loop');
      expect(tester.hasRunningAnimations, isFalse);
      await tester.pump(mascotCelebrationDwell);
      expect(_pose(tester), MascotPose.idle);
      await _unmount(tester);
    });

    testWidgets('done is the full static pose immediately', (tester) async {
      final notifier = await _pump(tester, reduceMotion: true);
      notifier.emit(_listening(done: {2}));
      await tester.pump();
      expect(_pose(tester), MascotPose.done);
      await _unmount(tester);
    });

    testWidgets('spooked is the full static pose immediately', (tester) async {
      final notifier = await _pump(tester, reduceMotion: true);
      await _spook(tester, notifier);
      expect(_pose(tester), MascotPose.spooked);
      await _unmount(tester);
    });
  });

  testWidgets('semantics: one label, nothing to tap', (tester) async {
    final handle = tester.ensureSemantics();
    await _pump(tester);
    final node = tester.getSemantics(find.byType(Karamuk));
    expect(node.label, karamukLabel);
    expect(karamukLabel, 'Karamuk, kedi');
    expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isFalse);
    await _unmount(tester);
    handle.dispose();
  });

  group('motion loop lifecycle', () {
    testWidgets('idle ticks only at the moments the pose can change', (
      tester,
    ) async {
      final clock = _FakeClock();
      await _pumpEnv(tester, ValueNotifier(_Env()), clock);
      final readsAtStart = clock.reads;
      for (var i = 0; i < 40; i++) {
        await clock.advance(tester, const Duration(milliseconds: 50));
      }
      // 2 s of calm breathing: far fewer samples than one per 33 ms (60).
      expect(clock.reads - readsAtStart, lessThan(30));
      await _unmount(tester);
    });

    testWidgets('the first blink comes after 2.5 to 6 s and is animated', (
      tester,
    ) async {
      final clock = _FakeClock();
      await _pumpEnv(tester, ValueNotifier(_Env()), clock);
      Duration? firstBlink;
      var peak = 0.0;
      for (var ms = 0; ms < 8000; ms += 10) {
        await clock.advance(tester, const Duration(milliseconds: 10));
        final blink = _pose(tester).blink;
        if (blink > 0) firstBlink ??= clock.now;
        if (blink > peak) peak = blink;
      }
      expect(firstBlink, isNotNull);
      expect(firstBlink!.inMilliseconds, inInclusiveRange(2400, 6100));
      expect(peak, greaterThan(0.8));
      await _unmount(tester);
    });

    testWidgets('pausing the app stops the loop, resuming restarts it', (
      tester,
    ) async {
      final clock = _FakeClock();
      await _pumpEnv(tester, ValueNotifier(_Env()), clock);
      await clock.advance(tester, const Duration(seconds: 1));
      expect(clock.reads, greaterThan(0));

      for (final step in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(step);
      }
      final paused = clock.reads;
      for (var i = 0; i < 30; i++) {
        await clock.advance(tester, const Duration(seconds: 1));
      }
      expect(clock.reads, paused, reason: 'no timer runs while paused');

      for (final step in [
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(step);
      }
      await clock.advance(tester, const Duration(seconds: 1));
      expect(clock.reads, greaterThan(paused));
      await _unmount(tester);
    });

    testWidgets('hidden stops the loop too', (tester) async {
      final clock = _FakeClock();
      await _pumpEnv(tester, ValueNotifier(_Env()), clock);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      final hidden = clock.reads;
      await clock.advance(tester, const Duration(seconds: 20));
      expect(clock.reads, hidden);
      await _unmount(tester);
    });

    testWidgets('a disabled TickerMode (hidden route) stops the loop', (
      tester,
    ) async {
      final clock = _FakeClock();
      final env = ValueNotifier(_Env());
      await _pumpEnv(tester, env, clock);
      await clock.advance(tester, const Duration(seconds: 1));

      env.value = _Env(tickers: false);
      await tester.pump();
      final muted = clock.reads;
      for (var i = 0; i < 20; i++) {
        await clock.advance(tester, const Duration(seconds: 1));
      }
      expect(clock.reads, muted);

      env.value = _Env();
      await tester.pump();
      await clock.advance(tester, const Duration(seconds: 1));
      expect(clock.reads, greaterThan(muted));
      await _unmount(tester);
    });

    testWidgets('reduce motion switched on at runtime stops the loop', (
      tester,
    ) async {
      final clock = _FakeClock();
      final env = ValueNotifier(_Env());
      final notifier = await _pumpEnv(tester, env, clock);
      notifier.emit(_detected(10));
      await tester.pump();
      await clock.advance(tester, const Duration(milliseconds: 50));

      env.value = _Env(reduceMotion: true);
      await tester.pump();
      expect(_pose(tester), MascotPose.curious, reason: 'static pose at once');
      final stopped = clock.reads;
      for (var i = 0; i < 20; i++) {
        await clock.advance(tester, const Duration(seconds: 1));
      }
      expect(clock.reads, stopped);
      expect(_pose(tester), MascotPose.curious);

      env.value = _Env();
      await tester.pump();
      await clock.advance(tester, const Duration(seconds: 1));
      expect(clock.reads, greaterThan(stopped), reason: 'restarts when off');
      await _unmount(tester);
    });

    testWidgets('spooked needs no loop at all', (tester) async {
      final clock = _FakeClock();
      final notifier = await _pumpEnv(tester, ValueNotifier(_Env()), clock);
      await _spook(tester, notifier);
      await _settle(tester);
      final reads = clock.reads;
      for (var i = 0; i < 10; i++) {
        await clock.advance(tester, const Duration(seconds: 1));
      }
      expect(clock.reads, reads);
      await _unmount(tester);
    });

    group('purr loop', () {
      Future<FakeTunerNotifier> celebrate(
        WidgetTester tester,
        ValueNotifier<_Env> env,
        _FakeClock clock,
      ) async {
        final notifier = await _pumpEnv(tester, env, clock);
        notifier.emit(_listening(done: {0, 1, 2, 3, 4}));
        await tester.pump();
        notifier.emit(_listening(done: {0, 1, 2, 3, 4, 5}));
        await tester.pump();
        await clock.advance(tester, const Duration(milliseconds: 400));
        return notifier;
      }

      testWidgets('runs on the one demand timer, about once per frame', (
        tester,
      ) async {
        final clock = _FakeClock();
        await celebrate(tester, ValueNotifier(_Env()), clock);
        final start = clock.reads;
        for (var i = 0; i < 20; i++) {
          await clock.advance(tester, const Duration(milliseconds: 50));
        }
        // 1 s of purring: one sample per 33 ms, not per 1 ms, not none.
        expect(clock.reads - start, inInclusiveRange(25, 40));
        await _unmount(tester);
      });

      testWidgets('the chest pulses, the paws alternate, the head sways', (
        tester,
      ) async {
        final clock = _FakeClock();
        await celebrate(tester, ValueNotifier(_Env()), clock);
        final pulses = <double>{};
        var leftUp = 0;
        var rightUp = 0;
        var both = 0;
        var headMin = 99.0;
        var headMax = -99.0;
        for (var ms = 0; ms < 1800; ms += 33) {
          await clock.advance(tester, const Duration(milliseconds: 33));
          final pose = _pose(tester);
          pulses.add(pose.bodyPulse);
          if (pose.pawLiftLeft > 3) leftUp++;
          if (pose.pawLiftRight > 3) rightUp++;
          if (pose.pawLiftLeft > 1 && pose.pawLiftRight > 1) both++;
          headMin = headMin < pose.headShiftX ? headMin : pose.headShiftX;
          headMax = headMax > pose.headShiftX ? headMax : pose.headShiftX;
          expect(pose.pawLiftLeft, inInclusiveRange(0, 7.0001));
          expect(pose.pawLiftRight, inInclusiveRange(0, 7.0001));
          expect(pose.purr, 1);
        }
        expect(pulses.length, greaterThan(8), reason: 'the chest moves');
        expect(pulses.reduce((a, b) => a > b ? a : b), lessThan(0.0285));
        expect(leftUp, greaterThan(3));
        expect(rightUp, greaterThan(3));
        expect(both, 0, reason: 'one paw kneads at a time');
        expect(headMin, lessThan(-3));
        expect(headMax, greaterThan(2));
        await _unmount(tester);
      });

      testWidgets('stops at the end of the hold and settles to idle', (
        tester,
      ) async {
        final clock = _FakeClock();
        await celebrate(tester, ValueNotifier(_Env()), clock);
        await clock.advance(tester, mascotCelebrationDwell);
        await clock.advance(tester, const Duration(milliseconds: 400));
        final pose = _pose(tester);
        expect(pose.purr, 0);
        expect(pose.pawLiftLeft, 0);
        expect(pose.pawLiftRight, 0);
        expect(pose.headShiftX, 0);
        final reads = clock.reads;
        await clock.advance(tester, const Duration(milliseconds: 20));
        expect(clock.reads - reads, lessThan(3), reason: 'idle ticks, no purr');
        await _unmount(tester);
      });

      for (final target in ['idle', 'curious', 'spooked']) {
        testWidgets('celebration -> $target hands the loop over, no jump', (
          tester,
        ) async {
          final clock = _FakeClock();
          final notifier = await celebrate(
            tester,
            ValueNotifier(_Env()),
            clock,
          );
          const everyString = {0, 1, 2, 3, 4, 5};
          switch (target) {
            case 'curious':
              notifier.emit(_detected(10, done: everyString));
              await tester.pump();
            case 'spooked':
              for (var i = 0; i < 6; i++) {
                notifier.emit(_detected(45, done: everyString));
                await tester.pump();
              }
          }
          // Up to 1 ms before the hold ends the loop is mid-phase.
          await clock.advance(
            tester,
            mascotCelebrationDwell - const Duration(milliseconds: 401),
          );
          final last = _pose(tester);
          expect(last.purr, 1);
          expect(last.pawLiftLeft, greaterThan(3), reason: 'mid-phase');
          // The hold ends here: the first tween frame is the last purr frame.
          await clock.advance(tester, const Duration(milliseconds: 1));
          final first = _pose(tester);
          final loop = MascotPurr.at(const Duration(milliseconds: 2500));
          expect(first.headShiftX, closeTo(loop.headShiftX, 1e-9));
          expect(first.pawLiftLeft, closeTo(loop.pawLiftLeft, 1e-9));
          expect(first.pawLiftRight, closeTo(loop.pawLiftRight, 1e-9));
          expect(first.bodyPulse, closeTo(loop.bodyPulse, 1e-9));
          expect((first.headShiftX - last.headShiftX).abs(), lessThan(0.05));
          expect((first.pawLiftLeft - last.pawLiftLeft).abs(), lessThan(0.4));
          expect((first.bodyPulse - last.bodyPulse).abs(), lessThan(0.003));
          await _settle(tester);
          final settled = _pose(tester);
          expect(settled.purr, 0);
          expect(settled.pawLiftLeft, 0);
          expect(settled.headShiftX, 0);
          expect(settled.bodyPulse, 0);
          await _unmount(tester);
        });
      }

      testWidgets('leaving 100 ms into the entry (mid-tween) does not jump', (
        tester,
      ) async {
        final clock = _FakeClock();
        final notifier = await _pumpEnv(tester, ValueNotifier(_Env()), clock);
        notifier.emit(_listening(done: {0, 1, 2, 3, 4}));
        await tester.pump();
        notifier.emit(_listening(done: {0, 1, 2, 3, 4, 5}));
        await tester.pump();
        await clock.advance(tester, const Duration(milliseconds: 100));
        final before = _pose(tester);
        expect(before.purr, inExclusiveRange(0.1, 0.9), reason: 'mid-tween');
        // Losing the microphone cancels the hold at once.
        notifier.emit(const PermissionRequired(permanentlyDenied: false));
        await tester.pump();
        final after = _pose(tester);
        for (final (a, b) in [
          (before.purr, after.purr),
          (before.headShiftX, after.headShiftX),
          (before.headShiftY, after.headShiftY),
          (before.headTilt, after.headTilt),
          (before.pawLiftLeft, after.pawLiftLeft),
          (before.pawLiftRight, after.pawLiftRight),
          (before.bodyPulse, after.bodyPulse),
          (before.tailWag, after.tailWag),
        ]) {
          expect(b, closeTo(a, 1e-9));
        }
        await _settle(tester);
        expect(_pose(tester).purr, 0);
        await _unmount(tester);
      });

      testWidgets('breath and look do not snap to 0 entering a purr or fear', (
        tester,
      ) async {
        for (final fear in [false, true]) {
          final clock = _FakeClock();
          final notifier = await _pumpEnv(tester, ValueNotifier(_Env()), clock);
          // The idle breath peaks (1.5 units) at 1.8 s.
          await clock.advance(tester, const Duration(milliseconds: 1800));
          final before = _pose(tester);
          expect(before.breath, greaterThan(1.0));
          if (fear) {
            await _spook(tester, notifier);
          } else {
            notifier.emit(_listening(done: {0, 1, 2, 3, 4}));
            await tester.pump();
            notifier.emit(_listening(done: {0, 1, 2, 3, 4, 5}));
            await tester.pump();
          }
          final first = _pose(tester);
          expect(
            first.breath,
            closeTo(before.breath, 1e-9),
            reason: 'fear $fear',
          );
          await clock.advance(tester, const Duration(milliseconds: 400));
          expect(_pose(tester).breath, 0, reason: 'then it settles');
          await _unmount(tester);
        }
      });

      testWidgets('no timer while the app is hidden or the route is off', (
        tester,
      ) async {
        final clock = _FakeClock();
        final env = ValueNotifier(_Env());
        await celebrate(tester, env, clock);
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
        final hidden = clock.reads;
        for (var i = 0; i < 10; i++) {
          await clock.advance(tester, const Duration(milliseconds: 100));
        }
        expect(clock.reads, hidden);
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await clock.advance(tester, const Duration(milliseconds: 100));
        expect(clock.reads, greaterThan(hidden));

        env.value = _Env(tickers: false);
        await tester.pump();
        final muted = clock.reads;
        for (var i = 0; i < 10; i++) {
          await clock.advance(tester, const Duration(milliseconds: 100));
        }
        expect(clock.reads, muted);
        await _unmount(tester);
      });

      testWidgets('reduce motion at runtime freezes the static purr frame', (
        tester,
      ) async {
        final clock = _FakeClock();
        final env = ValueNotifier(_Env());
        await celebrate(tester, env, clock);
        env.value = _Env(reduceMotion: true);
        await tester.pump();
        expect(_pose(tester), MascotPose.celebration);
        final stopped = clock.reads;
        for (var i = 0; i < 20; i++) {
          await clock.advance(tester, const Duration(milliseconds: 100));
        }
        expect(clock.reads, stopped);
        expect(_pose(tester), MascotPose.celebration);
        await _unmount(tester);
      });
    });
  });

  group('hold timers', () {
    testWidgets('a celebration within the done hold replaces its timer', (
      tester,
    ) async {
      final notifier = await _pump(tester, reduceMotion: true);
      notifier.emit(_listening(done: {2}));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1000));
      expect(_pose(tester).slowBlink, 1);

      notifier.emit(_listening(done: {0, 1, 2, 3, 4, 5}));
      await tester.pump();
      expect(_pose(tester).purr, 1);
      // The old done timer would fire here (1.5 s after the first event).
      await tester.pump(const Duration(milliseconds: 600));
      expect(
        _pose(tester).purr,
        1,
        reason: 'the stale done timer must not end the celebration',
      );
      await tester.pump(const Duration(milliseconds: 1800));
      expect(_pose(tester).purr, 1);
      await tester.pump(const Duration(milliseconds: 200));
      expect(_pose(tester).purr, 0);
      expect(_pose(tester).slowBlink, 0);
      await _unmount(tester);
    });
  });

  testWidgets('the art is warmed after the first frame, not in it', (
    tester,
  ) async {
    final notifier = FakeTunerNotifier(_listening());
    await tester.pumpWidget(
      ProviderScope(
        overrides: [tunerProvider.overrideWith(() => notifier)],
        child: MaterialApp(
          home: Scaffold(body: Karamuk(random: Random(1))),
        ),
      ),
    );
    final paint = find.descendant(
      of: find.byType(Karamuk),
      matching: find.byType(CustomPaint),
    );
    expect(paint, findsNothing, reason: 'first frame: nothing parsed yet');
    await tester.pump();
    expect(paint, findsOneWidget);
    await _unmount(tester);
  });

  testWidgets('sits in a repaint boundary and has the bar-slot size', (
    tester,
  ) async {
    await _pump(tester);
    expect(
      find.descendant(
        of: find.byType(Karamuk),
        matching: find.byType(RepaintBoundary),
      ),
      findsWidgets,
    );
    final size = tester.getSize(find.byType(Karamuk));
    expect(size.height, karamukHeight);
    expect(size.width, karamukWidth);
    await _unmount(tester);
  });
}
