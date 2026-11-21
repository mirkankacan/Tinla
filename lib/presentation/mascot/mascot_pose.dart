import 'dart:ui' show lerpDouble;

import 'mascot_mood.dart';

/// Time the cat takes to go into a mood.
const mascotEnterDuration = Duration(milliseconds: 200);

/// Time the cat takes to go into spooked (fast: it is a startle).
const mascotSpookedInDuration = Duration(milliseconds: 150);

/// Time the cat takes to relax out of spooked (slower: it settles).
const mascotSpookedOutDuration = Duration(milliseconds: 300);

/// Pupil width (x radius in art units) from slit to almost round.
const mascotPupilSlit = 3.6;

/// Pupil width when fully dilated.
const mascotPupilRound = 12.4;

/// The parameters that describe one look of the cat.
///
/// Every field is a plain number the painter turns into transforms and
/// geometry, so a pose can be tweened with [lerp]. Mood targets are the
/// constants below; the idle micro animations (blink, ear twitch, tail wag,
/// breathing, looking) are added on top by `MascotIdleMotion`.
///
/// Some parts follow a single field instead of having their own: the ears
/// back, the whisker fan, the small "o" mouth, the bigger eyes and the lifted
/// head follow [tuftPop]; the ears forward and the right eye's half furrow of
/// the curious look follow [curiosity]; the open mouth, brighter gloss, higher
/// ears and spread whiskers follow [happy]; the closed arcs, the open mouth
/// and the raised paw follow [celebrate].
class MascotPose {
  /// Creates a pose; everything defaults to the calm idle look.
  const MascotPose({
    this.furrowLeft = 0,
    this.furrowRight = 0,
    this.pupilDilation = 0,
    this.tuftPop = 0,
    this.happy = 0,
    this.celebrate = 0,
    this.curiosity = 0,
    this.headTilt = 0,
    this.tailWag = 0,
    this.blink = 0,
    this.earTwitchLeft = 0,
    this.earTwitchRight = 0,
    this.breath = 0,
    this.lookX = 0,
    this.lookY = 0,
  });

  /// Left eye furrow, 0..1: lid slant, narrower eye, lid shadow band.
  final double furrowLeft;

  /// Right eye furrow, 0..1.
  final double furrowRight;

  /// Both furrows at once.
  factory MascotPose.furrowed(double furrow) =>
      MascotPose(furrowLeft: furrow, furrowRight: furrow);

  /// 0 slit pupils .. 1 round pupils.
  final double pupilDilation;

  /// 0..1: fur tufts scale up about the head centre, the tail puffs.
  final double tuftPop;

  /// 0..1: arched happy lids, open mouth.
  final double happy;

  /// 0..1: closed happy arcs, raised paw.
  final double celebrate;

  /// 0..1: ear forward, wider eyes, tail up a little.
  final double curiosity;

  /// Head tilt in degrees (positive turns clockwise).
  final double headTilt;

  /// Tail rotation in degrees in the art's frame (-12 up .. +5 down).
  final double tailWag;

  /// 0 open .. 1 closed upper lid.
  final double blink;

  /// Extra left ear rotation in degrees (twitch).
  final double earTwitchLeft;

  /// Extra right ear rotation in degrees (twitch).
  final double earTwitchRight;

  /// Breathing: body and head move down this many art units.
  final double breath;

  /// Pupil offset in art units.
  final double lookX;

  /// Pupil offset in art units.
  final double lookY;

  /// Calm idle.
  static const idle = MascotPose();

  /// A pitch is detected.
  static const curious = MascotPose(
    curiosity: 1,
    pupilDilation: 0.31,
    furrowRight: 0.22,
    headTilt: 6,
    tailWag: 4,
  );

  /// A string just became done.
  static const done = MascotPose(happy: 1, pupilDilation: 0.32, tailWag: -6);

  /// Every string is done.
  static const celebration = MascotPose(celebrate: 1, headTilt: -4, tailWag: 3);

  /// Far out of tune.
  static const spooked = MascotPose(
    furrowLeft: 1,
    furrowRight: 1,
    pupilDilation: 1,
    tuftPop: 1,
  );

  /// The target pose of [mood].
  static MascotPose forMood(MascotMood mood) => switch (mood) {
    MascotMood.idle => idle,
    MascotMood.curious => curious,
    MascotMood.done => done,
    MascotMood.celebration => celebration,
    MascotMood.spooked => spooked,
  };

  /// Tween duration for going from [from] into [to].
  static Duration durationFor(MascotMood from, MascotMood to) {
    if (to == MascotMood.spooked) return mascotSpookedInDuration;
    if (from == MascotMood.spooked) return mascotSpookedOutDuration;
    return mascotEnterDuration;
  }

  /// A pose with the given fields replaced.
  MascotPose copyWith({
    double? furrowLeft,
    double? furrowRight,
    double? pupilDilation,
    double? tuftPop,
    double? happy,
    double? celebrate,
    double? curiosity,
    double? headTilt,
    double? tailWag,
    double? blink,
    double? earTwitchLeft,
    double? earTwitchRight,
    double? breath,
    double? lookX,
    double? lookY,
  }) => MascotPose(
    furrowLeft: furrowLeft ?? this.furrowLeft,
    furrowRight: furrowRight ?? this.furrowRight,
    pupilDilation: pupilDilation ?? this.pupilDilation,
    tuftPop: tuftPop ?? this.tuftPop,
    happy: happy ?? this.happy,
    celebrate: celebrate ?? this.celebrate,
    curiosity: curiosity ?? this.curiosity,
    headTilt: headTilt ?? this.headTilt,
    tailWag: tailWag ?? this.tailWag,
    blink: blink ?? this.blink,
    earTwitchLeft: earTwitchLeft ?? this.earTwitchLeft,
    earTwitchRight: earTwitchRight ?? this.earTwitchRight,
    breath: breath ?? this.breath,
    lookX: lookX ?? this.lookX,
    lookY: lookY ?? this.lookY,
  );

  /// Linear blend of two poses.
  static MascotPose lerp(MascotPose a, MascotPose b, double t) {
    double mix(double x, double y) => lerpDouble(x, y, t)!;
    return MascotPose(
      furrowLeft: mix(a.furrowLeft, b.furrowLeft),
      furrowRight: mix(a.furrowRight, b.furrowRight),
      pupilDilation: mix(a.pupilDilation, b.pupilDilation),
      tuftPop: mix(a.tuftPop, b.tuftPop),
      happy: mix(a.happy, b.happy),
      celebrate: mix(a.celebrate, b.celebrate),
      curiosity: mix(a.curiosity, b.curiosity),
      headTilt: mix(a.headTilt, b.headTilt),
      tailWag: mix(a.tailWag, b.tailWag),
      blink: mix(a.blink, b.blink),
      earTwitchLeft: mix(a.earTwitchLeft, b.earTwitchLeft),
      earTwitchRight: mix(a.earTwitchRight, b.earTwitchRight),
      breath: mix(a.breath, b.breath),
      lookX: mix(a.lookX, b.lookX),
      lookY: mix(a.lookY, b.lookY),
    );
  }

  /// Adds the idle micro animation values of [motion] to this pose.
  MascotPose withMotion(MascotMotion motion) => copyWith(
    blink: blink + motion.blink * (1 - blink),
    earTwitchLeft: earTwitchLeft + motion.earTwitchLeft,
    earTwitchRight: earTwitchRight + motion.earTwitchRight,
    tailWag: tailWag + motion.tailWag,
    breath: breath + motion.breath,
    lookX: lookX + motion.lookX,
    lookY: lookY + motion.lookY,
  );

  @override
  bool operator ==(Object other) =>
      other is MascotPose &&
      other.furrowLeft == furrowLeft &&
      other.furrowRight == furrowRight &&
      other.pupilDilation == pupilDilation &&
      other.tuftPop == tuftPop &&
      other.happy == happy &&
      other.celebrate == celebrate &&
      other.curiosity == curiosity &&
      other.headTilt == headTilt &&
      other.tailWag == tailWag &&
      other.blink == blink &&
      other.earTwitchLeft == earTwitchLeft &&
      other.earTwitchRight == earTwitchRight &&
      other.breath == breath &&
      other.lookX == lookX &&
      other.lookY == lookY;

  @override
  int get hashCode => Object.hash(
    furrowLeft,
    furrowRight,
    pupilDilation,
    tuftPop,
    happy,
    celebrate,
    curiosity,
    headTilt,
    tailWag,
    blink,
    earTwitchLeft,
    earTwitchRight,
    breath,
    lookX,
    lookY,
  );
}

/// The idle micro animation values at one instant.
class MascotMotion {
  /// Creates a motion sample; the default is "nothing moves".
  const MascotMotion({
    this.blink = 0,
    this.earTwitchLeft = 0,
    this.earTwitchRight = 0,
    this.tailWag = 0,
    this.breath = 0,
    this.lookX = 0,
    this.lookY = 0,
  });

  /// 0..1 lid closure.
  final double blink;

  /// Degrees.
  final double earTwitchLeft;

  /// Degrees.
  final double earTwitchRight;

  /// Degrees.
  final double tailWag;

  /// Art units down.
  final double breath;

  /// Art units.
  final double lookX;

  /// Art units.
  final double lookY;

  /// Nothing moves.
  static const still = MascotMotion();
}
