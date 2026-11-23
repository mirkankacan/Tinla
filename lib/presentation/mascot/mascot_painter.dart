import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/rendering.dart';

import 'mascot_palette.dart';
import 'mascot_pose.dart';
import 'mascot_rig.dart';

/// Art-space view of the calm bust. Wider than the mockup's `26 4 242 222`
/// (`14 4 256 222`) so the tail tip and the head bumps of the happy reactions
/// are not clipped.
const mascotCalmView = Rect.fromLTWH(14, 4, 256, 222);

/// Art-space view that also holds the tufts (`4 -18 278 246`).
const mascotLooseView = Rect.fromLTWH(4, -18, 278, 246);

/// The view for a given [tuftPop]: the box grows as the fur stands on end.
Rect mascotViewFor(double tuftPop) => Rect.fromLTWH(
  lerpDouble(mascotCalmView.left, mascotLooseView.left, tuftPop)!,
  lerpDouble(mascotCalmView.top, mascotLooseView.top, tuftPop)!,
  lerpDouble(mascotCalmView.width, mascotLooseView.width, tuftPop)!,
  lerpDouble(mascotCalmView.height, mascotLooseView.height, tuftPop)!,
);

const _headCentre = Offset(120, 130);
const _headPivot = Offset(120, 196);
const _tailPivot = Offset(62, 236);
const _tailMirrorShift = 248.0;
const _earBaseY = 100.0;
const _leftEarX = 78.0;
const _rightEarX = 162.0;
const _whiskerPivotY = 162.0;
const _leftWhiskerPivotX = 98.0;
const _rightWhiskerPivotX = 142.0;
const _leftEyeCentre = Offset(84, 112);
const _rightEyeCentre = Offset(156, 112);
const _eyeScaleBase = 1.22;
const _eyeTiltBase = 8.0;
const _eyeVerticalNarrowing = 0.12;
const _lidSlantDegrees = 23.0;
const _lidBandBase = 4.0;
const _lidBandPerFurrow = 5.0;
const _furrowedLidEdge = -5.5;
const _blinkedLidEdge = 14.0;
const _noLowerLid = 26.0;
const _bodyPivot = Offset(120, 215);
const _breathBodyShare = 1.0;
const _outlineWidth = 2.0;
const _closedOutlineWidth = 1.2;
const _eyeClosedAt = 0.95;
const _earScaleYForward = 0.05;

/// Lid edge control points: (edge y, control y) for the upper and lower lid.
typedef _Lids = ({double upper, double upperK, double lower, double lowerK});

const _calmLids = (upper: -9.0, upperK: -8.0, lower: 16.0, lowerK: 13.0);
const _openLids = (upper: -13.0, upperK: -13.0, lower: 18.0, lowerK: 16.0);
const _wideLids = (upper: -20.0, upperK: -20.0, lower: 26.0, lowerK: 26.0);

/// The slow blink: half lidded, then nearly closed with a sliver of green.
const _halfLids = (upper: -3.0, upperK: 2.0, lower: 11.0, lowerK: 9.0);
const _softLids = (upper: 0.0, upperK: 5.0, lower: 6.0, lowerK: 8.0);

/// Eyes shut (purr): the lids meet in a gently sagging arc.
const _shutLids = (upper: 1.0, upperK: 7.0, lower: 1.0, lowerK: 7.0);

/// Pupil radii (x, y) of the slow blink frames.
const _halfPupil = (5.2, 10.0);
const _softPupil = (6.0, 9.0);

/// Dilation at which the eye is "open" (the curious look); beyond it the lids
/// keep opening toward wide.
const _openAtDilation = 0.31;

final _almond = Path()
  ..moveTo(-16, 1)
  ..cubicTo(-12, -13, 12, -13, 16, 1)
  ..cubicTo(12, 14, -12, 14, -16, 1)
  ..close();

final _eyeGroundPaint = Paint()..color = MascotPalette.eyeGround;
final _eyeOutlinePaint = Paint()
  ..color = MascotPalette.eyeOutline
  ..style = PaintingStyle.stroke
  ..strokeWidth = _outlineWidth;
final _irisRingPaint = Paint()
  ..color = MascotPalette.irisRing.withValues(alpha: 0.5)
  ..style = PaintingStyle.stroke
  ..strokeWidth = 0.8;
final _pupilPaint = Paint()..color = MascotPalette.pupil;
final _glossPaint = Paint()
  ..color = MascotPalette.gloss.withValues(alpha: 0.96);
final _glossSmallPaint = Paint()
  ..color = MascotPalette.gloss.withValues(alpha: 0.6);
final _lidPaint = Paint()..color = MascotPalette.lid;
final _upperLidEdgePaint = Paint()
  ..color = MascotPalette.upperLidEdge.withValues(alpha: 0.9)
  ..style = PaintingStyle.stroke
  ..strokeWidth = 1.5
  ..strokeCap = StrokeCap.round;
final _lowerLidEdgePaint = Paint()
  ..color = MascotPalette.lowerLidEdge.withValues(alpha: 0.8)
  ..style = PaintingStyle.stroke
  ..strokeWidth = 1.2
  ..strokeCap = StrokeCap.round;

/// The geometry of one eye, derived from a pose. Exposed for tests.
class MascotEyeGeometry {
  /// Derives the eye of [left] or the right side from [pose].
  factory MascotEyeGeometry.of(MascotPose pose, {required bool left}) {
    final furrow = left ? pose.furrowLeft : pose.furrowRight;
    final dilation = pose.pupilDilation;
    var lids = dilation <= _openAtDilation
        ? _lerpLids(_calmLids, _openLids, dilation / _openAtDilation)
        : _lerpLids(
            _openLids,
            _wideLids,
            (dilation - _openAtDilation) / (1 - _openAtDilation),
          );
    var pupilRadiusX = lerpDouble(mascotPupilSlit, mascotPupilRound, dilation)!;
    var pupilRadiusY = lerpDouble(11.5, 12.6, dilation)!;
    final slowBlink = pose.slowBlink.clamp(0.0, 1.0);
    if (slowBlink > 0) {
      // Idle -> half lidded -> nearly closed, pupils softening along.
      final toHalf = (slowBlink * 2).clamp(0.0, 1.0);
      final toSoft = (slowBlink * 2 - 1).clamp(0.0, 1.0);
      lids = _lerpLids(lids, _halfLids, toHalf);
      lids = _lerpLids(lids, _softLids, toSoft);
      pupilRadiusX = lerpDouble(pupilRadiusX, _halfPupil.$1, toHalf)!;
      pupilRadiusX = lerpDouble(pupilRadiusX, _softPupil.$1, toSoft)!;
      pupilRadiusY = lerpDouble(pupilRadiusY, _halfPupil.$2, toHalf)!;
      pupilRadiusY = lerpDouble(pupilRadiusY, _softPupil.$2, toSoft)!;
    }
    lids = _lerpLids(lids, _shutLids, pose.purr.clamp(0.0, 1.0));
    // The upper lid drops with the furrow (to about 6 units above the centre).
    lids = (
      upper: lerpDouble(lids.upper, _furrowedLidEdge, furrow)!,
      upperK: lerpDouble(lids.upperK, _furrowedLidEdge, furrow)!,
      lower: lids.lower,
      lowerK: lids.lowerK,
    );
    final blink = pose.blink.clamp(0.0, 1.0);
    lids = (
      upper: lerpDouble(lids.upper, _blinkedLidEdge, blink)!,
      upperK: lerpDouble(lids.upperK, _blinkedLidEdge, blink)!,
      lower: lerpDouble(lids.lower, _blinkedLidEdge, blink)!,
      lowerK: lerpDouble(lids.lowerK, _blinkedLidEdge, blink)!,
    );
    final scale = _eyeScaleBase + pose.curiosity * 0.04 + pose.tuftPop * 0.20;
    return MascotEyeGeometry._(
      left: left,
      lids: lids,
      lidSlant: _lidSlantDegrees * furrow,
      furrow: furrow,
      pupilRadiusX: pupilRadiusX,
      pupilRadiusY: pupilRadiusY,
      glossScale: 1 + pose.curiosity * 0.1,
      scaleX: scale,
      scaleY: scale * (1 - _eyeVerticalNarrowing * furrow),
      tilt: _eyeTiltBase - pose.curiosity * 2 - pose.tuftPop * _eyeTiltBase,
      outlineWidth: lerpDouble(_outlineWidth, _closedOutlineWidth, pose.purr)!,
      closed: pose.purr >= _eyeClosedAt,
    );
  }

  MascotEyeGeometry._({
    required this.left,
    required _Lids lids,
    required this.lidSlant,
    required this.furrow,
    required this.pupilRadiusX,
    required this.pupilRadiusY,
    required this.glossScale,
    required this.scaleX,
    required this.scaleY,
    required this.tilt,
    required this.outlineWidth,
    required this.closed,
  }) : upperLid = lids.upper,
       upperLidControl = lids.upperK,
       lowerLid = lids.lower,
       lowerLidControl = lids.lowerK;

  /// True for the viewer's left eye.
  final bool left;

  /// Upper lid edge height (art units, eye space) and its control point.
  final double upperLid, upperLidControl;

  /// Lower lid edge height and control point (26 means no lower lid).
  final double lowerLid, lowerLidControl;

  /// Lid rotation in degrees (positive slants toward the nose on the left).
  final double lidSlant;

  /// The furrow this eye is drawn with.
  final double furrow;

  /// Pupil radii.
  final double pupilRadiusX, pupilRadiusY;

  /// Catchlight size factor.
  final double glossScale;

  /// Eye scale.
  final double scaleX, scaleY;

  /// Eye tilt in degrees.
  final double tilt;

  /// Outline stroke width of the almond (thinner when the eye is shut).
  final double outlineWidth;

  /// The lids meet: the iris is hidden and not drawn.
  final bool closed;

  static _Lids _lerpLids(_Lids a, _Lids b, double t) => (
    upper: lerpDouble(a.upper, b.upper, t)!,
    upperK: lerpDouble(a.upperK, b.upperK, t)!,
    lower: lerpDouble(a.lower, b.lower, t)!,
    lowerK: lerpDouble(a.lowerK, b.lowerK, t)!,
  );
}

/// Paints Karamuk, the cat of the tuner top bar, from a [MascotPose].
///
/// Flat paths and gradients only: no blur, no filter, no shadow. Everything
/// is built once in [MascotRig]; a paint only walks the cached geometry.
class KaramukPainter extends CustomPainter {
  /// Creates a painter for [pose].
  const KaramukPainter({required this.pose});

  /// The look to draw.
  final MascotPose pose;

  @override
  void paint(Canvas canvas, Size size) {
    final rig = MascotRig.shared;
    final view = mascotViewFor(pose.tuftPop);
    final scale = math.min(size.width / view.width, size.height / view.height);
    final dx = (size.width - view.width * scale) / 2;
    final dy = (size.height - view.height * scale) / 2;
    // The art is cropped to its view box like the mockup's SVG: the tail
    // runs off the bottom edge.
    canvas
      ..save()
      ..translate(dx, dy)
      ..scale(scale)
      ..translate(-view.left, -view.top)
      ..clipRect(view);
    _drawTail(canvas, rig);
    _drawBody(canvas, rig);
    _drawHead(canvas, rig);
    _drawPaw(canvas, rig, rig.pawLeft, pose.pawLiftLeft);
    _drawPaw(canvas, rig, rig.pawRight, pose.pawLiftRight);
    canvas.restore();
  }

  @override
  bool shouldRepaint(KaramukPainter oldDelegate) => oldDelegate.pose != pose;

  // ------------------------------------------------------------------ tail
  void _drawTail(Canvas canvas, MascotRig rig) {
    final puff = pose.tuftPop;
    canvas
      ..save()
      ..translate(_tailMirrorShift, 0)
      ..scale(-1, 1)
      ..translate(_tailPivot.dx, _tailPivot.dy)
      ..rotate(_radians(pose.tailWag))
      ..translate(-_tailPivot.dx, -_tailPivot.dy);
    if (puff > 0) _drawTailTufts(canvas, rig, puff);
    if (puff <= 0) {
      for (final morph in rig.tail) {
        morph.idle.draw(canvas);
      }
    } else if (puff >= 1) {
      for (final morph in rig.tail) {
        morph.puffed.draw(canvas);
      }
    } else {
      for (final morph in rig.tail) {
        _lerpShape(morph, puff).draw(canvas);
      }
    }
    canvas.restore();
  }

  void _drawTailTufts(Canvas canvas, MascotRig rig, double puff) {
    final paint = Paint();
    final byColour = <int, Path>{};
    for (final tuft in rig.tailTufts) {
      final middle = (tuft.baseA + tuft.baseB) / 2;
      final apex = middle + (tuft.apex - middle) * puff;
      byColour.putIfAbsent(tuft.argb, Path.new)
        ..moveTo(tuft.baseA.dx, tuft.baseA.dy)
        ..lineTo(apex.dx, apex.dy)
        ..lineTo(tuft.baseB.dx, tuft.baseB.dy)
        ..close();
    }
    for (final MapEntry(:key, :value) in byColour.entries) {
      canvas.drawPath(value, paint..color = Color(key));
    }
  }

  RigShape _lerpShape(RigMorph morph, double t) {
    final idle = morph.idle;
    final puffed = morph.puffed;
    final oval = idle.oval;
    if (oval != null) {
      return RigShape(
        oval: Rect.lerp(oval, puffed.oval, t),
        fill: idle.fill,
        stroke: idle.stroke,
      );
    }
    return RigShape(
      path: morph.polygon?.at(t) ?? idle.path,
      fill: idle.fill,
      stroke: idle.stroke,
    );
  }

  // ------------------------------------------------------------------ paws
  void _drawPaw(Canvas canvas, MascotRig rig, List<RigNode> paw, double lift) {
    if (lift == 0) {
      rig.draw(canvas, paw);
      return;
    }
    canvas
      ..save()
      ..translate(0, -lift);
    rig.draw(canvas, paw);
    canvas.restore();
  }

  // ------------------------------------------------------------------ body
  void _drawBody(Canvas canvas, MascotRig rig) {
    final scale = 1 + pose.bodyPulse;
    canvas
      ..save()
      ..translate(_bodyPivot.dx, _bodyPivot.dy)
      ..scale(scale)
      ..translate(-_bodyPivot.dx, -_bodyPivot.dy)
      ..translate(0, pose.breath * _breathBodyShare);
    _drawTufts(canvas, rig, rig.bodyTufts);
    rig.draw(canvas, rig.body);
    canvas.restore();
  }

  /// Draws tuft nodes scaled about the head centre by the tuft pop.
  void _drawTufts(Canvas canvas, MascotRig rig, List<RigNode> tufts) {
    final pop = pose.tuftPop;
    if (pop <= 0) return;
    canvas
      ..save()
      ..translate(_headCentre.dx, _headCentre.dy)
      ..scale(pop)
      ..translate(-_headCentre.dx, -_headCentre.dy);
    rig.draw(canvas, tufts);
    canvas.restore();
  }

  // ------------------------------------------------------------------ head
  void _drawHead(Canvas canvas, MascotRig rig) {
    final headLift = pose.tuftPop * -5 + pose.breath;
    canvas
      ..save()
      ..translate(pose.headShiftX, headLift + pose.headShiftY)
      ..translate(_headPivot.dx, _headPivot.dy)
      ..rotate(_radians(pose.headTilt))
      ..translate(-_headPivot.dx, -_headPivot.dy);
    final ears = _earValues();
    _drawEar(
      canvas,
      rig,
      x: _leftEarX,
      rotation: ears.leftRotation,
      scaleX: ears.scaleX,
      scaleY: ears.scaleY,
      lift: ears.lift,
      tufts: rig.earLeftTufts,
      ear: rig.earLeft,
    );
    _drawEar(
      canvas,
      rig,
      x: _rightEarX,
      rotation: ears.rightRotation,
      scaleX: ears.scaleX,
      scaleY: ears.scaleY,
      lift: ears.lift,
      tufts: rig.earRightTufts,
      ear: rig.earRight,
    );
    rig.draw(canvas, rig.cheekTufts);
    _drawTufts(canvas, rig, rig.furTufts);
    rig.draw(canvas, rig.face);
    rig.draw(canvas, rig.muzzle);
    _drawEye(canvas, rig, MascotEyeGeometry.of(pose, left: true));
    _drawEye(canvas, rig, MascotEyeGeometry.of(pose, left: false));
    rig.draw(canvas, rig.nose);
    rig.draw(canvas, _mouth(rig));
    _drawWhiskers(canvas, rig);
    canvas.restore();
  }

  ({
    double leftRotation,
    double rightRotation,
    double scaleX,
    double scaleY,
    double lift,
  })
  _earValues() {
    final back = pose.tuftPop * -20;
    // Forward: 3 degrees relaxed, 4 while purring.
    final up = pose.relaxed * 3 + pose.purr;
    return (
      leftRotation: up + pose.curiosity * 7 + back + pose.earTwitchLeft,
      // The right ear mirrors the left: its SVG rotation has the other sign.
      rightRotation: -(up - pose.curiosity * 5 + back) + pose.earTwitchRight,
      scaleX:
          1 - pose.relaxed * 0.06 - pose.purr * 0.01 + pose.curiosity * 0.08,
      scaleY: 1 + pose.relaxed * _earScaleYForward,
      lift: pose.relaxed * -3 + pose.curiosity * -4 + pose.tuftPop * 4,
    );
  }

  void _drawEar(
    Canvas canvas,
    MascotRig rig, {
    required double x,
    required double rotation,
    required double scaleX,
    required double scaleY,
    required double lift,
    required List<RigNode> tufts,
    required List<RigNode> ear,
  }) {
    canvas
      ..save()
      ..translate(0, lift)
      ..translate(x, _earBaseY)
      ..rotate(_radians(rotation))
      ..scale(scaleX, scaleY)
      ..translate(-x, -_earBaseY);
    _drawTufts(canvas, rig, tufts);
    rig.draw(canvas, ear);
    canvas.restore();
  }

  List<RigNode> _mouth(MascotRig rig) {
    // Only fear changes the mouth; the happy reactions keep the idle one.
    return pose.tuftPop >= 0.5 ? rig.mouthTiny : rig.mouthClosed;
  }

  void _drawWhiskers(Canvas canvas, MascotRig rig) {
    final spread =
        pose.relaxed * 5 + pose.purr + pose.curiosity * 2 + pose.tuftPop * -4;
    final fan = pose.tuftPop * 9;
    for (final (whiskers, pivotX, sign) in [
      (rig.whiskersLeft, _leftWhiskerPivotX, 1.0),
      (rig.whiskersRight, _rightWhiskerPivotX, -1.0),
    ]) {
      canvas
        ..save()
        ..translate(pivotX, _whiskerPivotY)
        ..rotate(_radians(sign * spread))
        ..translate(-pivotX, -_whiskerPivotY);
      for (var i = 0; i < whiskers.length; i++) {
        final whisker = whiskers[i];
        canvas
          ..save()
          ..translate(whisker.originX, whisker.originY)
          ..rotate(_radians(sign * fan * (1 - i)))
          ..translate(-whisker.originX, -whisker.originY)
          ..drawPath(whisker.path, rig.whiskerPaint)
          ..restore();
      }
      canvas.restore();
    }
  }

  // ------------------------------------------------------------------ eyes
  void _drawEye(Canvas canvas, MascotRig rig, MascotEyeGeometry eye) {
    final centre = eye.left ? _leftEyeCentre : _rightEyeCentre;
    canvas
      ..save()
      ..translate(centre.dx, centre.dy)
      ..rotate(_radians(eye.left ? eye.tilt : -eye.tilt))
      ..scale(eye.scaleX, eye.scaleY);
    canvas
      ..drawPath(_almond, _eyeGroundPaint)
      ..save()
      ..clipPath(_almond);
    if (!eye.closed) {
      canvas
        ..save()
        ..translate(pose.lookX, pose.lookY)
        ..drawOval(const Rect.fromLTRB(-16, -14, 16, 14), rig.irisPaint)
        ..drawOval(const Rect.fromLTRB(-16, -14, 16, 14), rig.lidShadePaint)
        ..drawOval(const Rect.fromLTRB(-12, -10.5, 12, 10.5), _irisRingPaint)
        ..drawOval(
          Rect.fromLTRB(
            -eye.pupilRadiusX,
            -eye.pupilRadiusY,
            eye.pupilRadiusX,
            eye.pupilRadiusY,
          ),
          _pupilPaint,
        )
        ..restore();
      _drawGloss(canvas, eye.glossScale);
    }
    final slant = eye.left ? eye.lidSlant : -eye.lidSlant;
    canvas
      ..save()
      ..rotate(_radians(slant));
    final upper = Path()
      ..moveTo(-24, -26)
      ..lineTo(24, -26)
      ..lineTo(24, eye.upperLid)
      ..quadraticBezierTo(0, eye.upperLidControl, -24, eye.upperLid)
      ..close();
    canvas.drawPath(upper, _lidPaint);
    final hasLower = eye.lowerLid < _noLowerLid - 0.5;
    if (hasLower) {
      final lower = Path()
        ..moveTo(-24, 26)
        ..lineTo(24, 26)
        ..lineTo(24, eye.lowerLid)
        ..quadraticBezierTo(0, eye.lowerLidControl, -24, eye.lowerLid)
        ..close();
      canvas.drawPath(lower, _lidPaint);
    }
    if (eye.upperLid > -19) {
      canvas.drawPath(
        Path()
          ..moveTo(-18, eye.upperLid)
          ..quadraticBezierTo(0, eye.upperLidControl, 18, eye.upperLid),
        _upperLidEdgePaint,
      );
    }
    if (hasLower) {
      canvas.drawPath(
        Path()
          ..moveTo(-18, eye.lowerLid)
          ..quadraticBezierTo(0, eye.lowerLidControl, 18, eye.lowerLid),
        _lowerLidEdgePaint,
      );
    }
    if (eye.furrow > 0) {
      final height = _lidBandBase + _lidBandPerFurrow * eye.furrow;
      canvas
        ..save()
        ..translate(-24, eye.upperLid)
        ..scale(48, height)
        ..drawRect(const Rect.fromLTWH(0, 0, 1, 1), rig.lidBandPaint)
        ..restore();
    }
    canvas
      ..restore()
      ..restore()
      ..drawPath(_almond, _eyeOutlinePaint..strokeWidth = eye.outlineWidth)
      ..restore();
  }

  void _drawGloss(Canvas canvas, double scale) {
    canvas
      ..save()
      ..translate(-5.2, -4.6)
      ..rotate(_radians(-20))
      ..drawOval(
        Rect.fromCenter(
          center: Offset.zero,
          width: 3.9 * scale * 2,
          height: 3.2 * scale * 2,
        ),
        _glossPaint,
      )
      ..restore()
      ..drawOval(
        Rect.fromCenter(
          center: const Offset(5.4, 5.2),
          width: 1.7 * scale * 2,
          height: 1.5 * scale * 2,
        ),
        _glossSmallPaint,
      );
  }

  static double _radians(double degrees) => degrees * math.pi / 180;
}
