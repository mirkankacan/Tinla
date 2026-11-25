import 'dart:math' as math;

/// Length of the opening animation.
const introDuration = Duration(milliseconds: 3300);

/// Number of strings plucked in the intro (a guitar in standard tuning).
const introStringCount = 6;

const _logoFadeStart = Duration(milliseconds: 400);
const _logoFadeEnd = Duration(milliseconds: 900);
const _pluckStart = Duration(milliseconds: 900);
const _pluckSpan = Duration(milliseconds: 260);
const _catStart = Duration(milliseconds: 2200);
const _catEnd = Duration(milliseconds: 2700);
const _exitStart = Duration(milliseconds: 2700);

/// How much the logo grows while it fades into the headstock.
const _logoGrowth = 1.6;

/// What the intro shows at one instant. Every value is 0..1 unless noted.
class IntroFrame {
  const IntroFrame({
    required this.logoOpacity,
    required this.logoScale,
    required this.headstockOpacity,
    required this.activeString,
    required this.doneCount,
    required this.catOpacity,
    required this.catBlink,
    required this.overlayOpacity,
  });

  /// The static logo that continues the native splash.
  final double logoOpacity;

  /// 1 at the start, growing while the logo fades.
  final double logoScale;

  /// The guitar headstock that takes over from the logo.
  final double headstockOpacity;

  /// The string being plucked now (0 is the lowest), or null.
  final int? activeString;

  /// Strings already plucked: they are shown as done.
  final int doneCount;

  /// Karamuk's opacity.
  final double catOpacity;

  /// 0 eyes open, 1 the held slow blink.
  final double catBlink;

  /// 1 while the intro covers the tuner, 0 once it has faded away.
  final double overlayOpacity;
}

double _ramp(Duration t, Duration from, Duration to) {
  if (t <= from) return 0;
  if (t >= to) return 1;
  return (t - from).inMicroseconds / (to - from).inMicroseconds;
}

/// The intro at time [t]: pure, so the storyboard is testable without a widget.
/// Times before 0 and after [introDuration] are clamped.
IntroFrame introFrame(Duration t) {
  final clamped = Duration(
    microseconds: t.inMicroseconds.clamp(0, introDuration.inMicroseconds),
  );
  final sinceFirstPluck = clamped - _pluckStart;
  final plucked = sinceFirstPluck.isNegative
      ? 0
      : math.min(
          introStringCount,
          sinceFirstPluck.inMicroseconds ~/ _pluckSpan.inMicroseconds,
        );
  final active = !sinceFirstPluck.isNegative && plucked < introStringCount
      ? plucked
      : null;
  final logoFade = _ramp(clamped, _logoFadeStart, _logoFadeEnd);
  return IntroFrame(
    logoOpacity: 1 - logoFade,
    logoScale: 1 + (_logoGrowth - 1) * logoFade,
    headstockOpacity: logoFade,
    activeString: active,
    doneCount: plucked,
    catOpacity: _ramp(clamped, _catStart, _catEnd),
    catBlink: _ramp(clamped, _catStart, _catEnd),
    overlayOpacity: 1 - _ramp(clamped, _exitStart, introDuration),
  );
}
