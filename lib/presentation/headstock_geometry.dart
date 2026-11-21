import 'dart:ui' show Offset, Rect;

import '../domain/entities/tuning.dart';

/// Width of the design space every headstock coordinate is written in.
const headstockDesignWidth = 350.0;

/// One tuning peg: a plate on a rod that leaves the head to the left or right.
typedef HeadstockPeg = ({
  int course,
  Rect plate,
  bool onLeft,
  double rodY,
  double rodHeadX,
  double rodEndX,
  Rect collar,
});

/// Fixed layout of one instrument's headstock in the 350-unit design space.
///
/// Guitar: 6 pegs, 3 per side, standard layout D A E (left) and G B E (right).
/// Baglama: 7 pegs staggered 2/2/3 in 3 touch bands (alt, orta, ust).
class HeadstockGeometry {
  const HeadstockGeometry._({
    required this.instrument,
    required this.pegs,
    required this.bands,
    required this.stringX,
    required this.posts,
    required this.nutTopY,
    required this.neckTopY,
  });

  /// The instrument this layout draws.
  final Instrument instrument;

  /// Every peg, in drawing order.
  final List<HeadstockPeg> pegs;

  /// Touch bands, one per course (baglama only, empty for guitar).
  final List<Rect> bands;

  /// Neck x of each string, indexed by course.
  final List<double> stringX;

  /// Where each string's line starts at the head, indexed by course.
  final List<Offset> posts;

  /// Top of the string run at the nut.
  final double nutTopY;

  /// Where the neck strings start, just below the nut.
  final double neckTopY;

  /// Courses in the layout.
  int get courseCount => stringX.length;

  /// Pegs of [course] (guitar: one, baglama: two or three).
  List<HeadstockPeg> pegsOf(int course) => [
    for (final peg in pegs)
      if (peg.course == course) peg,
  ];

  /// Plate ring: the plate grown by [ringInflate].
  Rect ringOf(HeadstockPeg peg) => peg.plate.inflate(ringInflate);

  /// Distance between the plate edge and its ring.
  double get ringInflate => instrument == Instrument.guitar ? 8 : 6;

  /// Layout for [instrument].
  static HeadstockGeometry of(Instrument instrument) => switch (instrument) {
    Instrument.guitar => guitar,
    Instrument.baglama => baglama,
  };

  /// The classic six-string headstock.
  static final guitar = HeadstockGeometry._(
    instrument: Instrument.guitar,
    pegs: List.unmodifiable([
      for (final (row, course) in const [2, 1, 0].indexed)
        _guitarPeg(course, 50.0 + 70 * row, onLeft: true),
      for (final (row, course) in const [3, 4, 5].indexed)
        _guitarPeg(course, 50.0 + 70 * row, onLeft: false),
    ]),
    bands: const [],
    stringX: const [150, 160, 170, 180, 190, 200],
    posts: const [
      Offset(151, 190),
      Offset(151, 120),
      Offset(151, 50),
      Offset(199, 50),
      Offset(199, 120),
      Offset(199, 190),
    ],
    nutTopY: 246,
    neckTopY: 254,
  );

  /// The narrow baglama head with three string courses.
  static final baglama = HeadstockGeometry._(
    instrument: Instrument.baglama,
    pegs: List.unmodifiable([
      _baglamaPeg(0, 24, onLeft: true),
      _baglamaPeg(0, 46, onLeft: false),
      _baglamaPeg(1, 84, onLeft: true),
      _baglamaPeg(1, 106, onLeft: false),
      _baglamaPeg(2, 142, onLeft: true),
      _baglamaPeg(2, 156, onLeft: false),
      _baglamaPeg(2, 172, onLeft: true),
    ]),
    bands: List.unmodifiable([
      for (var course = 0; course < 3; course++)
        Rect.fromLTWH(8, 8 + 60.0 * course, 334, 56),
    ]),
    stringX: const [167, 175, 183],
    posts: const [Offset(167, 36), Offset(175, 96), Offset(183, 156)],
    nutTopY: 204,
    neckTopY: 212,
  );
}

HeadstockPeg _guitarPeg(int course, double y, {required bool onLeft}) => (
  course: course,
  plate: Rect.fromLTWH(onLeft ? 32 : 270, y - 27, 48, 54),
  onLeft: onLeft,
  rodY: y,
  rodHeadX: onLeft ? 135 : 215,
  rodEndX: onLeft ? 80 : 270,
  collar: Rect.fromLTWH(onLeft ? 129 : 213, y - 9, 8, 18),
);

HeadstockPeg _baglamaPeg(int course, double y, {required bool onLeft}) => (
  course: course,
  plate: Rect.fromLTWH(onLeft ? 90 : 218, y - 9, 40, 18),
  onLeft: onLeft,
  rodY: y,
  rodHeadX: onLeft ? 155 : 195,
  rodEndX: onLeft ? 128 : 222,
  collar: Rect.fromLTWH(onLeft ? 151 : 191, y - 6, 8, 12),
);
