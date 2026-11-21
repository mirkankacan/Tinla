import 'dart:ui';

/// Art colours of Karamuk for the parts the painter draws itself (eyes).
///
/// These belong to the mascot's artwork, not to the app chrome: app colours
/// come from the theme. The generated `mascot_art.dart` carries the colours of
/// everything else as data.
abstract final class MascotPalette {
  /// Dark ground of the eye, visible at the almond edge.
  static const eyeGround = Color(0xFF06090C);

  /// Outline of the almond.
  static const eyeOutline = Color(0xFF05080B);

  /// Pupil.
  static const pupil = Color(0xFF07090B);

  /// Faint ring inside the iris.
  static const irisRing = Color(0xFF6F8A1C);

  /// Fur-coloured upper and lower eyelids.
  static const lid = Color(0xFF202A35);

  /// Bright edge of the upper lid.
  static const upperLidEdge = Color(0xFF5B6E82);

  /// Darker edge of the lower lid.
  static const lowerLidEdge = Color(0xFF3E4C5B);

  /// Eye gloss (the two catchlights).
  static const gloss = Color(0xFFFFFFFF);

  /// Closed happy eye: dark stroke.
  static const closedArc = Color(0xFF05080B);

  /// Closed happy eye: rim light above the stroke.
  static const closedArcRim = Color(0xFFA9BFD4);
}
