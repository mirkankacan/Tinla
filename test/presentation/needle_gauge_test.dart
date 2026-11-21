import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:tinla/presentation/needle_gauge.dart';
import 'package:tinla/presentation/theme.dart';

const _colors = TunerColors.standard;
const _size = Size(350, 44);

/// Paint stores colours as float32, so compare the 8-bit value.
bool _is(Color actual, Color expected) =>
    actual.toARGB32() == expected.toARGB32();

/// Everything the gauge draws, split into tick rectangles and the needle.
({List<(Rect, Color)> rects, List<(RRect, Color)> needles}) _paint({
  required double? cents,
  required bool inTune,
  Size size = _size,
}) {
  final canvas = TestRecordingCanvas();
  NeedleGaugePainter(
    cents: cents,
    inTune: inTune,
    colors: _colors,
  ).paint(canvas, size);
  final rects = <(Rect, Color)>[];
  final needles = <(RRect, Color)>[];
  for (final call in canvas.invocations) {
    final invocation = call.invocation;
    final arguments = invocation.positionalArguments;
    if (invocation.memberName == #drawRect) {
      rects.add((arguments[0] as Rect, (arguments[1] as Paint).color));
    } else if (invocation.memberName == #drawRRect) {
      needles.add((arguments[0] as RRect, (arguments[1] as Paint).color));
    }
  }
  return (rects: rects, needles: needles);
}

double _needleCenter(double? cents, {Size size = _size}) {
  final painted = _paint(cents: cents, inTune: false, size: size);
  expect(painted.needles, hasLength(1));
  return painted.needles.single.$1.center.dx;
}

void main() {
  const pixelsPerCent = (350 - 2 * needleGaugeMargin) / 100;

  group('needle position', () {
    test('0 cents sits exactly at width / 2', () {
      expect(_needleCenter(0), 175);
      expect(_needleCenter(0, size: const Size(333, 44)), 166.5);
    });

    test('scale is (width - 2 * margin) / 100 pixels per cent', () {
      expect(_needleCenter(10), closeTo(175 + 10 * pixelsPerCent, 1e-9));
      expect(_needleCenter(-12), closeTo(175 - 12 * pixelsPerCent, 1e-9));
    });

    test('+80 cents clamps to the right end of the scale', () {
      expect(_needleCenter(80), closeTo(175 + 50 * pixelsPerCent, 1e-9));
      expect(_needleCenter(80), _needleCenter(50));
    });

    test('-80 cents clamps to the left end of the scale', () {
      expect(_needleCenter(-80), closeTo(175 - 50 * pixelsPerCent, 1e-9));
    });

    test('the clamped needle stays inside the canvas', () {
      final right = _paint(cents: 500, inTune: false).needles.single.$1;
      final left = _paint(cents: -500, inTune: false).needles.single.$1;
      expect(right.right, lessThanOrEqualTo(_size.width));
      expect(left.left, greaterThanOrEqualTo(0));
    });

    test('needles at +x and -x are mirror images around the centre', () {
      for (final x in [1.0, 7.0, 23.5, 50.0, 80.0]) {
        final plus = _paint(cents: x, inTune: false).needles.single.$1;
        final minus = _paint(cents: -x, inTune: false).needles.single.$1;
        expect(plus.left + minus.right, closeTo(2 * 175, 1e-9));
        expect(plus.width, minus.width);
        expect(plus.top, minus.top);
        expect(plus.height, minus.height);
      }
    });

    test('no needle without a pitch', () {
      expect(_paint(cents: null, inTune: false).needles, isEmpty);
    });
  });

  group('needle colour', () {
    test('out of tune uses the warning colour only', () {
      final needle = _paint(cents: 20, inTune: false).needles.single;
      expect(_is(needle.$2, _colors.warning), isTrue);
    });

    test('in tune uses the in-tune colour', () {
      final needle = _paint(cents: 1, inTune: true).needles.single;
      expect(_is(needle.$2, _colors.inTune), isTrue);
    });
  });

  group('scale', () {
    List<Rect> ticks() => [
      for (final (rect, color) in _paint(cents: null, inTune: false).rects)
        if (_is(color, _colors.rulerMinor) || _is(color, _colors.stringLine))
          rect,
    ];

    test('major ticks at -50, 0 and +50, minor ticks every 10 cents', () {
      final painted = _paint(cents: null, inTune: false).rects;
      final majors = [
        for (final (rect, color) in painted)
          if (_is(color, _colors.stringLine)) rect.center.dx,
      ]..sort();
      final minors = [
        for (final (rect, color) in painted)
          if (_is(color, _colors.rulerMinor)) rect.center.dx,
      ]..sort();
      expect(majors, hasLength(3));
      expect(minors, hasLength(8));
      for (final (index, cents) in const [-50, 0, 50].indexed) {
        expect(
          majors[index],
          closeTo(175 + cents * pixelsPerCent, 1e-9),
          reason: 'major tick at $cents',
        );
      }
      for (final (index, cents) in const [
        -40,
        -30,
        -20,
        -10,
        10,
        20,
        30,
        40,
      ].indexed) {
        expect(
          minors[index],
          closeTo(175 + cents * pixelsPerCent, 1e-9),
          reason: 'minor tick at $cents',
        );
      }
    });

    test('the whole scale is mirror-symmetric around width / 2', () {
      final all = ticks();
      for (final rect in all) {
        final mirrored = Rect.fromLTRB(
          350 - rect.right,
          rect.top,
          350 - rect.left,
          rect.bottom,
        );
        expect(
          all.any(
            (other) =>
                (other.left - mirrored.left).abs() < 1e-9 &&
                (other.right - mirrored.right).abs() < 1e-9 &&
                other.top == mirrored.top &&
                other.bottom == mirrored.bottom,
          ),
          isTrue,
          reason: 'no mirror image for $rect',
        );
      }
    });

    test('major ticks are taller than minor ticks', () {
      final painted = _paint(cents: null, inTune: false).rects;
      final majorHeight = painted
          .firstWhere((entry) => _is(entry.$2, _colors.stringLine))
          .$1
          .height;
      final minorHeight = painted
          .firstWhere((entry) => _is(entry.$2, _colors.rulerMinor))
          .$1
          .height;
      expect(majorHeight, greaterThan(minorHeight));
    });

    test('centre line is copper and centred', () {
      final centre = _paint(
        cents: null,
        inTune: false,
      ).rects.where((entry) => _is(entry.$2, _colors.copper)).single.$1;
      expect(centre.center.dx, 175);
    });
  });

  test('repaints only when something visible changed', () {
    final base = NeedleGaugePainter(cents: 3, inTune: false, colors: _colors);
    expect(
      base.shouldRepaint(
        NeedleGaugePainter(cents: 3, inTune: false, colors: _colors),
      ),
      isFalse,
    );
    expect(
      base.shouldRepaint(
        NeedleGaugePainter(cents: 4, inTune: false, colors: _colors),
      ),
      isTrue,
    );
    expect(
      base.shouldRepaint(
        NeedleGaugePainter(cents: 3, inTune: true, colors: _colors),
      ),
      isTrue,
    );
  });
}
