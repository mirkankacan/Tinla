import 'dart:ui' show lerpDouble;

import 'mascot_mood.dart';
import 'mascot_purr_motion.dart';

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

/// Time of the slow blink into or out of the done pose (idle, half lidded,
/// nearly closed).
const mascotSlowBlinkDuration = Duration(milliseconds: 350);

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
/// the curious look follow [curiosity]; the lids and pupils of the slow blink
/// follow [slowBlink]; the closed eyes follow [purr]; the forward ears and
/// whiskers of a content cat follow [relaxed]. The mouth never changes with
/// the happy reactions.
class MascotPose {
  /// Creates a pose; everything defaults to the calm idle look.
  const MascotPose({
    this.furrowLeft = 0,
    this.furrowRight = 0,
    this.pupilDilation = 0,
    this.tuftPop = 0,
    this.slowBlink = 0,
    this.purr = 0,
    this.relaxed = 0,
    this.curiosity = 0,
    this.headTilt = 0,
    this.headShiftX = 0,
    this.headShiftY = 0,
    this.tailWag = 0,
    this.bodyPulse = 0,
    this.pawLiftLeft = 0,
    this.pawLiftRight = 0,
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

  /// 0 idle lids .. 0.5 half lidded .. 1 nearly closed with a sliver of
  /// green (the held slow blink), the pupils softening on the way.
  final double slowBlink;

  /// 0..1: eyes closed (a gently sagging arc); also the weight of the purr
  /// loop.
  final double purr;

  /// 0..1: ears and whiskers lean forward, the content cat.
  final double relaxed;

  /// 0..1: ear forward, wider eyes, tail up a little.
  final double curiosity;

  /// Head tilt in degrees (positive turns clockwise).
  final double headTilt;

  /// Head offset in art units (positive right).
  final double headShiftX;

  /// Head offset in art units (positive down).
  final double headShiftY;

  /// Tail rotation in degrees in the art's frame (-12 up .. +12 down).
  final double tailWag;

  /// Extra body scale about the chest (0.025 is 2.5 % bigger).
  final double bodyPulse;

  /// Left paw lift in art units (kneading).
  final double pawLiftLeft;

  /// Right paw lift in art units (kneading).
  final double pawLiftRight;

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

  /// A string just became done: the slow blink held, ears forward.
  static const done = MascotPose(
    slowBlink: 1,
    relaxed: 1,
    tailWag: 8,
    headShiftX: -2,
    headShiftY: 2,
    headTilt: -2,
    bodyPulse: 0.01,
  );

  /// Every string is done: the purr. This is the static frame (chest in, left
  /// paw kneading) that reduce motion holds; the purr loop replaces the body,
  /// paw, head and tail values around it.
  static const celebration = MascotPose(
    purr: 1,
    relaxed: 1,
    bodyPulse: 0.025,
    pawLiftLeft: 7,
    headShiftX: -4,
    headShiftY: 3,
    headTilt: -4,
    tailWag: 5,
  );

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
    if (to == MascotMood.done || from == MascotMood.done) {
      return mascotSlowBlinkDuration;
    }
    return mascotEnterDuration;
  }

  /// A pose with the given fields replaced.
  MascotPose copyWith({
    double? furrowLeft,
    double? furrowRight,
    double? pupilDilation,
    double? tuftPop,
    double? slowBlink,
    double? purr,
    double? relaxed,
    double? curiosity,
    double? headTilt,
    double? headShiftX,
    double? headShiftY,
    double? tailWag,
    double? bodyPulse,
    double? pawLiftLeft,
    double? pawLiftRight,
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
    slowBlink: slowBlink ?? this.slowBlink,
    purr: purr ?? this.purr,
    relaxed: relaxed ?? this.relaxed,
    curiosity: curiosity ?? this.curiosity,
    headTilt: headTilt ?? this.headTilt,
    headShiftX: headShiftX ?? this.headShiftX,
    headShiftY: headShiftY ?? this.headShiftY,
    tailWag: tailWag ?? this.tailWag,
    bodyPulse: bodyPulse ?? this.bodyPulse,
    pawLiftLeft: pawLiftLeft ?? this.pawLiftLeft,
    pawLiftRight: pawLiftRight ?? this.pawLiftRight,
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
      slowBlink: mix(a.slowBlink, b.slowBlink),
      purr: mix(a.purr, b.purr),
      relaxed: mix(a.relaxed, b.relaxed),
      curiosity: mix(a.curiosity, b.curiosity),
      headTilt: mix(a.headTilt, b.headTilt),
      headShiftX: mix(a.headShiftX, b.headShiftX),
      headShiftY: mix(a.headShiftY, b.headShiftY),
      tailWag: mix(a.tailWag, b.tailWag),
      bodyPulse: mix(a.bodyPulse, b.bodyPulse),
      pawLiftLeft: mix(a.pawLiftLeft, b.pawLiftLeft),
      pawLiftRight: mix(a.pawLiftRight, b.pawLiftRight),
      blink: mix(a.blink, b.blink),
      earTwitchLeft: mix(a.earTwitchLeft, b.earTwitchLeft),
      earTwitchRight: mix(a.earTwitchRight, b.earTwitchRight),
      breath: mix(a.breath, b.breath),
      lookX: mix(a.lookX, b.lookX),
      lookY: mix(a.lookY, b.lookY),
    );
  }

  /// Adds the idle micro animation values of [motion] to this pose.
  ///
  /// No idle blink on top of the slow blink: the lids are already down.
  MascotPose withMotion(MascotMotion motion) => copyWith(
    blink: blink + motion.blink * (1 - blink) * (1 - slowBlink.clamp(0.0, 1.0)),
    earTwitchLeft: earTwitchLeft + motion.earTwitchLeft,
    earTwitchRight: earTwitchRight + motion.earTwitchRight,
    tailWag: tailWag + motion.tailWag,
    breath: breath + motion.breath,
    lookX: lookX + motion.lookX,
    lookY: lookY + motion.lookY,
  );

  /// Blends the purr loop [purring] into this pose by [purr]: the body, paws,
  /// head and tail follow the loop as the eyes close, and ease back to the
  /// pose's own values as they open.
  MascotPose withPurr(MascotPurr purring) {
    double mix(double own, double loop) => lerpDouble(own, loop, purr)!;
    return copyWith(
      bodyPulse: mix(bodyPulse, purring.bodyPulse),
      pawLiftLeft: mix(pawLiftLeft, purring.pawLiftLeft),
      pawLiftRight: mix(pawLiftRight, purring.pawLiftRight),
      headShiftX: mix(headShiftX, purring.headShiftX),
      headShiftY: mix(headShiftY, purring.headShiftY),
      headTilt: mix(headTilt, purring.headTilt),
      tailWag: mix(tailWag, purring.tailWag),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is MascotPose &&
      other.furrowLeft == furrowLeft &&
      other.furrowRight == furrowRight &&
      other.pupilDilation == pupilDilation &&
      other.tuftPop == tuftPop &&
      other.slowBlink == slowBlink &&
      other.purr == purr &&
      other.relaxed == relaxed &&
      other.curiosity == curiosity &&
      other.headTilt == headTilt &&
      other.headShiftX == headShiftX &&
      other.headShiftY == headShiftY &&
      other.tailWag == tailWag &&
      other.bodyPulse == bodyPulse &&
      other.pawLiftLeft == pawLiftLeft &&
      other.pawLiftRight == pawLiftRight &&
      other.blink == blink &&
      other.earTwitchLeft == earTwitchLeft &&
      other.earTwitchRight == earTwitchRight &&
      other.breath == breath &&
      other.lookX == lookX &&
      other.lookY == lookY;

  @override
  int get hashCode => Object.hashAll([
    furrowLeft,
    furrowRight,
    pupilDilation,
    tuftPop,
    slowBlink,
    purr,
    relaxed,
    curiosity,
    headTilt,
    headShiftX,
    headShiftY,
    tailWag,
    bodyPulse,
    pawLiftLeft,
    pawLiftRight,
    blink,
    earTwitchLeft,
    earTwitchRight,
    breath,
    lookX,
    lookY,
  ]);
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
