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

typedef _Calls = ({
  List<(RRect, Paint)> rrects,
  List<(Path, Paint)> paths,
  List<(Offset, Offset, Paint)> lines,
  List<Offset> circles,
});

extension on _Calls {
  /// Fret lines: 3 px strokes between the neck edges.
  List<(Offset, Offset, Paint)> get frets => [
    for (final line in lines)
      if (line.$3.strokeWidth == 3 && line.$1.dy == line.$2.dy) line,
  ];

  /// The faint frame of the solid neck: a fill and a stroke, copper tinted.
  List<(RRect, Paint)> get frames => [
    for (final (rrect, paint) in rrects)
      if (rrect.outerRect == const Rect.fromLTRB(1, 1, 349, 389))
        (rrect, paint),
  ];
}

/// The filled head-and-neck path: its bounds are exactly a baglama outline at
/// a 390 design height.
bool _isNeckPath(Path path) => [
  HeadstockGeometry.baglama,
  HeadstockGeometry.baglamaKisa,
].any((geometry) => geometry.headOutline(390).getBounds() == path.getBounds());

Color? _headFill(_Calls calls) {
  for (final (path, paint) in calls.paths) {
    if (paint.style == PaintingStyle.fill && _isNeckPath(path)) {
      return paint.color;
    }
  }
  return null;
}

Path _headFillPath(_Calls calls) => calls.paths
    .firstWhere(
      (entry) => entry.$2.style == PaintingStyle.fill && _isNeckPath(entry.$1),
    )
    .$1;

Widget _app({
  Size size = _canvasSize,
  required Tuning tuning,
  int? detected,
  int? locked,
  Set<int> done = const {},
  bool inTune = false,
  SazSize? sazSize,
  ValueChanged<int>? onTap,
}) => MaterialApp(
  theme: buildTunerTheme(),
  home: Scaffold(
    body: Center(
      child: SizedBox.fromSize(
        size: size,
        child: InstrumentHeadstock(
          tuning: tuning,
          detectedIndex: detected,
          lockedIndex: locked,
          doneIndices: done,
          detectedInTune: inTune,
          sazSize: sazSize,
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
  SazSize? sazSize,
  Size size = _canvasSize,
  ValueChanged<int>? onTap,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    _app(
      size: size,
      tuning: tuning,
      detected: detected,
      locked: locked,
      done: done,
      inTune: inTune,
      sazSize: sazSize,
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
  final lines = <(Offset, Offset, Paint)>[];
  final circles = <Offset>[];
  for (final call in canvas.invocations) {
    final arguments = call.invocation.positionalArguments;
    if (call.invocation.memberName == #drawRRect) {
      rrects.add((arguments[0] as RRect, arguments[1] as Paint));
    } else if (call.invocation.memberName == #drawPath) {
      paths.add((arguments[0] as Path, arguments[1] as Paint));
    } else if (call.invocation.memberName == #drawLine) {
      lines.add((
        arguments[0] as Offset,
        arguments[1] as Offset,
        arguments[2] as Paint,
      ));
    } else if (call.invocation.memberName == #drawCircle) {
      circles.add(arguments[0] as Offset);
    }
  }
  return (rrects: rrects, paths: paths, lines: lines, circles: circles);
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

  group('instrument and size switches', () {
    testWidgets('baglama -> guitar and back in one pump does not throw', (
      tester,
    ) async {
      await _pump(tester, tuning: _baglama, detected: 2, done: {1});
      await tester.pumpWidget(_app(tuning: _guitar, detected: 4, done: {0}));
      expect(tester.takeException(), isNull);
      await tester.pump(const Duration(milliseconds: 200));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(_app(tuning: _baglama, detected: 1));
      expect(tester.takeException(), isNull);
      await tester.pump(const Duration(milliseconds: 200));
      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('band-2')), findsOneWidget);
    });

    testWidgets('shouldRepaint is true when only the sap size changes', (
      tester,
    ) async {
      CustomPainter painterOf() => tester
          .widget<CustomPaint>(find.byKey(const Key('headstock-canvas')))
          .painter!;
      await _pump(tester, tuning: _baglama, sazSize: SazSize.uzunSap);
      final before = painterOf();
      await tester.pumpWidget(_app(tuning: _baglama, sazSize: SazSize.kisaSap));
      await tester.pump(const Duration(milliseconds: 200));
      expect(painterOf().shouldRepaint(before), isTrue);
    });
  });

  group('baglama sap styles', () {
    const short = Size(350, 390);

    List<Offset> inlays(_Calls calls) => calls.circles;

    testWidgets('fret count is 9 for uzun sap and 6 for kısa sap', (
      tester,
    ) async {
      await _pump(
        tester,
        tuning: _baglama,
        size: short,
        sazSize: SazSize.uzunSap,
      );
      expect(_calls(tester).frets, hasLength(9));
      await _pump(
        tester,
        tuning: _baglama,
        size: short,
        sazSize: SazSize.kisaSap,
      );
      expect(_calls(tester).frets, hasLength(6));
    });

    testWidgets('kısa sap has 2 inlay dots, uzun sap none', (tester) async {
      await _pump(
        tester,
        tuning: _baglama,
        size: short,
        sazSize: SazSize.uzunSap,
      );
      expect(inlays(_calls(tester)), isEmpty);
      await _pump(
        tester,
        tuning: _baglama,
        size: short,
        sazSize: SazSize.kisaSap,
      );
      final dots = inlays(_calls(tester));
      expect(dots, hasLength(2));
      expect(dots.map((dot) => dot.dx).toSet(), {175.0});
    });

    testWidgets('kısa sap is a solid copperDeep neck, uzun sap a raised one', (
      tester,
    ) async {
      await _pump(
        tester,
        tuning: _baglama,
        size: short,
        sazSize: SazSize.uzunSap,
      );
      expect(_headFill(_calls(tester)), isNotNull);
      expect(_is(_headFill(_calls(tester))!, _colors.surfaceRaised), isTrue);
      await _pump(
        tester,
        tuning: _baglama,
        size: short,
        sazSize: SazSize.kisaSap,
      );
      expect(_is(_headFill(_calls(tester))!, _colors.copperDeep), isTrue);
    });

    testWidgets('kısa sap neck is wider with sloped shoulders', (tester) async {
      await _pump(
        tester,
        tuning: _baglama,
        size: short,
        sazSize: SazSize.uzunSap,
      );
      final narrow = _headFillPath(_calls(tester)).getBounds();
      await _pump(
        tester,
        tuning: _baglama,
        size: short,
        sazSize: SazSize.kisaSap,
      );
      final wide = _headFillPath(_calls(tester)).getBounds();
      expect(wide.width, greaterThan(narrow.width));
    });

    testWidgets('kısa sap strings are light gold, frets are enamel dark', (
      tester,
    ) async {
      await _pump(
        tester,
        tuning: _baglama,
        size: short,
        sazSize: SazSize.kisaSap,
      );
      final calls = _calls(tester);
      expect(
        calls.lines.where((line) => _is(line.$3.color, _colors.copperGlow)),
        hasLength(6),
      );
      expect(
        calls.frets.every(
          (fret) => _is(fret.$3.color, buildTunerTheme().colorScheme.surface),
        ),
        isTrue,
      );
    });

    testWidgets('only kısa sap draws the faint copper frame', (tester) async {
      await _pump(
        tester,
        tuning: _baglama,
        size: short,
        sazSize: SazSize.uzunSap,
      );
      expect(_calls(tester).frames, isEmpty);
      await _pump(
        tester,
        tuning: _baglama,
        size: short,
        sazSize: SazSize.kisaSap,
      );
      expect(_calls(tester).frames, hasLength(2));
    });

    testWidgets('both necks keep the 7 pegs and 3 bands of 48 dp', (
      tester,
    ) async {
      for (final size in SazSize.values) {
        await _pump(tester, tuning: _baglama, size: short, sazSize: size);
        for (var course = 0; course < 3; course++) {
          expect(
            tester.getSize(find.byKey(Key('band-$course'))).height,
            greaterThanOrEqualTo(48),
          );
        }
      }
      expect(
        HeadstockGeometry.baglamaKisa.pegs,
        HeadstockGeometry.baglama.pegs,
      );
      expect(
        HeadstockGeometry.baglamaKisa.bands,
        HeadstockGeometry.baglama.bands,
      );
    });

    testWidgets('a done course on kısa sap gets a flat 9 px underlay, uzun '
        'sap none', (tester) async {
      List<Path> underlays(_Calls calls) => [
        for (final (path, paint) in calls.paths)
          if (paint.style == PaintingStyle.stroke &&
              paint.strokeWidth == 9 &&
              _is(paint.color, _colors.copperGlow))
            path,
      ];
      await _pump(
        tester,
        tuning: _baglama,
        size: short,
        sazSize: SazSize.kisaSap,
        done: {1},
      );
      final kisa = underlays(_calls(tester));
      expect(kisa, hasLength(1));
      expect(kisa.single.getBounds().bottom, closeTo(390, 5));
      await _pump(
        tester,
        tuning: _baglama,
        size: short,
        sazSize: SazSize.uzunSap,
        done: {1},
      );
      expect(underlays(_calls(tester)), isEmpty);
    });

    testWidgets('a done baglama plate carries a check mark, not a letter', (
      tester,
    ) async {
      List<Path> checks(_Calls calls) => [
        for (final (path, paint) in calls.paths)
          if (paint.style == PaintingStyle.stroke &&
              paint.strokeWidth == 3 &&
              _is(paint.color, _colors.doneLetter))
            path,
      ];
      await _pump(tester, tuning: _baglama, size: short, done: {1});
      expect(checks(_calls(tester)), hasLength(2));
      await _pump(tester, tuning: _baglama, size: short);
      expect(checks(_calls(tester)), isEmpty);
    });

    testWidgets('lit and done states still draw on the solid neck', (
      tester,
    ) async {
      await _pump(
        tester,
        tuning: _baglama,
        size: short,
        sazSize: SazSize.kisaSap,
        detected: 1,
        done: {0},
      );
      final calls = _calls(tester);
      expect(_fills(calls, _colors.copperLight), hasLength(2));
      expect(_fills(calls, _colors.enamelWhite), hasLength(2));
      final green = _stringLines(calls, _colors.inTune);
      expect(green, hasLength(1));
      expect(green.single.getBounds().top, closeTo(36, 0.5));
      expect(green.single.getBounds().bottom, closeTo(390, 0.5));
      expect(_stringLines(calls, _colors.copperLight), hasLength(1));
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
