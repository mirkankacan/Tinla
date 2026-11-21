import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tinla/domain/entities/tuning.dart';
import 'package:tinla/domain/tunings.dart';
import 'package:tinla/presentation/headstock_geometry.dart';
import 'package:tinla/presentation/instrument_headstock.dart';
import 'package:tinla/presentation/theme.dart';

import '../support/fake_tuner_notifier.dart';

const _colors = TunerColors.standard;
const _canvasSize = Size(350, 440);

final _guitar = standardTuning;
final _baglama = defaultTuningFor(Instrument.baglama);

/// Paint stores colours as float32, so compare the 8-bit value.
bool _is(Color actual, Color expected) =>
    actual.toARGB32() == expected.toARGB32();

typedef _Calls = ({List<(RRect, Paint)> rrects, List<(Path, Paint)> paths});

Widget _app({
  required Tuning tuning,
  int? detected,
  int? locked,
  Set<int> done = const {},
  bool inTune = false,
  ValueChanged<int>? onTap,
}) => MaterialApp(
  theme: buildTunerTheme(),
  home: Scaffold(
    body: Center(
      child: SizedBox.fromSize(
        size: _canvasSize,
        child: InstrumentHeadstock(
          tuning: tuning,
          detectedIndex: detected,
          lockedIndex: locked,
          doneIndices: done,
          detectedInTune: inTune,
          onTapString: onTap ?? (_) {},
        ),
      ),
    ),
  ),
);

Future<void> _pump(
  WidgetTester tester, {
  required Tuning tuning,
  int? detected,
  int? locked,
  Set<int> done = const {},
  bool inTune = false,
  ValueChanged<int>? onTap,
}) async {
  tester.view.physicalSize = _canvasSize;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    _app(
      tuning: tuning,
      detected: detected,
      locked: locked,
      done: done,
      inTune: inTune,
      onTap: onTap,
    ),
  );
  // Let the 120 ms lit transition finish.
  await tester.pump(const Duration(milliseconds: 200));
}

_Calls _calls(WidgetTester tester) {
  final finder = find.byKey(const Key('headstock-canvas'));
  final paint = tester.widget<CustomPaint>(finder);
  final canvas = TestRecordingCanvas();
  paint.painter!.paint(canvas, tester.getSize(finder));
  final rrects = <(RRect, Paint)>[];
  final paths = <(Path, Paint)>[];
  for (final call in canvas.invocations) {
    final arguments = call.invocation.positionalArguments;
    if (call.invocation.memberName == #drawRRect) {
      rrects.add((arguments[0] as RRect, arguments[1] as Paint));
    } else if (call.invocation.memberName == #drawPath) {
      paths.add((arguments[0] as Path, arguments[1] as Paint));
    }
  }
  return (rrects: rrects, paths: paths);
}

List<RRect> _fills(_Calls calls, Color color) => [
  for (final (rrect, paint) in calls.rrects)
    if (paint.style == PaintingStyle.fill && _is(paint.color, color)) rrect,
];

List<(RRect, Paint)> _rings(_Calls calls, Color color) => [
  for (final (rrect, paint) in calls.rrects)
    if (paint.style == PaintingStyle.stroke &&
        _is(paint.color, color) &&
        paint.strokeWidth >= 3 &&
        rrect.width > 50 &&
        rrect.height > 25 &&
        rrect.width < 70)
      (rrect, paint),
];

List<Path> _stringLines(_Calls calls, Color color) => [
  for (final (path, paint) in calls.paths)
    if (paint.style == PaintingStyle.stroke &&
        _is(paint.color, color) &&
        paint.strokeWidth == 3.5)
      path,
];

void main() {
  setUpAll(loadTunerFont);

  group('geometry', () {
    test('guitar has 6 pegs, 3 per side, layout D A E / G B E', () {
      final geometry = HeadstockGeometry.of(Instrument.guitar);
      expect(geometry.pegs, hasLength(6));
      final left = geometry.pegs.where((peg) => peg.onLeft).toList()
        ..sort((a, b) => a.plate.top.compareTo(b.plate.top));
      final right = geometry.pegs.where((peg) => !peg.onLeft).toList()
        ..sort((a, b) => a.plate.top.compareTo(b.plate.top));
      expect([for (final peg in left) peg.course], [2, 1, 0]);
      expect([for (final peg in right) peg.course], [3, 4, 5]);
    });

    test('baglama has 7 pegs staggered 2/2/3 in 3 bands', () {
      final geometry = HeadstockGeometry.of(Instrument.baglama);
      expect(geometry.pegs, hasLength(7));
      expect(
        [for (var c = 0; c < 3; c++) geometry.pegsOf(c).length],
        [2, 2, 3],
      );
      expect(geometry.bands, hasLength(3));
      for (final peg in geometry.pegs) {
        expect(
          geometry.bands[peg.course].contains(peg.plate.center),
          isTrue,
          reason: 'peg of course ${peg.course} lies in its band',
        );
      }
    });
  });

  group('guitar', () {
    testWidgets('6 pegs, each a touch target of at least 48 dp', (
      tester,
    ) async {
      await _pump(tester, tuning: _guitar);
      for (var course = 0; course < 6; course++) {
        final size = tester.getSize(find.byKey(Key('peg-$course')));
        expect(size.width, greaterThanOrEqualTo(48));
        expect(size.height, greaterThanOrEqualTo(48));
      }
      expect(find.byKey(const Key('peg-6')), findsNothing);
    });

    testWidgets('pegs sit D A E on the left and G B E on the right', (
      tester,
    ) async {
      await _pump(tester, tuning: _guitar);
      Offset at(int course) => tester.getCenter(find.byKey(Key('peg-$course')));
      expect(at(2).dx, lessThan(175));
      expect(at(1).dx, lessThan(175));
      expect(at(0).dx, lessThan(175));
      expect(at(3).dx, greaterThan(175));
      expect(at(4).dx, greaterThan(175));
      expect(at(5).dx, greaterThan(175));
      expect(at(2).dy, lessThan(at(1).dy));
      expect(at(1).dy, lessThan(at(0).dy));
      expect(at(3).dy, lessThan(at(4).dy));
      expect(at(4).dy, lessThan(at(5).dy));
    });

    testWidgets('tapping a peg reports its course', (tester) async {
      final taps = <int>[];
      await _pump(tester, tuning: _guitar, onTap: taps.add);
      await tester.tap(find.byKey(const Key('peg-4')));
      await tester.tap(find.byKey(const Key('peg-0')));
      expect(taps, [4, 0]);
    });

    testWidgets('pegs are labelled from TuningString.label', (tester) async {
      final handle = tester.ensureSemantics();
      await _pump(tester, tuning: _guitar);
      for (final string in _guitar.strings) {
        expect(find.bySemanticsLabel(string.label), findsOneWidget);
      }
      handle.dispose();
    });

    testWidgets('no pitch: no plate lit, no coloured string line', (
      tester,
    ) async {
      await _pump(tester, tuning: _guitar);
      final calls = _calls(tester);
      expect(_fills(calls, _colors.copperLight), isEmpty);
      expect(_stringLines(calls, _colors.copperLight), isEmpty);
      expect(_stringLines(calls, _colors.inTune), isEmpty);
      expect(_rings(calls, _colors.copperLight), isEmpty);
    });

    testWidgets('detected string: plate lit, ring, lit string line', (
      tester,
    ) async {
      await _pump(tester, tuning: _guitar, detected: 1);
      final calls = _calls(tester);
      final lit = _fills(calls, _colors.copperLight);
      expect(lit, hasLength(1));
      expect(
        lit.single.center,
        HeadstockGeometry.guitar.pegsOf(1).single.plate.center,
      );
      expect(_rings(calls, _colors.copperLight), hasLength(1));
      expect(_stringLines(calls, _colors.copperLight), hasLength(1));
      expect(_stringLines(calls, _colors.inTune), isEmpty);
    });

    testWidgets('locked string without a pitch shows a thick ring', (
      tester,
    ) async {
      await _pump(tester, tuning: _guitar, locked: 3);
      final rings = _rings(_calls(tester), _colors.copperLight);
      expect(rings, hasLength(1));
      expect(rings.single.$2.strokeWidth, greaterThan(3));
      expect(_fills(_calls(tester), _colors.copperLight), isEmpty);
    });

    testWidgets(
      'a done string draws the inverted plate and a green line over its '
      'full length',
      (tester) async {
        await _pump(tester, tuning: _guitar, done: {1});
        final calls = _calls(tester);
        final inverted = _fills(calls, _colors.enamelWhite);
        expect(inverted, hasLength(1));
        expect(
          inverted.single.center,
          HeadstockGeometry.guitar.pegsOf(1).single.plate.center,
        );
        final lines = _stringLines(calls, _colors.inTune);
        expect(lines, hasLength(1));
        final bounds = lines.single.getBounds();
        // From the post at the head (y 120) through the nut to the neck bottom.
        expect(bounds.top, closeTo(120, 0.5));
        expect(bounds.bottom, closeTo(_canvasSize.height, 0.5));
        // The plate border of a done string is green.
        expect(
          calls.rrects.any(
            (entry) =>
                entry.$2.style == PaintingStyle.stroke &&
                _is(entry.$2.color, _colors.inTune) &&
                entry.$1.center == inverted.single.center,
          ),
          isTrue,
        );
      },
    );

    testWidgets('a detected in-tune string turns its line and ring green', (
      tester,
    ) async {
      await _pump(tester, tuning: _guitar, detected: 2, inTune: true);
      final calls = _calls(tester);
      final lines = _stringLines(calls, _colors.inTune);
      expect(lines, hasLength(1));
      expect(lines.single.getBounds().top, closeTo(50, 0.5));
      expect(lines.single.getBounds().bottom, closeTo(440, 0.5));
      expect(_rings(calls, _colors.inTune), hasLength(1));
      expect(_stringLines(calls, _colors.copperLight), isEmpty);
    });

    testWidgets('lit state eases in over 120 ms', (tester) async {
      await _pump(tester, tuning: _guitar);
      await tester.pumpWidget(_app(tuning: _guitar, detected: 0));
      await tester.pump(const Duration(milliseconds: 60));
      // Half way: not yet the full lit colour.
      expect(_fills(_calls(tester), _colors.copperLight), isEmpty);
      await tester.pump(const Duration(milliseconds: 100));
      expect(_fills(_calls(tester), _colors.copperLight), hasLength(1));
    });
  });

  group('repaint and animation economy', () {
    CustomPainter painterOf(WidgetTester tester) => tester
        .widget<CustomPaint>(find.byKey(const Key('headstock-canvas')))
        .painter!;

    testWidgets('rebuilding with identical input does not restart the '
        'transition', (tester) async {
      await _pump(tester, tuning: _guitar, detected: 1);
      expect(tester.hasRunningAnimations, isFalse);
      await tester.pumpWidget(_app(tuning: _guitar, detected: 1));
      expect(tester.hasRunningAnimations, isFalse);
      await tester.pumpWidget(_app(tuning: _guitar, detected: 2));
      expect(tester.hasRunningAnimations, isTrue);
    });

    testWidgets('shouldRepaint is false for identical input', (tester) async {
      await _pump(tester, tuning: _guitar, detected: 1, locked: 3, done: {0});
      final first = painterOf(tester);
      await tester.pumpWidget(
        _app(tuning: _guitar, detected: 1, locked: 3, done: {0}),
      );
      await tester.pump(const Duration(milliseconds: 200));
      final second = painterOf(tester);
      expect(identical(first, second), isFalse);
      expect(second.shouldRepaint(first), isFalse);
    });

    testWidgets('shouldRepaint is true when a level, the lock or the '
        'labels change', (tester) async {
      await _pump(tester, tuning: _guitar, detected: 1);
      final before = painterOf(tester);
      await tester.pumpWidget(_app(tuning: _guitar, detected: 2));
      await tester.pump(const Duration(milliseconds: 200));
      expect(painterOf(tester).shouldRepaint(before), isTrue);

      await tester.pumpWidget(_app(tuning: _guitar, detected: 2, locked: 0));
      await tester.pump(const Duration(milliseconds: 200));
      final locked = painterOf(tester);
      expect(locked.shouldRepaint(before), isTrue);

      await tester.pumpWidget(
        _app(tuning: allTunings[3], detected: 2, locked: 0),
      );
      await tester.pump(const Duration(milliseconds: 200));
      expect(painterOf(tester).shouldRepaint(locked), isTrue);
    });
  });

  group('baglama', () {
    testWidgets('3 touch bands of at least 48 dp, labelled Alt Orta Üst', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await _pump(tester, tuning: _baglama);
      for (var course = 0; course < 3; course++) {
        final size = tester.getSize(find.byKey(Key('band-$course')));
        expect(size.height, greaterThanOrEqualTo(48));
        expect(size.width, greaterThanOrEqualTo(48));
      }
      expect(find.byKey(const Key('band-3')), findsNothing);
      expect(find.bySemanticsLabel('Alt: La (A)'), findsOneWidget);
      expect(find.bySemanticsLabel('Orta: Re (D)'), findsOneWidget);
      expect(find.bySemanticsLabel('Üst: Sol (G)'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('tapping a band reports its course', (tester) async {
      final taps = <int>[];
      await _pump(tester, tuning: _baglama, onTap: taps.add);
      await tester.tap(find.byKey(const Key('band-2')));
      await tester.tap(find.byKey(const Key('band-1')));
      expect(taps, [2, 1]);
    });

    testWidgets('a detected course lights every one of its pegs', (
      tester,
    ) async {
      await _pump(tester, tuning: _baglama, detected: 2);
      final calls = _calls(tester);
      expect(_fills(calls, _colors.copperLight), hasLength(3));
      expect(_rings(calls, _colors.copperLight), hasLength(3));
      expect(_stringLines(calls, _colors.copperLight), hasLength(1));
    });

    testWidgets('a done course inverts both plates and greens its line', (
      tester,
    ) async {
      await _pump(tester, tuning: _baglama, done: {1});
      final calls = _calls(tester);
      expect(_fills(calls, _colors.enamelWhite), hasLength(2));
      final lines = _stringLines(calls, _colors.inTune);
      expect(lines, hasLength(1));
      expect(lines.single.getBounds().top, closeTo(96, 0.5));
      expect(lines.single.getBounds().bottom, closeTo(440, 0.5));
    });

    testWidgets('no pitch: nothing lit', (tester) async {
      await _pump(tester, tuning: _baglama);
      final calls = _calls(tester);
      expect(_fills(calls, _colors.copperLight), isEmpty);
      expect(_stringLines(calls, _colors.copperLight), isEmpty);
    });
  });
}
