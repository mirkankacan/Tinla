import 'dart:math' as math;

import 'mascot_pose.dart';

/// Gap between blinks.
const mascotBlinkGap = (
  min: Duration(milliseconds: 2500),
  max: Duration(milliseconds: 6000),
);

/// Length of one blink (lid down and up).
const mascotBlinkLength = Duration(milliseconds: 240);

/// Gap between ear twitches.
const mascotTwitchGap = (min: Duration(seconds: 6), max: Duration(seconds: 14));

/// Length of one ear twitch.
const mascotTwitchLength = Duration(milliseconds: 320);

/// Ear twitch angles in degrees (back, forward).
const mascotTwitchBack = -11.0;
const mascotTwitchForward = 7.0;

/// Gap between tail wags.
const mascotWagGap = (min: Duration(seconds: 5), max: Duration(seconds: 11));

/// Length of one tail wag.
const mascotWagLength = Duration(milliseconds: 1400);

/// Tail wag extremes in degrees (up is negative).
const mascotWagUp = -12.0;
const mascotWagDown = 5.0;

/// Gap between glances and how long one lasts.
const mascotLookGap = (min: Duration(seconds: 4), max: Duration(seconds: 9));
const mascotLookLength = Duration(milliseconds: 1400);

/// Pupil travel of a glance in art units.
const mascotLookReach = 2.5;

/// Breathing: period and depth in art units.
const mascotBreathPeriod = Duration(milliseconds: 3600);
const mascotBreathDepth = 1.5;

/// Resolution the output is rounded to, so slow drifts (breathing, a glance)
/// change a few times per second instead of at every sample.
const mascotBreathStep = 0.3;
const mascotLookStep = 0.3;
const mascotDegreeStep = 0.5;
const mascotBlinkStep = 0.1;

/// Sampling interval while an event (blink, twitch, wag, glance) is moving.
const mascotAnimatingStep = Duration(milliseconds: 33);

/// Resolution of the search for the next breathing level change.
const _breathSearchStep = Duration(milliseconds: 50);

typedef _Gap = ({Duration min, Duration max});

/// The idle micro animations: blinks, ear twitches, tail wags, glances and
/// breathing, at irregular intervals.
///
/// Deterministic for a given [Random] and driven only by the time passed to
/// [at], never by a clock, so tests use a seeded random and fake time. Call
/// [at] with non-decreasing times.
class MascotIdleMotion {
  /// Creates the motion source; pass a seeded [random] in tests.
  MascotIdleMotion({math.Random? random}) : _random = random ?? math.Random() {
    _nextBlink = _gap(mascotBlinkGap);
    _nextTwitch = _gap(mascotTwitchGap);
    _nextWag = _gap(mascotWagGap);
    _nextLook = _gap(mascotLookGap);
  }

  final math.Random _random;
  late Duration _nextBlink;
  late Duration _nextTwitch;
  late Duration _nextWag;
  late Duration _nextLook;
  bool _twitchLeft = true;
  double _twitchAngle = mascotTwitchBack;
  double _wagAngle = mascotWagUp;
  double _lookX = 0;
  double _lookY = 0;

  /// The motion at [elapsed] since the cat started idling.
  MascotMotion at(Duration elapsed) {
    var blink = 0.0;
    var left = 0.0;
    var right = 0.0;
    var wag = 0.0;
    var lookX = 0.0;
    var lookY = 0.0;

    if (elapsed >= _nextBlink + mascotBlinkLength) {
      _nextBlink = elapsed + _gap(mascotBlinkGap);
    } else if (elapsed >= _nextBlink) {
      blink = _bump(elapsed - _nextBlink, mascotBlinkLength);
    }

    if (elapsed >= _nextTwitch + mascotTwitchLength) {
      _nextTwitch = elapsed + _gap(mascotTwitchGap);
      _twitchLeft = _random.nextBool();
      _twitchAngle = _random.nextBool()
          ? mascotTwitchBack
          : mascotTwitchForward;
    } else if (elapsed >= _nextTwitch) {
      final amount =
          _bump(elapsed - _nextTwitch, mascotTwitchLength) * _twitchAngle;
      if (_twitchLeft) {
        left = amount;
      } else {
        right = -amount;
      }
    }

    if (elapsed >= _nextWag + mascotWagLength) {
      _nextWag = elapsed + _gap(mascotWagGap);
      _wagAngle = _random.nextBool() ? mascotWagUp : mascotWagDown;
    } else if (elapsed >= _nextWag) {
      wag = _bump(elapsed - _nextWag, mascotWagLength) * _wagAngle;
    }

    if (elapsed >= _nextLook + mascotLookLength) {
      _nextLook = elapsed + _gap(mascotLookGap);
      _lookX = (_random.nextDouble() * 2 - 1) * mascotLookReach;
      _lookY = (_random.nextDouble() * 2 - 1) * mascotLookReach * 0.4;
    } else if (elapsed >= _nextLook) {
      final amount = _bump(elapsed - _nextLook, mascotLookLength);
      lookX = _lookX * amount;
      lookY = _lookY * amount;
    }

    final phase = elapsed.inMicroseconds / mascotBreathPeriod.inMicroseconds;
    final breath = mascotBreathDepth * (1 - math.cos(2 * math.pi * phase)) / 2;
    return MascotMotion(
      blink: blink,
      earTwitchLeft: left,
      earTwitchRight: right,
      tailWag: wag,
      breath: breath,
      lookX: lookX,
      lookY: lookY,
    );
  }

  /// [motion] rounded to the output resolution.
  static MascotMotion quantize(MascotMotion motion) {
    double snap(double value, double step) => (value / step).round() * step;
    return MascotMotion(
      blink: snap(motion.blink, mascotBlinkStep),
      earTwitchLeft: snap(motion.earTwitchLeft, mascotDegreeStep),
      earTwitchRight: snap(motion.earTwitchRight, mascotDegreeStep),
      tailWag: snap(motion.tailWag, mascotDegreeStep),
      breath: snap(motion.breath, mascotBreathStep),
      lookX: snap(motion.lookX, mascotLookStep),
      lookY: snap(motion.lookY, mascotLookStep),
    );
  }

  /// The next time (after a call of [at] with [elapsed]) at which the
  /// quantised output can differ: [mascotAnimatingStep] later while an event
  /// is moving, otherwise the sooner of the next event and the next breathing
  /// level. Lets the owner keep one timer instead of sampling at a fixed rate.
  Duration nextChange(Duration elapsed) {
    bool moving(Duration start, Duration length) =>
        elapsed >= start && elapsed < start + length;
    if (moving(_nextBlink, mascotBlinkLength) ||
        moving(_nextTwitch, mascotTwitchLength) ||
        moving(_nextWag, mascotWagLength) ||
        moving(_nextLook, mascotLookLength)) {
      return elapsed + mascotAnimatingStep;
    }
    final nextEvent = [
      _nextBlink,
      _nextTwitch,
      _nextWag,
      _nextLook,
    ].reduce((a, b) => a < b ? a : b);
    final level = _breathLevel(elapsed);
    for (
      var t = elapsed + _breathSearchStep;
      t < nextEvent;
      t += _breathSearchStep
    ) {
      if (_breathLevel(t) != level) return t;
    }
    return nextEvent;
  }

  static int _breathLevel(Duration elapsed) {
    final phase = elapsed.inMicroseconds / mascotBreathPeriod.inMicroseconds;
    final breath = mascotBreathDepth * (1 - math.cos(2 * math.pi * phase)) / 2;
    return (breath / mascotBreathStep).round();
  }

  Duration _gap(_Gap gap) =>
      gap.min +
      Duration(
        microseconds:
            (_random.nextDouble() * (gap.max - gap.min).inMicroseconds).round(),
      );

  /// 0 -> 1 -> 0 over [length] (a smooth hump).
  static double _bump(Duration into, Duration length) {
    final phase = into.inMicroseconds / length.inMicroseconds;
    return math.sin(math.pi * phase.clamp(0.0, 1.0));
  }
}
