import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:tinla/presentation/mascot/mascot_painter.dart';
import 'package:tinla/presentation/mascot/mascot_pose.dart';

const _size = Size(68, 60);
const _pupilColour = 0xFF07090B;
const _tailTuftColour = 0xFF0B0F14;
const _tipWhite = 0xFFFFFDF7;

List<Invocation> _record(MascotPose pose) {
  final canvas = TestRecordingCanvas();
  KaramukPainter(pose: pose).paint(canvas, _size);
  return [for (final call in canvas.invocations) call.invocation];
}

int? _colourOf(Invocation call) {
  final paint = call.positionalArguments.last;
  return paint is Paint ? paint.color.toARGB32() : null;
}

Iterable<Rect> _pupilOvals(List<Invocation> calls) => [
  for (final call in calls)
    if (call.memberName == #drawOval && _colourOf(call) == _pupilColour)
      call.positionalArguments.first as Rect,
];

int _count(List<Invocation> calls, Symbol member) =>
    calls.where((call) => call.memberName == member).length;

void main() {
  group('pupil dilation', () {
    test('slit pupils are narrow, round ones are wide', () {
      final slit = _pupilOvals(_record(MascotPose.idle)).toList();
      final round = _pupilOvals(
        _record(MascotPose.idle.copyWith(pupilDilation: 1)),
      ).toList();
      expect(slit, hasLength(2));
      expect(round, hasLength(2));
      expect(slit.first.width, closeTo(mascotPupilSlit * 2, 1e-6));
      expect(round.first.width, closeTo(mascotPupilRound * 2, 1e-6));
      expect(round.first.width, greaterThan(slit.first.width * 3));
    });

    test('30% dilation sits between (the curious look)', () {
      final width = _pupilOvals(
        _record(MascotPose.idle.copyWith(pupilDilation: 0.3)),
      ).first.width;
      expect(width, inExclusiveRange(7.2, 24.8));
    });
  });

  group('furrow', () {
    test('slants the lids, narrows the eye and drops the lid edge', () {
      final calm = MascotEyeGeometry.of(MascotPose.idle, left: true);
      final furrowed = MascotEyeGeometry.of(MascotPose.furrowed(1), left: true);
      expect(calm.lidSlant, 0);
      expect(furrowed.lidSlant, closeTo(23, 1e-9));
      expect(furrowed.upperLid, greaterThan(calm.upperLid));
      expect(furrowed.scaleY, lessThan(furrowed.scaleX));
      expect(calm.scaleY, calm.scaleX);
    });

    test('the right eye slants the other way', () {
      final left = MascotEyeGeometry.of(MascotPose.furrowed(1), left: true);
      final right = MascotEyeGeometry.of(MascotPose.furrowed(1), left: false);
      expect(left.furrow, right.furrow);
      expect(left.left, isTrue);
      expect(right.left, isFalse);
    });

    test('draws the lid shadow band and the rotated lids', () {
      final calm = _record(MascotPose.idle);
      final furrowed = _record(MascotPose.furrowed(1));
      expect(_count(furrowed, #drawRect), _count(calm, #drawRect) + 2);
      final slant = 23 * math.pi / 180;
      bool rotatedBy(List<Invocation> calls, double radians) => calls.any(
        (call) =>
            call.memberName == #rotate &&
            ((call.positionalArguments.first as double).abs() - radians).abs() <
                1e-9,
      );
      expect(rotatedBy(furrowed, slant), isTrue);
      expect(rotatedBy(calm, slant), isFalse);
    });

    test('changes the geometry, not just a flag', () {
      expect(MascotPose.furrowed(0.5) == MascotPose.furrowed(1), isFalse);
      final half = MascotEyeGeometry.of(MascotPose.furrowed(0.5), left: true);
      final full = MascotEyeGeometry.of(MascotPose.furrowed(1), left: true);
      expect(half.lidSlant, closeTo(11.5, 1e-9));
      expect(full.upperLid, greaterThan(half.upperLid));
    });
  });

  group('tufts', () {
    test('tuftPop 0 draws no tufts', () {
      final idle = _record(MascotPose.idle);
      expect(
        idle.where(
          (call) =>
              call.memberName == #drawPath &&
              _colourOf(call) == _tailTuftColour,
        ),
        isEmpty,
        reason: 'no tail tufts',
      );
      expect(
        idle.where(
          (call) =>
              call.memberName == #scale && call.positionalArguments.first == 0,
        ),
        isEmpty,
      );
    });

    test('tuftPop 1 draws the tufts: many more paths and the tail brush', () {
      final calm = _record(MascotPose.idle);
      final spooked = _record(MascotPose.spooked);
      expect(
        _count(spooked, #drawPath),
        greaterThan(_count(calm, #drawPath) + 5),
      );
      expect(
        spooked.where(
          (call) =>
              call.memberName == #drawPath &&
              _colourOf(call) == _tailTuftColour,
        ),
        isNotEmpty,
      );
    });

    test('the tufts grow with the pop (scale about the head centre)', () {
      final half = _record(MascotPose.idle.copyWith(tuftPop: 0.5));
      expect(
        half.any(
          (call) =>
              call.memberName == #scale &&
              call.positionalArguments.first == 0.5,
        ),
        isTrue,
      );
    });
  });

  group('tail', () {
    test('the end cap is white (the tip) and sits at the tail end', () {
      final calls = _record(MascotPose.idle);
      final caps = [
        for (final call in calls)
          if (call.memberName == #drawOval && _colourOf(call) == _tipWhite)
            call.positionalArguments.first as Rect,
      ];
      expect(caps, isNotEmpty, reason: 'a pure white oval is drawn');
      final tail = caps.last;
      expect(tail.center.dx, closeTo(14.1, 0.5));
      expect(tail.center.dy, closeTo(66.3, 0.5));
    });

    test('the body of the tail stays dark away from the tip', () {
      final calls = _record(MascotPose.idle);
      final firstTailOval = calls.firstWhere(
        (call) => call.memberName == #drawOval,
      );
      final colour = Color(_colourOf(firstTailOval)!);
      expect(colour.computeLuminance(), lessThan(0.05));
    });

    test('puff widens the tail: its base circle grows with the puff', () {
      // The first oval drawn is the dark outline of the tail base (62, 238).
      Rect base(MascotPose pose) => _record(pose)
          .where((call) => call.memberName == #drawOval)
          .map((call) => call.positionalArguments.first as Rect)
          .firstWhere(
            (rect) => (rect.center - const Offset(62, 238)).distance < 1,
          );
      final calm = base(MascotPose.idle).width;
      final half = base(MascotPose.idle.copyWith(tuftPop: 0.5)).width;
      final full = base(MascotPose.spooked).width;
      expect(calm, closeTo(22, 1e-6));
      expect(full, closeTo(34, 1e-6));
      expect(half, closeTo(28, 1e-6), reason: 'blends point by point');
    });
  });

  group('pose parameters reach the canvas', () {
    bool rotated(List<Invocation> calls, double degrees) => calls.any(
      (call) =>
          call.memberName == #rotate &&
          ((call.positionalArguments.first as double) - degrees * math.pi / 180)
                  .abs() <
              1e-9,
    );

    test('headTilt rotates the head about its pivot', () {
      expect(rotated(_record(MascotPose.idle), 6), isFalse);
      expect(
        rotated(_record(MascotPose.idle.copyWith(headTilt: 6)), 6),
        isTrue,
      );
    });

    test('tailWag rotates the tail', () {
      expect(rotated(_record(MascotPose.idle), -12), isFalse);
      expect(
        rotated(_record(MascotPose.idle.copyWith(tailWag: -12)), -12),
        isTrue,
      );
    });

    test('earTwitch rotates the left and the right ear', () {
      expect(rotated(_record(MascotPose.idle), -11), isFalse);
      expect(
        rotated(_record(MascotPose.idle.copyWith(earTwitchLeft: -11)), -11),
        isTrue,
      );
      expect(
        rotated(_record(MascotPose.idle.copyWith(earTwitchRight: 7)), 7),
        isTrue,
      );
    });

    test('blink closes the lids: the upper edge comes down to the lower', () {
      final open = MascotEyeGeometry.of(MascotPose.idle, left: true);
      final shut = MascotEyeGeometry.of(
        MascotPose.idle.copyWith(blink: 1),
        left: true,
      );
      expect(open.upperLid, lessThan(0));
      expect(shut.upperLid, shut.lowerLid);
      expect(shut.closed, isFalse, reason: 'a blink is not the happy arc');
    });

    test('happy arches the lids and opens the mouth', () {
      final calm = MascotEyeGeometry.of(MascotPose.idle, left: true);
      final happy = MascotEyeGeometry.of(MascotPose.done, left: true);
      expect(happy.upperLidControl, lessThan(calm.upperLidControl));
      expect(happy.glossScale, closeTo(1.45, 1e-9));
      // The open mouth is clipped to its own shape: one more clip.
      expect(
        _count(_record(MascotPose.done), #clipPath),
        _count(_record(MascotPose.idle), #clipPath) + 1,
      );
    });

    test('celebrate draws closed arcs, the wide mouth and the raised paw', () {
      final calls = _record(MascotPose.celebration);
      final arcs = calls.where(
        (call) =>
            call.memberName == #drawPath &&
            (call.positionalArguments.last as Paint).strokeWidth == 6,
      );
      expect(arcs, hasLength(2), reason: 'one closed arc per eye');
      expect(
        MascotEyeGeometry.of(MascotPose.celebration, left: true).closed,
        isTrue,
      );
      // No eye clips (closed arcs), one mouth clip (the wide open mouth).
      expect(
        _count(calls, #clipPath),
        _count(_record(MascotPose.idle), #clipPath) - 2 + 1,
      );
      // Half way up the paw has risen half of its 50 unit travel.
      expect(
        _record(MascotPose.idle.copyWith(celebrate: 0.5)).any(
          (call) =>
              call.memberName == #translate &&
              call.positionalArguments.length == 2 &&
              call.positionalArguments.first == 0 &&
              call.positionalArguments.last == 25,
        ),
        isTrue,
      );
    });

    test('the raised paw replaces the resting right paw', () {
      final resting = _count(
        _record(MascotPose.idle.copyWith(celebrate: 0.4)),
        #drawOval,
      );
      final raised = _count(
        _record(MascotPose.idle.copyWith(celebrate: 0.6)),
        #drawOval,
      );
      expect(raised, isNot(resting));
    });
  });

  group('shape of the painter', () {
    test('uses no blur, filter or layer', () {
      for (final pose in [
        MascotPose.idle,
        MascotPose.curious,
        MascotPose.done,
        MascotPose.celebration,
        MascotPose.spooked,
      ]) {
        final calls = _record(pose);
        expect(_count(calls, #saveLayer), 0);
        expect(
          calls.where(
            (call) => call.positionalArguments.any(
              (a) =>
                  a is Paint && (a.maskFilter != null || a.imageFilter != null),
            ),
          ),
          isEmpty,
        );
      }
    });

    test('saves and restores evenly', () {
      for (final pose in [
        MascotPose.idle,
        MascotPose.celebration,
        MascotPose.spooked,
      ]) {
        final canvas = TestRecordingCanvas();
        KaramukPainter(pose: pose).paint(canvas, _size);
        expect(canvas.getSaveCount(), 0);
      }
    });

    test('repaints only when the pose changes', () {
      const a = KaramukPainter(pose: MascotPose.idle);
      expect(
        a.shouldRepaint(const KaramukPainter(pose: MascotPose.idle)),
        isFalse,
      );
      expect(
        a.shouldRepaint(const KaramukPainter(pose: MascotPose.curious)),
        isTrue,
      );
    });

    test('paint cost of the cat (desktop, report only)', () {
      double measure(MascotPose pose) {
        final recorder = PictureRecorder();
        final target = Canvas(recorder);
        KaramukPainter(pose: pose).paint(target, _size);
        final stopwatch = Stopwatch()..start();
        const runs = 200;
        for (var i = 0; i < runs; i++) {
          KaramukPainter(pose: pose).paint(target, _size);
        }
        return stopwatch.elapsedMicroseconds / runs;
      }

      final idle = measure(MascotPose.idle);
      final spooked = measure(MascotPose.spooked);
      final tween = measure(
        MascotPose.lerp(MascotPose.idle, MascotPose.spooked, .5),
      );
      // ignore: avoid_print
      print(
        'MASCOT paint record us: idle ${idle.toStringAsFixed(0)}, '
        'spooked ${spooked.toStringAsFixed(0)}, '
        'mid tween ${tween.toStringAsFixed(0)}',
      );
    });
  });
}
