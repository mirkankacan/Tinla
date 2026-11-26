import 'dart:math' as math;

import 'package:flutter/rendering.dart';

import '../mascot/svg_path.dart';
import 'intro_timeline.dart';

/// The launcher logo drawn as vectors, so its strings can ring.
///
/// The geometry mirrors `assets/brand/tinla-foreground.svg`, whose PNG is the
/// native splash icon: change both together or the hand-over will jump.
class IntroLogoPainter extends CustomPainter {
  /// Creates a painter for [frame] in the given colours.
  IntroLogoPainter({
    required this.frame,
    required this.body,
    required this.shadow,
    required this.light,
    required this.ink,
    required this.string,
    required this.litString,
  });

  /// The instant to draw.
  final IntroFrame frame;
  final Color body;
  final Color shadow;
  final Color light;
  final Color ink;
  final Color string;
  final Color litString;

  /// Side of the SVG view box.
  static const _viewBox = 108.0;
  static const _shadowOffset = Offset(-5, 5);
  static const _pegRows = [16.0, 25.0, 34.0];

  static final _pegKnobs = [
    for (final y in _pegRows)
      for (final x in const [76.0, 124.0])
        Rect.fromCenter(center: Offset(x, y), width: 7.6, height: 6.4),
  ];

  // Drawn one by one: overlapping sub-paths of mixed direction would punch
  // holes in a single combined path.
  static final _silhouette = [
    parseSvgPath('M85 44V13Q85 6 92 6H108Q115 6 115 13V44Z'),
    Path()..addRect(const Rect.fromLTWH(92, 42, 16, 64)),
    Path()
      ..addOval(Rect.fromCircle(center: const Offset(100, 116), radius: 21)),
    Path()
      ..addOval(Rect.fromCircle(center: const Offset(100, 152), radius: 33)),
  ];

  /// The strings, bent sideways by [bend] where they are straight.
  static String _stringData(int index, double bend) => switch (index) {
    0 => 'M94 170Q${94 + bend} 106 94 42L91.8 34',
    1 => 'M96.4 170q-3.4 -10 0 -20t0 -20t0 -20t0 -20t0 -20t0 -20t0 -8L91.8 25',
    2 => 'M98.8 170Q${98.8 + bend} 106 98.8 42L91.8 16',
    3 => 'M101.2 170Q${101.2 + bend} 106 101.2 42L108.2 16',
    4 =>
      'M103.6 170V92C103.6 80 111 72 121 75C131 78 130 92 120 92'
          'C112 92 111 82 118 82',
    _ => 'M106 170V124L111 112L102.5 98L106 84V42L108.2 34',
  };

  /// Shaped strings cannot bend in the middle, so they shiver as a whole.
  static const _shiveringStrings = {1, 5};
  static const _shiverShare = 0.35;
  static const _curlString = 4;

  @override
  void paint(Canvas canvas, Size size) {
    // The same transform chain as the SVG groups.
    canvas
      ..save()
      ..scale(size.width / _viewBox)
      ..translate(54, 54)
      ..scale(.3046)
      ..translate(-100, -100)
      ..translate(5.065, 1.39)
      ..translate(100, 100)
      ..rotate(-48 * math.pi / 180)
      ..translate(-100, -100)
      ..scale(1.013)
      ..translate(-1.3, -1.3);
    _paintGuitar(canvas);
    _paintStrings(canvas);
    canvas.restore();
  }

  void _paintGuitar(Canvas canvas) {
    final fill = Paint()..color = shadow;
    canvas
      ..save()
      ..translate(_shadowOffset.dx, _shadowOffset.dy);
    for (final part in _silhouette) {
      canvas.drawPath(part, fill);
    }
    for (final knob in _pegKnobs) {
      canvas.drawOval(knob, fill);
    }
    canvas.restore();

    fill.color = body;
    for (final part in _silhouette) {
      canvas.drawPath(part, fill);
    }
    fill.color = ink;
    for (final x in const [90.0, 106.4]) {
      canvas.drawRRect(
        RRect.fromLTRBR(x, 11, x + 3.6, 38, const Radius.circular(1.8)),
        fill,
      );
    }
    fill.color = light;
    final shaft = Paint()
      ..color = body
      ..strokeWidth = 2.2;
    for (final y in _pegRows) {
      canvas
        ..drawCircle(Offset(91.8, y), 2, fill)
        ..drawCircle(Offset(108.2, y), 2, fill)
        ..drawLine(Offset(85, y), Offset(80, y), shaft)
        ..drawLine(Offset(115, y), Offset(120, y), shaft);
    }
    for (final knob in _pegKnobs) {
      canvas.drawOval(knob, fill);
    }
    canvas
      ..drawCircle(const Offset(100, 134), 9.5, Paint()..color = ink)
      ..drawRect(const Rect.fromLTWH(87, 168, 26, 5), fill);
  }

  void _paintStrings(Canvas canvas) {
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    for (var index = 0; index < introStringCount; index++) {
      final bend = frame.bends[index];
      var path = parseSvgPath(_stringData(index, bend));
      if (index == _curlString && frame.curlDraw < 1) {
        final metric = path.computeMetrics().first;
        path = metric.extractPath(0, metric.length * frame.curlDraw);
      }
      if (_shiveringStrings.contains(index)) {
        path = path.shift(Offset(bend * _shiverShare, 0));
      }
      stroke.color = frame.lit[index] ? litString : string;
      canvas.drawPath(path, stroke);
    }
  }

  @override
  bool shouldRepaint(IntroLogoPainter oldDelegate) =>
      oldDelegate.frame != frame;
}
