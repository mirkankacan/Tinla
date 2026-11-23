import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:tinla/presentation/mascot/mascot_painter.dart';
import 'package:tinla/presentation/mascot/mascot_pose.dart';

const _size = Size(68, 60);
const _pupilColour = 0xFF07090B;
const _eyeOutlineColour = 0xFF05080B;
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

bool _rotated(List<Invocation> calls, double degrees) => calls.any(
  (call) =>
      call.memberName == #rotate &&
      ((call.positionalArguments.first as double) - degrees * math.pi / 180)
              .abs() <
          1e-9,
);

bool _translated(List<Invocation> calls, double dx, double dy) => calls.any(
  (call) =>
      call.memberName == #translate &&
      call.positionalArguments.length == 2 &&
      (call.positionalArguments.first as double) == dx &&
      (call.positionalArguments.last as double) == dy,
);

bool _scaled(List<Invocation> calls, double sx, [double? sy]) => calls.any(
  (call) =>
      call.memberName == #scale &&
      ((call.positionalArguments.first as double) - sx).abs() < 1e-9 &&
      (sy == null ||
          (call.positionalArguments.length == 2 &&
              ((call.positionalArguments.last as double) - sy).abs() < 1e-9)),
);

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
    test('headTilt rotates the head about its pivot', () {
      expect(_rotated(_record(MascotPose.idle), 6), isFalse);
      expect(
        _rotated(_record(MascotPose.idle.copyWith(headTilt: 6)), 6),
        isTrue,
      );
    });

    test('tailWag rotates the tail', () {
      expect(_rotated(_record(MascotPose.idle), -12), isFalse);
      expect(
        _rotated(_record(MascotPose.idle.copyWith(tailWag: -12)), -12),
        isTrue,
      );
    });

    test('earTwitch rotates the left and the right ear', () {
      expect(_rotated(_record(MascotPose.idle), -11), isFalse);
      expect(
        _rotated(_record(MascotPose.idle.copyWith(earTwitchLeft: -11)), -11),
        isTrue,
      );
      expect(
        _rotated(_record(MascotPose.idle.copyWith(earTwitchRight: 7)), 7),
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
  });

  group('done: the slow blink held', () {
    test('lids nearly closed with a sliver of green, pupils softened', () {
      for (final left in [true, false]) {
        final eye = MascotEyeGeometry.of(MascotPose.done, left: left);
        expect(eye.upperLid, 0);
        expect(eye.upperLidControl, 5);
        expect(eye.lowerLid, 6);
        expect(eye.lowerLidControl, 8);
        expect(eye.pupilRadiusX, 6);
        expect(eye.pupilRadiusY, 9);
        expect(eye.closed, isFalse, reason: 'a sliver of the iris shows');
        expect(eye.outlineWidth, 2);
      }
    });

    test('half way through the lead-in the lids are half lidded', () {
      final eye = MascotEyeGeometry.of(
        MascotPose.idle.copyWith(slowBlink: 0.5),
        left: true,
      );
      expect(eye.upperLid, -3);
      expect(eye.upperLidControl, 2);
      expect(eye.lowerLid, 11);
      expect(eye.lowerLidControl, 9);
      expect(eye.pupilRadiusX, closeTo(5.2, 1e-9));
      expect(eye.pupilRadiusY, closeTo(10, 1e-9));
    });

    test('the lids sit between idle and half lidded on the way in', () {
      final idle = MascotEyeGeometry.of(MascotPose.idle, left: true);
      final quarter = MascotEyeGeometry.of(
        MascotPose.idle.copyWith(slowBlink: 0.25),
        left: true,
      );
      final half = MascotEyeGeometry.of(
        MascotPose.idle.copyWith(slowBlink: 0.5),
        left: true,
      );
      expect(quarter.upperLid, inExclusiveRange(idle.upperLid, half.upperLid));
    });

    test('the mouth stays the idle one', () {
      final idle = _record(MascotPose.idle);
      final done = _record(MascotPose.done);
      expect(_count(done, #clipPath), _count(idle, #clipPath));
      expect(_count(done, #drawOval), _count(idle, #drawOval));
    });

    test('ears and whiskers lean forward, the tail and head follow', () {
      final done = _record(MascotPose.done);
      expect(_rotated(done, 3), isTrue, reason: 'left ear');
      expect(_rotated(done, -3), isTrue, reason: 'right ear');
      expect(_rotated(done, 5), isTrue, reason: 'left whiskers');
      expect(_rotated(done, 8), isTrue, reason: 'tail');
      expect(_rotated(done, -2), isTrue, reason: 'head');
      expect(_translated(done, -2, 2), isTrue, reason: 'head offset');
      expect(_scaled(done, 0.94, 1.05), isTrue, reason: 'ears');
      expect(_scaled(done, 1.01), isTrue, reason: 'body');
    });
  });

  group('celebration: the purr frame', () {
    test('the eyes are closed with a thin sagging outline', () {
      for (final left in [true, false]) {
        final eye = MascotEyeGeometry.of(MascotPose.celebration, left: left);
        expect(eye.closed, isTrue);
        expect(eye.upperLid, 1);
        expect(eye.upperLidControl, 7);
        expect(eye.lowerLid, 1);
        expect(eye.lowerLidControl, 7);
        expect(eye.outlineWidth, closeTo(1.2, 1e-9));
      }
      final outlines = _record(MascotPose.celebration).where(
        (call) =>
            call.memberName == #drawPath &&
            _colourOf(call) == _eyeOutlineColour &&
            ((call.positionalArguments.last as Paint).strokeWidth - 1.2).abs() <
                1e-6,
      );
      expect(outlines, hasLength(2), reason: 'one thin outline per eye');
    });

    test('a closed eye draws no iris, pupil or catchlight', () {
      expect(_pupilOvals(_record(MascotPose.celebration)), isEmpty);
      expect(
        _count(_record(MascotPose.celebration), #drawOval),
        lessThan(_count(_record(MascotPose.idle), #drawOval) - 8),
      );
    });

    test('the mouth stays the idle one, nothing is raised', () {
      final calls = _record(MascotPose.celebration);
      final idle = _record(MascotPose.idle);
      // Two eye clips less (the almond clip stays), no mouth clip added.
      expect(_count(calls, #clipPath), _count(idle, #clipPath));
      final raised = _record(MascotPose.idle.copyWith(pawLiftLeft: 7));
      expect(_translated(raised, 0, -7), isTrue);
      expect(_translated(idle, 0, -7), isFalse);
    });

    test('chest in, left paw kneads, head and tail at the frame', () {
      final calls = _record(MascotPose.celebration);
      expect(_scaled(calls, 1.025), isTrue, reason: 'body');
      expect(_translated(calls, 0, -7), isTrue, reason: 'left paw');
      expect(_translated(calls, -4, 3), isTrue, reason: 'head');
      expect(_rotated(calls, -4), isTrue, reason: 'head tilt');
      expect(_rotated(calls, 5), isTrue, reason: 'tail');
      expect(_rotated(calls, 4), isTrue, reason: 'ears');
      expect(_rotated(calls, 6), isTrue, reason: 'whiskers');
    });

    test('the right paw lifts on its own', () {
      final calls = _record(
        MascotPose.celebration.copyWith(pawLiftLeft: 0, pawLiftRight: 7),
      );
      expect(_translated(calls, 0, -7), isTrue);
      expect(
        _count(calls, #drawOval),
        _count(_record(MascotPose.celebration), #drawOval),
      );
    });
  });

  group('view', () {
    test('the calm view is wide enough for the tail tip and head bumps', () {
      expect(mascotCalmView, const Rect.fromLTWH(14, 4, 256, 222));
      expect(mascotViewFor(0), mascotCalmView);
      expect(mascotViewFor(1), mascotLooseView);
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
