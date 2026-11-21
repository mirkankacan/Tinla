/// Plain data types of the generated mascot art (`mascot_art.dart`).
///
/// The art comes from the approved mockup through `tool/generate_mascot.py`;
/// these types only describe it. Colours are ARGB integers, gradients are
/// referenced by id.
library;

/// One colour stop of a gradient: offset and ARGB colour.
typedef ArtStop = (double offset, int argb);

/// A gradient definition, resolved like its SVG original.
///
/// With [objectBoundingBox] the coordinates are fractions of the bounding box
/// of the shape that uses it; otherwise they are in the user space of the art.
class ArtGradient {
  /// A radial gradient with an optional focal point.
  const ArtGradient.radial(
    this.id, {
    required this.objectBoundingBox,
    required double this.cx,
    required double this.cy,
    required double this.r,
    required double this.fx,
    required double this.fy,
    required this.stops,
  }) : x1 = null,
       y1 = null,
       x2 = null,
       y2 = null;

  /// A linear gradient from (x1, y1) to (x2, y2).
  const ArtGradient.linear(
    this.id, {
    required this.objectBoundingBox,
    required double this.x1,
    required double this.y1,
    required double this.x2,
    required double this.y2,
    required this.stops,
  }) : cx = null,
       cy = null,
       r = null,
       fx = null,
       fy = null;

  /// The id the shapes refer to.
  final String id;

  /// True when the coordinates are fractions of the shape's bounding box.
  final bool objectBoundingBox;

  /// Radial centre, radius and focal point; null for a linear gradient.
  final double? cx, cy, r, fx, fy;

  /// Linear end points; null for a radial gradient.
  final double? x1, y1, x2, y2;

  /// The colour stops.
  final List<ArtStop> stops;

  /// True for a radial gradient.
  bool get isRadial => r != null;
}

/// Something that can be drawn: a [ArtShape] or an [ArtGroup].
sealed class ArtNode {
  const ArtNode();
}

/// A group with an optional transform (2x3 matrix a, b, c, d, e, f) and clip.
class ArtGroup extends ArtNode {
  /// Creates a group.
  const ArtGroup({required this.children, this.transform, this.clip});

  /// The group's children, drawn in order.
  final List<ArtNode> children;

  /// SVG-style matrix `[a, b, c, d, e, f]`, or null for none.
  final List<double>? transform;

  /// SVG path data the children are clipped to, or null.
  final String? clip;
}

/// A filled and/or stroked shape.
class ArtShape extends ArtNode {
  /// A shape given by SVG path data.
  const ArtShape.path(
    this.d, {
    this.fill,
    this.fillGradient,
    this.stroke,
    this.strokeGradient,
    this.strokeWidth = 1,
    this.cap = 0,
    this.join = 0,
    this.opacity = 1,
    this.transform,
  }) : oval = null;

  /// An ellipse (a circle has rx == ry) given by centre and radii.
  const ArtShape.oval(
    double cx,
    double cy,
    double rx,
    double ry, {
    this.fill,
    this.fillGradient,
    this.stroke,
    this.strokeGradient,
    this.strokeWidth = 1,
    this.cap = 0,
    this.join = 0,
    this.opacity = 1,
    this.transform,
  }) : d = null,
       oval = (cx, cy, rx, ry);

  /// SVG path data, or null for an oval.
  final String? d;

  /// Centre x, centre y, radius x, radius y, or null for a path.
  final (double, double, double, double)? oval;

  /// ARGB fill colour, or null.
  final int? fill;

  /// Id of the fill gradient, or null.
  final String? fillGradient;

  /// ARGB stroke colour, or null.
  final int? stroke;

  /// Id of the stroke gradient, or null.
  final String? strokeGradient;

  /// Stroke width in art units.
  final double strokeWidth;

  /// Stroke cap: 0 butt, 1 round, 2 square.
  final int cap;

  /// Stroke join: 0 miter, 1 round, 2 bevel.
  final int join;

  /// Element opacity (already multiplied with its groups' opacity).
  final double opacity;

  /// SVG-style matrix of the element itself, or null.
  final List<double>? transform;
}

/// A tail slice that exists in the idle and in the puffed tail with the same
/// structure: the painter morphs one into the other.
class ArtMorph {
  /// Creates a pair.
  const ArtMorph(this.idle, this.puffed);

  /// The shape at puff 0.
  final ArtShape idle;

  /// The shape at puff 1.
  final ArtShape puffed;
}

/// One bottle-brush tuft of the puffed tail: a triangle (three points) that
/// grows out of its base with the puff.
class ArtTuft {
  /// Creates a tuft from its path data `M b1 L apex L b2 Z`.
  const ArtTuft(this.d, this.argb);

  /// Triangle path data.
  final String d;

  /// ARGB fill.
  final int argb;
}

/// One whisker polygon and the point it fans out from.
class ArtWhisker {
  /// Creates a whisker.
  const ArtWhisker(this.d, this.originX, this.originY);

  /// Polygon path data.
  final String d;

  /// Fan pivot, x.
  final double originX;

  /// Fan pivot, y.
  final double originY;
}
