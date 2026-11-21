import 'dart:ui' show SemanticsAction;
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tinla/domain/tunings.dart';
import 'package:tinla/presentation/mascot/karamuk.dart';
import 'package:tinla/presentation/mascot/mascot_mood.dart';
import 'package:tinla/presentation/mascot/mascot_painter.dart';
import 'package:tinla/presentation/mascot/mascot_pose.dart';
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
    expect(pose.happy, 0);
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

  testWidgets('losing the pitch calms it down', (tester) async {
    final notifier = await _pump(tester);
    notifier.emit(_detected(10));
    await tester.pump();
    await _settle(tester);
    notifier.emit(_listening());
    await tester.pump();
    await _settle(tester);
    expect(_pose(tester).curiosity, 0);
    await _unmount(tester);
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
    await tester.pump(const Duration(milliseconds: 150));
    expect(_pose(tester).tuftPop, inExclusiveRange(0.05, 0.95));
    await tester.pump(const Duration(milliseconds: 200));
    expect(_pose(tester).tuftPop, 0);
    await _unmount(tester);
  });

  testWidgets('a string becoming done: happy for 1.5 s, then back', (
    tester,
  ) async {
    final notifier = await _pump(tester);
    notifier.emit(_listening(done: {2}));
    await tester.pump();
    await _settle(tester);
    expect(_pose(tester).happy, 1);
    await tester.pump(const Duration(milliseconds: 1000));
    expect(_pose(tester).happy, 1);
    await tester.pump(mascotDoneHold);
    await _settle(tester);
    expect(_pose(tester).happy, 0);
    await _unmount(tester);
  });

  testWidgets('every string done: celebration for 2.5 s', (tester) async {
    final notifier = await _pump(tester);
    notifier.emit(_listening(done: {0, 1, 2, 3, 4}));
    await tester.pump();
    notifier.emit(_listening(done: {0, 1, 2, 3, 4, 5}));
    await tester.pump();
    await _settle(tester);
    expect(_pose(tester).celebrate, 1);
    await tester.pump(mascotCelebrationHold);
    await _settle(tester);
    expect(_pose(tester).celebrate, 0);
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

    testWidgets('spooked and celebration need no loop at all', (tester) async {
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
  });

  group('hold timers', () {
    testWidgets('a celebration within the done hold replaces its timer', (
      tester,
    ) async {
      final notifier = await _pump(tester, reduceMotion: true);
      notifier.emit(_listening(done: {2}));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1000));
      expect(_pose(tester).happy, 1);

      notifier.emit(_listening(done: {0, 1, 2, 3, 4, 5}));
      await tester.pump();
      expect(_pose(tester).celebrate, 1);
      // The old done timer would fire here (1.5 s after the first event).
      await tester.pump(const Duration(milliseconds: 600));
      expect(
        _pose(tester).celebrate,
        1,
        reason: 'the stale done timer must not end the celebration',
      );
      await tester.pump(const Duration(milliseconds: 1800));
      expect(_pose(tester).celebrate, 1);
      await tester.pump(const Duration(milliseconds: 200));
      expect(_pose(tester).celebrate, 0);
      expect(_pose(tester).happy, 0);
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
