import 'dart:math' as math;

import 'mascot_idle_motion.dart';

/// The chest pulses this often (about 3 Hz) and this much (2.8 % at most).
const mascotPurrPulsePeriod = Duration(milliseconds: 333);
const mascotPurrPulseDepth = 0.028;

/// A paw knead takes this long; the paws alternate, half a period apart.
const mascotKneadPeriod = Duration(milliseconds: 1100);

/// How high a kneading paw lifts, in art units.
const mascotKneadLift = 7.0;

/// Share of the knead period a paw spends off the ground.
const _kneadShare = 0.45;

/// The head sways from the left lean to the right lean in this time. The
/// reach stays inside the cropped art: -5..+4 units, -6..+5 degrees.
const mascotHeadSwayPeriod = Duration(milliseconds: 2400);
const mascotHeadSwayX = (left: -5.0, right: 4.0);
const mascotHeadSwayTilt = (left: -6.0, right: 5.0);

/// The head sits this far down while it sways.
const mascotHeadSwayY = 3.0;

/// The tail sways between these angles (degrees) in this time.
const mascotPurrTailPeriod = Duration(milliseconds: 1800);
const mascotPurrTailSway = (low: 3.0, high: 12.0);

/// How often the purr is sampled: the loop is a smooth motion, so one sample
/// per frame at 30 fps is enough.
const mascotPurrStep = mascotAnimatingStep;

/// The purr loop at one instant: the values of the pose fields it drives.
///
/// Pure function of the time passed to [MascotPurr.at]: no clock, no state,
/// so tests use fake time.
class MascotPurr {
  const MascotPurr._({
    required this.bodyPulse,
    required this.pawLiftLeft,
    required this.pawLiftRight,
    required this.headShiftX,
    required this.headShiftY,
    required this.headTilt,
    required this.tailWag,
  });

  /// The purr at [elapsed].
  factory MascotPurr.at(Duration elapsed) {
    double phase(Duration period) =>
        (elapsed.inMicroseconds % period.inMicroseconds) /
        period.inMicroseconds;
    // 0 -> 1 -> 0 over one period, starting at 0.
    double hump(double phase) => (1 - math.cos(2 * math.pi * phase)) / 2;
    double between(double low, double high, double amount) =>
        low + (high - low) * amount;

    double knead(double phase) => phase >= _kneadShare
        ? 0
        : mascotKneadLift * math.sin(math.pi * phase / _kneadShare);

    final kneadPhase = phase(mascotKneadPeriod);
    final sway = hump(phase(mascotHeadSwayPeriod));
    return MascotPurr._(
      bodyPulse: mascotPurrPulseDepth * hump(phase(mascotPurrPulsePeriod)),
      pawLiftLeft: knead(kneadPhase),
      pawLiftRight: knead((kneadPhase + 0.5) % 1),
      headShiftX: between(mascotHeadSwayX.left, mascotHeadSwayX.right, sway),
      headShiftY: mascotHeadSwayY,
      headTilt: between(
        mascotHeadSwayTilt.left,
        mascotHeadSwayTilt.right,
        sway,
      ),
      tailWag: between(
        mascotPurrTailSway.low,
        mascotPurrTailSway.high,
        hump(phase(mascotPurrTailPeriod)),
      ),
    );
  }

  /// Extra body scale.
  final double bodyPulse;

  /// Left paw lift in art units.
  final double pawLiftLeft;

  /// Right paw lift in art units.
  final double pawLiftRight;

  /// Head offset in art units.
  final double headShiftX, headShiftY;

  /// Head tilt in degrees.
  final double headTilt;

  /// Tail rotation in degrees.
  final double tailWag;
}
