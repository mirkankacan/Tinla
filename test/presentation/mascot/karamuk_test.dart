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

  testWidgets('idle moves by itself with motion on (breathing, blinks)', (
    tester,
  ) async {
    await _pump(tester);
    final seen = <MascotPose>{};
    for (var i = 0; i < 400; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      seen.add(_pose(tester));
    }
    expect(seen.length, greaterThan(5));
    expect(seen.any((p) => p.blink > 0), isTrue);
    await _unmount(tester);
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
