import 'dart:ui' show Rect;

import 'package:flutter_test/flutter_test.dart';
import 'package:tinla/presentation/mascot/mascot_art.dart';
import 'package:tinla/presentation/mascot/mascot_art_types.dart';
import 'package:tinla/presentation/mascot/svg_path.dart';

void main() {
  group('parseSvgPath', () {
    test('absolute lines and close', () {
      final bounds = parseSvgPath('M10 20L30 20L30 50Z').getBounds();
      expect(bounds.left, 10);
      expect(bounds.top, 20);
      expect(bounds.right, 30);
      expect(bounds.bottom, 50);
    });

    test('compact numbers, signs and H/V', () {
      final bounds = parseSvgPath('M-5-5H5V5H-5Z').getBounds();
      expect(bounds.width, 10);
      expect(bounds.height, 10);
    });

    test('relative commands and implicit repeats', () {
      final bounds = parseSvgPath('m1 1 2 0 0 3z').getBounds();
      expect(bounds.right, 3);
      expect(bounds.bottom, 4);
    });

    test('curves keep to their control hull', () {
      final bounds = parseSvgPath('M0 0C0 10 10 10 10 0Q5 -10 0 0').getBounds();
      expect(bounds.left, greaterThanOrEqualTo(0));
      expect(bounds.right, lessThanOrEqualTo(10));
    });

    test('an arc is rejected, never silently dropped', () {
      expect(() => parseSvgPath('M0 0A5 5 0 0 1 10 0'), throwsFormatException);
    });

    test('numbers after Z are refused instead of looping', () {
      expect(() => parseSvgPath('M0 0L1 1Z1 2'), throwsFormatException);
      expect(() => parseSvgPath('M0 0L1 1z 3'), throwsFormatException);
    });

    Rect bounds(String d) => parseSvgPath(d).getBounds();

    test('S reflects the previous cubic control point', () {
      expect(
        bounds('M0 0C0 5 10 30 10 0S20 -10 20 0'),
        bounds('M0 0C0 5 10 30 10 0C10 -30 20 -10 20 0'),
      );
    });

    test('T reflects the previous quadratic control point', () {
      expect(
        bounds('M0 0Q5 10 10 0T20 0'),
        bounds('M0 0Q5 10 10 0Q15 -10 20 0'),
      );
    });

    test('relative c, s, q and t equal their absolute forms', () {
      expect(
        bounds('m1 1c0 10 10 10 10 0s10 -10 10 0'),
        bounds('M1 1C1 11 11 11 11 1S21 -9 21 1'),
      );
      expect(bounds('m1 1q5 10 10 0t10 0'), bounds('M1 1Q6 11 11 1T21 1'));
    });

    test('exponents and a leading plus are numbers', () {
      final rect = bounds('M+1e1 0L2E1 5');
      expect(rect.left, 10);
      expect(rect.right, 20);
      expect(bounds('M1.5e0 .5L3 1').left, 1.5);
    });

    test('a C repeats implicitly', () {
      expect(
        bounds('M0 0C0 1 1 1 1 0 2 -1 3 -1 3 0'),
        bounds('M0 0C0 1 1 1 1 0C2 -1 3 -1 3 0'),
      );
    });

    test('an empty M draws nothing', () {
      expect(parseSvgPath('M').getBounds().isEmpty, isTrue);
    });

    test('every path of the generated art parses', () {
      final lists = [
        mascotBody,
        mascotBodyTufts,
        mascotEarLeft,
        mascotEarRight,
        mascotFace,
        mascotMuzzle,
        mascotNose,
        mascotMouthOpen,
        mascotPawRaised,
        mascotFurTufts,
        mascotCheekTufts,
      ];
      var paths = 0;
      void walk(ArtNode node) {
        switch (node) {
          case ArtShape(:final d):
            if (d != null) {
              parseSvgPath(d);
              paths++;
            }
          case ArtGroup(:final children, :final clip):
            if (clip != null) parseSvgPath(clip);
            children.forEach(walk);
        }
      }

      lists.expand((l) => l).forEach(walk);
      expect(paths, greaterThan(20));
    });
  });

  group('tightPathBounds', () {
    test('excludes the control points of a curve', () {
      final path = parseSvgPath('M0 0Q50 100 100 0');
      expect(path.getBounds().bottom, 100);
      final tight = tightPathBounds(path);
      expect(tight.bottom, closeTo(50, 0.5));
      expect(tight.left, 0);
      expect(tight.right, closeTo(100, 1e-6));
    });

    test('equals the plain bounds for a polygon', () {
      final path = parseSvgPath('M10 20L30 20L30 50Z');
      expect(tightPathBounds(path), path.getBounds());
    });
  });

  group('SvgPolygonMorph', () {
    test('blends the points', () {
      final morph = SvgPolygonMorph('M0 0L10 0L10 10Z', 'M0 0L20 0L20 20Z');
      expect(morph.at(0).getBounds().right, 10);
      expect(morph.at(1).getBounds().right, 20);
      expect(morph.at(0.5).getBounds().bottom, 15);
    });

    test('exponent numbers blend too', () {
      final morph = SvgPolygonMorph('M0 0L1e1 0Z', 'M0 0L2E1 0Z');
      expect(morph.at(0.5).getBounds().right, 15);
    });

    test('different structure is refused', () {
      expect(
        () => SvgPolygonMorph('M0 0L1 1Z', 'M0 0L1 1L2 2Z'),
        throwsFormatException,
      );
    });

    test('every tail slice of the art morphs (same structure)', () {
      for (final morph in mascotTail) {
        if (morph.idle.d != null) {
          SvgPolygonMorph(morph.idle.d!, morph.puffed.d!);
        }
      }
    });
  });
}
