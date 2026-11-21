import 'dart:ui' show Offset, Path, Rect;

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
    required this.headOutline,
    required this.slots,
    required this.nut,
    required this.firstFretY,
    required this.fretStep,
    required this.fretLeftX,
    required this.fretRightX,
    this.inlays = const [],
    this.solid = false,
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

  /// The head and neck as one open outline that runs down to `bottom`.
  final Path Function(double bottom) headOutline;

  /// Slots cut into the head (guitar only, empty for baglama).
  final List<Rect> slots;

  /// The nut bar.
  final Rect nut;

  /// Y of the first fret; later frets follow every [fretStep].
  final double firstFretY;

  /// Equal distance between frets.
  final double fretStep;

  /// Left end of a fret line.
  final double fretLeftX;

  /// Right end of a fret line.
  final double fretRightX;

  /// Inlay dots on the neck, centres in design units (kısa sap only).
  final List<Offset> inlays;

  /// Width of the flat underlay stroke below a green line on the solid neck.
  static const underlayWidth = 9.0;

  /// Radius of an inlay dot.
  static const inlayRadius = 4.5;

  /// True for the solid, copper-filled neck (kısa sap); false for the outline.
  final bool solid;

  /// The sign plate at the lower right: left, width and height; its top is
  /// [plateBottomGap] + height above the bottom edge.
  Rect plateAt(double bottom) => Rect.fromLTWH(
    plateLeft,
    bottom - plateBottomGap - plateHeight,
    plateWidth,
    plateHeight,
  );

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

  /// Layout for [instrument]; [sazSize] picks the baglama neck (default uzun).
  static HeadstockGeometry of(Instrument instrument, {SazSize? sazSize}) =>
      switch (instrument) {
        Instrument.guitar => guitar,
        Instrument.baglama =>
          sazSize == SazSize.kisaSap ? baglamaKisa : baglama,
      };

  /// Sign plate geometry (design units).
  static const plateLeft = 224.0;
  static const plateWidth = 116.0;
  static const plateHeight = 30.0;
  static const plateBottomGap = 10.0;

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
    headOutline: _guitarOutline,
    slots: const [
      Rect.fromLTWH(145, 32, 12, 176),
      Rect.fromLTWH(193, 32, 12, 176),
    ],
    nut: const Rect.fromLTWH(143, 246, 64, 8),
    firstFretY: 284,
    fretStep: 30,
    fretLeftX: 145,
    fretRightX: 205,
  );

  /// The solid kısa sap baglama neck.
  static HeadstockGeometry get baglamaKisa => _baglamaKisa;

  /// The narrow baglama head with three string courses (uzun sap).
  static final baglama = HeadstockGeometry._(
    instrument: Instrument.baglama,
    pegs: _baglamaPegs,
    bands: _baglamaBands,
    stringX: const [167, 175, 183],
    posts: const [Offset(167, 36), Offset(175, 96), Offset(183, 156)],
    nutTopY: 204,
    neckTopY: 212,
    headOutline: _baglamaOutline,
    slots: const [],
    nut: const Rect.fromLTWH(157, 204, 36, 8),
    firstFretY: 232,
    fretStep: 18,
    fretLeftX: 158,
    fretRightX: 192,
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

Path _guitarOutline(double bottom) => Path()
  ..moveTo(143, bottom)
  ..lineTo(143, 250)
  ..lineTo(143, 236)
  ..quadraticBezierTo(133, 228, 133, 214)
  ..lineTo(133, 28)
  ..quadraticBezierTo(133, 12, 149, 12)
  ..lineTo(201, 12)
  ..quadraticBezierTo(217, 12, 217, 28)
  ..lineTo(217, 214)
  ..quadraticBezierTo(217, 228, 207, 236)
  ..lineTo(207, 250)
  ..lineTo(207, bottom);

Path _baglamaOutline(double bottom) => Path()
  ..moveTo(158, bottom)
  ..lineTo(158, 212)
  ..lineTo(155, 192)
  ..lineTo(155, 28)
  ..quadraticBezierTo(155, 10, 173, 10)
  ..lineTo(177, 10)
  ..quadraticBezierTo(195, 10, 195, 28)
  ..lineTo(195, 192)
  ..lineTo(192, 212)
  ..lineTo(192, bottom);

/// The kısa sap neck: wider, six big frets, sloped shoulders, two inlay dots,
/// drawn solid. Pegs and touch bands are the same as for the uzun sap neck.
final _baglamaKisa = HeadstockGeometry._(
  instrument: Instrument.baglama,
  pegs: _baglamaPegs,
  bands: _baglamaBands,
  stringX: const [163, 175, 187],
  posts: const [Offset(163, 36), Offset(175, 96), Offset(187, 156)],
  nutTopY: 204,
  neckTopY: 212,
  headOutline: _baglamaKisaOutline,
  slots: const [],
  nut: const Rect.fromLTWH(148, 204, 54, 8),
  firstFretY: 236,
  fretStep: 27,
  fretLeftX: 149,
  fretRightX: 201,
  inlays: const [Offset(175, 276.5), Offset(175, 330.5)],
  solid: true,
);

final _baglamaPegs = List<HeadstockPeg>.unmodifiable([
  _baglamaPeg(0, 24, onLeft: true),
  _baglamaPeg(0, 46, onLeft: false),
  _baglamaPeg(1, 84, onLeft: true),
  _baglamaPeg(1, 106, onLeft: false),
  _baglamaPeg(2, 142, onLeft: true),
  _baglamaPeg(2, 156, onLeft: false),
  _baglamaPeg(2, 172, onLeft: true),
]);

final _baglamaBands = List<Rect>.unmodifiable([
  for (var course = 0; course < 3; course++)
    Rect.fromLTWH(8, 8 + 60.0 * course, 334, 56),
]);

Path _baglamaKisaOutline(double bottom) => Path()
  ..moveTo(148, bottom)
  ..lineTo(148, 204)
  ..lineTo(155, 180)
  ..lineTo(155, 28)
  ..quadraticBezierTo(155, 10, 173, 10)
  ..lineTo(177, 10)
  ..quadraticBezierTo(195, 10, 195, 28)
  ..lineTo(195, 180)
  ..lineTo(202, 204)
  ..lineTo(202, bottom);
