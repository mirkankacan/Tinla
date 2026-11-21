import 'dart:math' as math;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:material_ui/material_ui.dart';

import '../domain/entities/tuning.dart';
import 'headstock_geometry.dart';
import 'theme.dart';
import 'turkish_case.dart';

/// Time the lit, in-tune and done styles take to settle.
const headstockTransition = Duration(milliseconds: 120);

/// Check mark on a done baglama plate, relative to the plate's top left.
const _checkStart = Offset(14, 9);
const _checkFoot = Offset(18, 13);
const _checkEnd = Offset(27, 4);

/// Alpha of the fill and of the outline of the kısa sap frame.
const _frameFillAlpha = 0.1;
const _frameStrokeAlpha = 0.55;

const _courseNames = ['Alt', 'Orta', 'Üst'];
const _minTouchTarget = 48.0;
const _maxScale = 1.25;
const _minHeadHeight = 300.0;

/// The instrument drawn as one picture, also the string selector.
///
/// Draws the head, nut and neck of [tuning]'s instrument in one piece, with
/// the pegs as touch targets: tapping any peg of a course reports that
/// course through [onTapString]. The detected course is lit, a locked course
/// has a thick ring, and every finished or currently in-tune string draws its
/// line in the in-tune colour from the head to the bottom of the neck.
class InstrumentHeadstock extends StatelessWidget {
  /// Creates the headstock.
  const InstrumentHeadstock({
    required this.tuning,
    required this.detectedIndex,
    required this.lockedIndex,
    required this.onTapString,
    this.doneIndices = const {},
    this.detectedInTune = false,
    this.sazSize,
    super.key,
  });

  /// The (effective) tuning whose labels are shown.
  final Tuning tuning;

  /// The course the pitch matched, or null when nothing is detected.
  final int? detectedIndex;

  /// The locked course, or null in automatic mode.
  final int? lockedIndex;

  /// Called with the course index of a tapped peg or band.
  final ValueChanged<int> onTapString;

  /// Courses held in tune long enough to count as done.
  final Set<int> doneIndices;

  /// Whether the detected course is currently within the in-tune band.
  final bool detectedInTune;

  /// The saz size of a baglama (picks the neck and the sign plate); null for
  /// guitar, where it is ignored.
  final SazSize? sazSize;

  @override
  Widget build(BuildContext context) {
    final colors = TunerColors.of(context);
    final ink = Theme.of(context).colorScheme.surface;
    final geometry = HeadstockGeometry.of(tuning.instrument, sazSize: sazSize);
    final levels = _Levels([
      for (var course = 0; course < geometry.courseCount; course++)
        _CourseLevel(
          lit: course == detectedIndex ? 1 : 0,
          ok:
              doneIndices.contains(course) ||
                  (detectedInTune && course == detectedIndex)
              ? 1
              : 0,
          done: doneIndices.contains(course) ? 1 : 0,
        ),
    ]);
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = Size(constraints.maxWidth, constraints.maxHeight);
        final view = _View.of(size);
        return TweenAnimationBuilder<_Levels>(
          tween: _LevelsTween(begin: levels, end: levels),
          duration: headstockTransition,
          builder: (context, animated, _) => SizedBox.fromSize(
            size: size,
            child: Stack(
              children: [
                Positioned.fill(
                  child: CustomPaint(
                    key: const Key('headstock-canvas'),
                    painter: _HeadstockPainter(
                      geometry: geometry,
                      labels: [
                        for (final string in tuning.strings)
                          _plateLabel(tuning.instrument, string),
                      ],
                      levels: animated,
                      lockedIndex: lockedIndex,
                      colors: colors,
                      ink: ink,
                    ),
                  ),
                ),
                if (tuning.instrument == Instrument.baglama && sazSize != null)
                  Positioned.fromRect(
                    rect: view.designRect(geometry.plateAt(view.designHeight)),
                    child: _SapPlate(
                      key: const Key('sap-plate'),
                      size: sazSize!,
                      scale: view.scale,
                      solid: geometry.solid,
                    ),
                  ),
                for (final target in _targets(geometry, view))
                  Positioned.fromRect(
                    rect: target.rect,
                    child: Semantics(
                      button: true,
                      selected: lockedIndex == target.course,
                      label: _semanticLabel(target.course),
                      excludeSemantics: true,
                      child: GestureDetector(
                        key: target.key,
                        behavior: HitTestBehavior.opaque,
                        onTap: () => onTapString(target.course),
                        child: const SizedBox.expand(),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  String _semanticLabel(int course) {
    final label = tuning.strings[course].label;
    return tuning.instrument == Instrument.baglama
        ? '${_courseNames[course]}: $label'
        : label;
  }

  /// One touch target per peg (guitar) or per band (baglama).
  List<({int course, Rect rect, Key key})> _targets(
    HeadstockGeometry geometry,
    _View view,
  ) {
    if (geometry.instrument == Instrument.baglama) {
      return [
        for (final (course, band) in geometry.bands.indexed)
          (
            course: course,
            rect: view.targetRect(band),
            key: Key('band-$course'),
          ),
      ];
    }
    return [
      for (final peg in geometry.pegs)
        (
          course: peg.course,
          rect: view.targetRect(geometry.ringOf(peg)),
          key: Key('peg-${peg.course}'),
        ),
    ];
  }
}

/// Text on a plate: note letters for guitar, the notated name for baglama.
String _plateLabel(Instrument instrument, TuningString string) =>
    switch (instrument) {
      Instrument.guitar => string.label.replaceAll(RegExp(r'\d+$'), ''),
      Instrument.baglama => turkishUpper(string.label.split(' (').first),
    };

/// How the 350-unit design space maps onto the available box.
class _View {
  const _View({required this.scale, required this.dx, required this.size});

  factory _View.of(Size size) {
    final scale = math.max(
      0.1,
      math.min(
        math.min(
          size.width / headstockDesignWidth,
          size.height / _minHeadHeight,
        ),
        _maxScale,
      ),
    );
    return _View(
      scale: scale,
      dx: (size.width - headstockDesignWidth * scale) / 2,
      size: size,
    );
  }

  final double scale;
  final double dx;
  final Size size;

  /// Design-space height of the box, so the neck reaches the bottom edge.
  double get designHeight => size.height / scale;

  /// [design] in widget coordinates, not grown.
  Rect designRect(Rect design) => Rect.fromLTWH(
    dx + design.left * scale,
    design.top * scale,
    design.width * scale,
    design.height * scale,
  );

  /// [design] in widget coordinates, grown to the minimum touch size.
  Rect targetRect(Rect design) {
    final rect = Rect.fromLTWH(
      dx + design.left * scale,
      design.top * scale,
      design.width * scale,
      design.height * scale,
    );
    return Rect.fromCenter(
      center: rect.center,
      width: math.max(rect.width, _minTouchTarget),
      height: math.max(rect.height, _minTouchTarget),
    );
  }
}

/// The sign plate: filled for the solid kısa sap neck, outlined for uzun sap.
/// The text carries the meaning, the fill pattern reinforces it.
class _SapPlate extends StatelessWidget {
  const _SapPlate({
    required this.size,
    required this.scale,
    required this.solid,
    super.key,
  });

  final SazSize size;
  final double scale;
  final bool solid;

  @override
  Widget build(BuildContext context) {
    final colors = TunerColors.of(context);
    final ink = Theme.of(context).colorScheme.surface;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: solid ? colors.copperLight : null,
        border: solid
            ? null
            : Border.all(color: colors.border, width: 2 * scale),
        borderRadius: BorderRadius.circular(3 * scale),
      ),
      child: Center(
        child: Text(
          turkishUpper(size.label),
          maxLines: 1,
          style: tunerText(
            size: 12 * scale,
            weight: 700,
            width: 112,
            spacingEm: 0.14,
            height: 1,
            color: solid ? ink : colors.muted,
          ),
        ),
      ),
    );
  }
}

@immutable
class _CourseLevel {
  const _CourseLevel({required this.lit, required this.ok, required this.done});

  /// 1 when this course is the detected one.
  final double lit;

  /// 1 when this course's line and ring are in-tune green.
  final double ok;

  /// 1 when this course's plates are inverted.
  final double done;

  @override
  bool operator ==(Object other) =>
      other is _CourseLevel &&
      other.lit == lit &&
      other.ok == ok &&
      other.done == done;

  @override
  int get hashCode => Object.hash(lit, ok, done);

  static _CourseLevel lerp(_CourseLevel a, _CourseLevel b, double t) =>
      _CourseLevel(
        lit: a.lit + (b.lit - a.lit) * t,
        ok: a.ok + (b.ok - a.ok) * t,
        done: a.done + (b.done - a.done) * t,
      );
}

@immutable
class _Levels {
  const _Levels(this.courses);

  final List<_CourseLevel> courses;

  @override
  bool operator ==(Object other) =>
      other is _Levels && listEquals(other.courses, courses);

  @override
  int get hashCode => Object.hashAll(courses);
}

class _LevelsTween extends Tween<_Levels> {
  _LevelsTween({required super.begin, required super.end});

  /// Switching instrument changes the course count: show the new levels at
  /// once instead of painting the old list on the new geometry.
  @override
  _Levels transform(double t) =>
      begin!.courses.length == end!.courses.length ? super.transform(t) : end!;

  @override
  _Levels lerp(double t) {
    final from = begin!.courses;
    final to = end!.courses;
    if (from.length != to.length) return end!;
    return _Levels([
      for (var i = 0; i < to.length; i++) _CourseLevel.lerp(from[i], to[i], t),
    ]);
  }
}

class _HeadstockPainter extends CustomPainter {
  _HeadstockPainter({
    required this.geometry,
    required this.labels,
    required this.levels,
    required this.lockedIndex,
    required this.colors,
    required this.ink,
  });

  final HeadstockGeometry geometry;
  final List<String> labels;
  final _Levels levels;
  final int? lockedIndex;
  final TunerColors colors;
  final Color ink;

  bool get _isGuitar => geometry.instrument == Instrument.guitar;

  @override
  void paint(Canvas canvas, Size size) {
    final view = _View.of(size);
    final bottom = view.designHeight;
    canvas
      ..save()
      ..translate(view.dx, 0)
      ..scale(view.scale);
    if (_isGuitar) {
      _paintGuitarHead(canvas, bottom);
    } else {
      if (geometry.solid) _paintFrame(canvas, bottom);
      _paintBands(canvas);
      _paintBaglamaHead(canvas, bottom);
    }
    _paintStrings(canvas, bottom);
    _paintLitLines(canvas, bottom);
    _paintRods(canvas);
    _paintPlates(canvas);
    if (!_isGuitar) _paintCourseLabels(canvas);
    canvas.restore();
  }

  Paint _stroke(Color color, double width, {StrokeCap cap = StrokeCap.butt}) =>
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..strokeCap = cap
        ..strokeJoin = StrokeJoin.round
        ..color = color;

  void _paintGuitarHead(Canvas canvas, double bottom) {
    final head = geometry.headOutline(bottom);
    canvas
      ..drawPath(head, Paint()..color = colors.surfaceRaised)
      ..drawPath(
        head,
        _stroke(colors.copper, 4)..strokeJoin = StrokeJoin.miter,
      );
    for (final slot in geometry.slots) {
      final rrect = RRect.fromRectAndRadius(slot, const Radius.circular(6));
      canvas
        ..drawRRect(rrect, Paint()..color = ink)
        ..drawRRect(rrect, _stroke(colors.copper, 2));
    }
    _paintNutAndFrets(canvas, bottom);
  }

  void _paintNutAndFrets(Canvas canvas, double bottom) {
    canvas.drawRect(geometry.nut, Paint()..color = colors.copperLight);
    final fret = _stroke(geometry.solid ? ink : colors.stringLine, 3);
    for (var y = geometry.firstFretY; y <= bottom; y += geometry.fretStep) {
      canvas.drawLine(
        Offset(geometry.fretLeftX, y),
        Offset(geometry.fretRightX, y),
        fret,
      );
    }
  }

  /// Faint copper-tinted frame around the area of the solid neck.
  void _paintFrame(Canvas canvas, double bottom) {
    final frame = RRect.fromRectAndRadius(
      Rect.fromLTRB(1, 1, headstockDesignWidth - 1, bottom - 1),
      const Radius.circular(4),
    );
    canvas
      ..drawRRect(
        frame,
        Paint()..color = colors.copper.withValues(alpha: _frameFillAlpha),
      )
      ..drawRRect(
        frame,
        _stroke(colors.copper.withValues(alpha: _frameStrokeAlpha), 2),
      );
  }

  void _paintBands(Canvas canvas) {
    for (final (course, band) in geometry.bands.indexed) {
      final level = levels.courses[course];
      final rrect = RRect.fromRectAndRadius(band, const Radius.circular(4));
      final accent = Color.lerp(colors.copperLight, colors.inTune, level.ok)!;
      canvas
        ..drawRRect(
          rrect,
          Paint()
            ..color = (Color.lerp(
              colors.copper,
              colors.inTune,
              level.ok,
            )!).withValues(alpha: 0.18 * level.lit),
        )
        ..drawRRect(
          rrect,
          _stroke(Color.lerp(colors.border, accent, level.lit)!, 2 + level.lit),
        );
    }
  }

  void _paintBaglamaHead(Canvas canvas, double bottom) {
    final head = geometry.headOutline(bottom);
    canvas
      ..drawPath(
        head,
        Paint()
          ..color = geometry.solid ? colors.copperDeep : colors.surfaceRaised,
      )
      ..drawPath(
        head,
        _stroke(colors.copper, 4)..strokeJoin = StrokeJoin.miter,
      );
    _paintNutAndFrets(canvas, bottom);
    for (final dot in geometry.inlays) {
      canvas.drawCircle(
        dot,
        HeadstockGeometry.inlayRadius,
        Paint()..color = colors.copperLight,
      );
    }
  }

  void _paintStrings(Canvas canvas, double bottom) {
    final line = _stroke(
      geometry.solid ? colors.copperGlow : colors.stringLine,
      2,
    );
    for (var course = 0; course < geometry.courseCount; course++) {
      final x = geometry.stringX[course];
      final post = geometry.posts[course];
      canvas
        ..drawLine(Offset(x, geometry.neckTopY), Offset(x, bottom), line)
        ..drawLine(Offset(x, geometry.nutTopY), post, line);
      if (_isGuitar) {
        canvas.drawCircle(post, 6, Paint()..color = colors.copperLight);
      }
    }
  }

  /// The lit or green line: post, through the nut, to the bottom of the neck.
  void _paintLitLines(Canvas canvas, double bottom) {
    for (var course = 0; course < geometry.courseCount; course++) {
      final level = levels.courses[course];
      final x = geometry.stringX[course];
      final line = Path()
        ..moveTo(geometry.posts[course].dx, geometry.posts[course].dy)
        ..lineTo(x, geometry.nutTopY)
        ..lineTo(x, bottom);
      final copperAlpha = level.lit * (1 - level.ok);
      if (copperAlpha > 0) {
        canvas.drawPath(
          line,
          _stroke(
            colors.copperLight.withValues(alpha: copperAlpha),
            3.5,
            cap: StrokeCap.round,
          ),
        );
      }
      if (level.ok > 0 && geometry.solid) {
        // Flat, wider solid stroke under the green line so it keeps its
        // contrast on the copperDeep neck (no blur, no glow).
        canvas.drawPath(
          line,
          _stroke(
            colors.copperGlow.withValues(alpha: level.ok),
            HeadstockGeometry.underlayWidth,
            cap: StrokeCap.round,
          ),
        );
      }
      if (level.ok > 0) {
        canvas.drawPath(
          line,
          _stroke(
            colors.inTune.withValues(alpha: level.ok),
            3.5,
            cap: StrokeCap.round,
          ),
        );
      }
    }
  }

  void _paintRods(Canvas canvas) {
    final rod = _stroke(colors.copper, _isGuitar ? 8 : 7);
    final collar = Paint()..color = colors.copperLight;
    for (final peg in geometry.pegs) {
      canvas
        ..drawLine(
          Offset(peg.rodHeadX, peg.rodY),
          Offset(peg.rodEndX, peg.rodY),
          rod,
        )
        ..drawRect(peg.collar, collar);
    }
  }

  void _paintPlates(Canvas canvas) {
    final shadowOffset = Offset(-3, _isGuitar ? 3 : 2);
    final shadow = Paint()..color = colors.copperDeep;
    for (final peg in geometry.pegs) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          peg.plate.shift(shadowOffset),
          const Radius.circular(3),
        ),
        shadow,
      );
    }
    for (final peg in geometry.pegs) {
      _paintRing(canvas, peg);
    }
    for (final peg in geometry.pegs) {
      _paintPlate(canvas, peg);
    }
  }

  void _paintRing(Canvas canvas, HeadstockPeg peg) {
    final level = levels.courses[peg.course];
    final locked = lockedIndex == peg.course;
    final visible = math.max(level.lit, locked ? 1.0 : 0.0);
    if (visible <= 0) return;
    canvas.drawRRect(
      RRect.fromRectAndRadius(geometry.ringOf(peg), const Radius.circular(4)),
      _stroke(
        Color.lerp(
          colors.copperLight,
          colors.inTune,
          level.ok,
        )!.withValues(alpha: visible),
        locked ? 6 : 3,
      ),
    );
  }

  void _paintPlate(Canvas canvas, HeadstockPeg peg) {
    final level = levels.courses[peg.course];
    Color mix(Color idle, Color lit, Color done) =>
        Color.lerp(Color.lerp(idle, lit, level.lit)!, done, level.done)!;
    final rrect = RRect.fromRectAndRadius(peg.plate, const Radius.circular(3));
    canvas
      ..drawRRect(
        rrect,
        Paint()..color = mix(ink, colors.copperLight, colors.enamelWhite),
      )
      ..drawRRect(
        rrect,
        _stroke(mix(colors.copper, colors.copperGlow, colors.inTune), 3),
      );
    final inner = Color.lerp(
      Color.lerp(
        _isGuitar
            ? colors.copper.withValues(alpha: 0.55)
            : colors.copper.withValues(alpha: 0),
        _isGuitar
            ? ink.withValues(alpha: 0.4)
            : colors.copper.withValues(alpha: 0),
        level.lit,
      )!,
      colors.inTune.withValues(alpha: 0.8),
      level.done,
    )!;
    if (inner.a > 0) {
      canvas.drawRect(
        peg.plate.deflate(_isGuitar ? 5 : 3.5),
        _stroke(inner, 1.5),
      );
    }
    if (!_isGuitar && level.done > 0) {
      canvas.drawPath(
        Path()
          ..moveTo(
            peg.plate.left + _checkStart.dx,
            peg.plate.top + _checkStart.dy,
          )
          ..lineTo(
            peg.plate.left + _checkFoot.dx,
            peg.plate.top + _checkFoot.dy,
          )
          ..lineTo(peg.plate.left + _checkEnd.dx, peg.plate.top + _checkEnd.dy),
        _stroke(
          colors.doneLetter.withValues(alpha: level.done),
          3,
          cap: StrokeCap.round,
        ),
      );
    }
    if (_isGuitar) {
      _paintText(
        canvas,
        labels[peg.course],
        peg.plate.center,
        size: 26,
        weight: 900,
        width: 75,
        spacingEm: 0.12,
        color: mix(colors.copperLight, ink, colors.doneLetter),
      );
    }
  }

  void _paintCourseLabels(Canvas canvas) {
    for (final (course, band) in geometry.bands.indexed) {
      _paintText(
        canvas,
        labels[course],
        Offset(50, band.center.dy),
        size: 26,
        weight: 900,
        width: 75,
        spacingEm: 0.12,
        color: colors.copperLight,
      );
      _paintText(
        canvas,
        turkishUpper(_courseNames[course]),
        Offset(304, band.center.dy),
        size: 11,
        weight: 700,
        width: 112,
        spacingEm: 0.24,
        color: colors.muted,
      );
    }
  }

  void _paintText(
    Canvas canvas,
    String text,
    Offset center, {
    required double size,
    required double weight,
    required double width,
    required double spacingEm,
    required Color color,
  }) {
    final style = tunerText(
      size: size,
      weight: weight,
      width: width,
      spacingEm: spacingEm,
      color: color,
    );
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
    )..layout();
    // The trailing letter space is not part of the visible word.
    final visibleWidth = painter.width - style.letterSpacing!;
    painter.paint(
      canvas,
      Offset(center.dx - visibleWidth / 2, center.dy - painter.height / 2),
    );
    painter.dispose();
  }

  @override
  bool shouldRepaint(_HeadstockPainter oldDelegate) =>
      oldDelegate.geometry != geometry ||
      !listEquals(oldDelegate.labels, labels) ||
      oldDelegate.levels != levels ||
      oldDelegate.lockedIndex != lockedIndex ||
      oldDelegate.colors != colors ||
      oldDelegate.ink != ink;
}
