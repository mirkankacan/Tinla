import 'dart:typed_data';
import 'dart:ui';

import 'mascot_art.dart';
import 'mascot_art_types.dart';
import 'svg_path.dart';

/// A compiled drawable: geometry and paints built once from the art data.
sealed class RigNode {
  const RigNode();
}

/// A shape ready to draw: a path or an oval, with its fill and stroke.
final class RigShape extends RigNode {
  /// Creates a compiled shape.
  const RigShape({this.path, this.oval, this.fill, this.stroke, this.matrix});

  /// The outline, or null for an oval.
  final Path? path;

  /// The ellipse bounds, or null for a path.
  final Rect? oval;

  /// Fill paint (colour or gradient shader), or null.
  final Paint? fill;

  /// Stroke paint, or null.
  final Paint? stroke;

  /// Own transform of the element, or null.
  final Float64List? matrix;

  /// Draws the shape.
  void draw(Canvas canvas) {
    final matrix = this.matrix;
    if (matrix != null) {
      canvas
        ..save()
        ..transform(matrix);
    }
    final path = this.path;
    final oval = this.oval;
    if (fill != null) {
      if (oval != null) {
        canvas.drawOval(oval, fill!);
      } else {
        canvas.drawPath(path!, fill!);
      }
    }
    if (stroke != null) {
      if (oval != null) {
        canvas.drawOval(oval, stroke!);
      } else {
        canvas.drawPath(path!, stroke!);
      }
    }
    if (matrix != null) canvas.restore();
  }
}

/// A group of compiled nodes with an optional transform and clip.
final class RigGroup extends RigNode {
  /// Creates a compiled group.
  const RigGroup(this.children, {this.matrix, this.clip});

  /// The children in drawing order.
  final List<RigNode> children;

  /// The group transform, or null.
  final Float64List? matrix;

  /// The clip outline, or null.
  final Path? clip;
}

/// A whisker: polygon and fan pivot.
final class RigWhisker {
  /// Creates a compiled whisker.
  const RigWhisker(this.path, this.originX, this.originY);

  /// The polygon.
  final Path path;

  /// Pivot x.
  final double originX;

  /// Pivot y.
  final double originY;
}

/// One tail slice at puff 0 and puff 1.
final class RigMorph {
  /// Creates a morph pair.
  const RigMorph(this.idle, this.puffed, this.polygon);

  /// Point-wise blend of the two outlines, or null for ovals.
  final SvgPolygonMorph? polygon;

  /// The slice at puff 0.
  final RigShape idle;

  /// The slice at puff 1.
  final RigShape puffed;
}

/// One bottle-brush tuft of the puffed tail.
final class RigTuft {
  /// Creates a tuft from its two base points and its apex.
  const RigTuft(this.baseA, this.apex, this.baseB, this.argb);

  /// First base corner.
  final Offset baseA;

  /// Tip at full puff.
  final Offset apex;

  /// Second base corner.
  final Offset baseB;

  /// ARGB fill.
  final int argb;
}

/// The mascot art compiled for drawing: parsed paths and cached shaders.
///
/// Built once. Gradients are resolved like their SVG originals: user-space
/// ones in the art's coordinates, bounding-box ones through a matrix that maps
/// the unit square onto the shape's bounds. Because the canvas carries the
/// scale, nothing here depends on the size the cat is drawn at, so a size
/// change rebuilds no shader.
class MascotRig {
  MascotRig._() {
    for (final gradient in mascotGradients) {
      _gradients[gradient.id] = gradient;
    }
    body = _compileAll(mascotBody);
    bodyTufts = _compileAll(mascotBodyTufts);
    earLeft = _compileAll(mascotEarLeft);
    earLeftTufts = _compileAll(mascotEarLeftTufts);
    earRight = _compileAll(mascotEarRight);
    earRightTufts = _compileAll(mascotEarRightTufts);
    cheekTufts = _compileAll(mascotCheekTufts);
    face = _compileAll(mascotFace);
    furTufts = _compileAll(mascotFurTufts);
    muzzle = _compileAll(mascotMuzzle);
    nose = _compileAll(mascotNose);
    mouthClosed = _compileAll(mascotMouthClosed);
    mouthOpen = _compileAll(mascotMouthOpen);
    mouthOpenBig = _compileAll(mascotMouthOpenBig);
    mouthTiny = _compileAll(mascotMouthTiny);
    pawLeft = _compileAll(mascotPawLeft);
    pawRight = _compileAll(mascotPawRight);
    pawRaised = _compileAll(mascotPawRaised);
    whiskersLeft = _whiskers(mascotWhiskersLeft);
    whiskersRight = _whiskers(mascotWhiskersRight);
    whiskerPaint = Paint()
      ..color = Color(mascotWhiskerColor)
          .withValues(alpha: mascotWhiskerOpacity);
    tail = [
      for (final morph in mascotTail)
        RigMorph(
          _shape(morph.idle),
          _shape(morph.puffed),
          morph.idle.d == null
              ? null
              : SvgPolygonMorph(morph.idle.d!, morph.puffed.d!),
        ),
    ];
    tailTufts = [for (final tuft in mascotTailTufts) _tuft(tuft)];
    irisPaint = _gradientPaint('gIris', const Rect.fromLTRB(-16, -14, 16, 14));
    lidShadePaint = _gradientPaint(
      'gLidShade',
      const Rect.fromLTRB(-16, -14, 16, 14),
    );
    lidBandPaint = _gradientPaint('gLidBand', const Rect.fromLTWH(0, 0, 1, 1));
  }

  /// The one compiled rig.
  static final MascotRig shared = MascotRig._();

  final Map<String, ArtGradient> _gradients = {};

  /// Compiled parts, in the art's coordinates.
  late final List<RigNode> body,
      bodyTufts,
      earLeft,
      earLeftTufts,
      earRight,
      earRightTufts,
      cheekTufts,
      face,
      furTufts,
      muzzle,
      nose,
      mouthClosed,
      mouthOpen,
      mouthOpenBig,
      mouthTiny,
      pawLeft,
      pawRight,
      pawRaised;

  /// Whiskers of each side.
  late final List<RigWhisker> whiskersLeft, whiskersRight;

  /// Fill of the whiskers.
  late final Paint whiskerPaint;

  /// Tail slices, idle and puffed.
  late final List<RigMorph> tail;

  /// Tail tufts at full puff.
  late final List<RigTuft> tailTufts;

  /// Iris gradient fill of an eye (in eye coordinates).
  late final Paint irisPaint;

  /// Dark shade over the upper part of the iris.
  late final Paint lidShadePaint;

  /// Shadow band under the upper lid, defined on the unit square.
  late final Paint lidBandPaint;

  /// Draws [nodes] in order.
  void draw(Canvas canvas, List<RigNode> nodes) {
    for (final node in nodes) {
      switch (node) {
        case RigShape():
          node.draw(canvas);
        case RigGroup(:final children, :final matrix, :final clip):
          canvas.save();
          if (matrix != null) canvas.transform(matrix);
          if (clip != null) canvas.clipPath(clip);
          draw(canvas, children);
          canvas.restore();
      }
    }
  }

  List<RigNode> _compileAll(List<ArtNode> nodes) => [
    for (final node in nodes) _compile(node),
  ];

  RigNode _compile(ArtNode node) => switch (node) {
    ArtShape() => _shape(node),
    ArtGroup(:final children, :final transform, :final clip) => RigGroup(
      _compileAll(children),
      matrix: transform == null ? null : matrixFromSvg(transform),
      clip: clip == null ? null : parseSvgPath(clip),
    ),
  };

  RigShape _shape(ArtShape shape) {
    final oval = shape.oval;
    final path = shape.d == null ? null : parseSvgPath(shape.d!);
    final Rect? ovalRect = oval == null
        ? null
        : Rect.fromCenter(
            center: Offset(oval.$1, oval.$2),
            width: oval.$3 * 2,
            height: oval.$4 * 2,
          );
    final usesBoxGradient =
        _isBoxGradient(shape.fillGradient) ||
        _isBoxGradient(shape.strokeGradient);
    final curved = shape.d != null && _curve.hasMatch(shape.d!);
    // Box gradients lay out on the tight box of the outline, like SVG; the
    // control-point box of Path.getBounds would stretch them on curves.
    final bounds =
        ovalRect ??
        (usesBoxGradient && curved
            ? tightPathBounds(path!)
            : path!.getBounds());
    Paint? fill;
    if (shape.fill != null) {
      fill = Paint()
        ..color = _withOpacity(shape.fill!, shape.opacity)
        ..isAntiAlias = true;
    } else if (shape.fillGradient != null) {
      fill = _gradientPaint(shape.fillGradient!, bounds, shape.opacity);
    }
    Paint? stroke;
    if (shape.stroke != null || shape.strokeGradient != null) {
      stroke = shape.stroke != null
          ? (Paint()..color = _withOpacity(shape.stroke!, shape.opacity))
          : _gradientPaint(shape.strokeGradient!, bounds, shape.opacity);
      stroke
        ..style = PaintingStyle.stroke
        ..strokeWidth = shape.strokeWidth
        ..strokeCap = StrokeCap.values[shape.cap]
        ..strokeJoin = StrokeJoin.values[shape.join];
    }
    return RigShape(
      path: path,
      oval: ovalRect,
      fill: fill,
      stroke: stroke,
      matrix: shape.transform == null ? null : matrixFromSvg(shape.transform!),
    );
  }

  List<RigWhisker> _whiskers(List<ArtWhisker> whiskers) => [
    for (final whisker in whiskers)
      RigWhisker(parseSvgPath(whisker.d), whisker.originX, whisker.originY),
  ];

  RigTuft _tuft(ArtTuft tuft) {
    final numbers = [
      for (final match in _number.allMatches(tuft.d)) double.parse(match[0]!),
    ];
    return RigTuft(
      Offset(numbers[0], numbers[1]),
      Offset(numbers[2], numbers[3]),
      Offset(numbers[4], numbers[5]),
      tuft.argb,
    );
  }

  static final _curve = RegExp('[CcQqSsTt]');

  bool _isBoxGradient(String? id) =>
      id != null && _gradients[id]!.objectBoundingBox;

  static final _number = RegExp(r'[+-]?(?:\d+\.?\d*|\.\d+)(?:[eE][+-]?\d+)?');

  static Color _withOpacity(int argb, double opacity) {
    final color = Color(argb);
    return opacity == 1 ? color : color.withValues(alpha: color.a * opacity);
  }

  /// A paint that fills with the gradient [id] resolved against [bounds].
  Paint _gradientPaint(String id, Rect bounds, [double opacity = 1]) => Paint()
    ..shader = _shader(_gradients[id]!, bounds, opacity)
    ..isAntiAlias = true;

  Shader _shader(ArtGradient gradient, Rect bounds, double opacity) {
    final colors = [
      for (final (_, argb) in gradient.stops) _withOpacity(argb, opacity),
    ];
    final offsets = [for (final (offset, _) in gradient.stops) offset];
    final matrix = gradient.objectBoundingBox
        ? Float64List.fromList([
            bounds.width, 0, 0, 0, //
            0, bounds.height, 0, 0,
            0, 0, 1, 0,
            bounds.left, bounds.top, 0, 1,
          ])
        : null;
    if (gradient.isRadial) {
      final center = Offset(gradient.cx!, gradient.cy!);
      final focal = Offset(gradient.fx!, gradient.fy!);
      return Gradient.radial(
        center,
        gradient.r!,
        colors,
        offsets,
        TileMode.clamp,
        matrix,
        focal == center ? null : focal,
      );
    }
    return Gradient.linear(
      Offset(gradient.x1!, gradient.y1!),
      Offset(gradient.x2!, gradient.y2!),
      colors,
      offsets,
      TileMode.clamp,
      matrix,
    );
  }
}
