import 'dart:math' as math;

/// Length of the opening animation.
const introDuration = Duration(milliseconds: 2200);

/// Strings of the logo guitar, plucked one after another.
const introStringCount = 6;

// Storyboard times in seconds.
const _strumStart = 0.35;
const _strumStep = 0.07;
const _bendAmplitude = 7.0;
const _bendDecay = 0.22;
const _bendHz = 11.0;
const _litFor = 0.16;
const _swayDecay = 0.18;
const _swayHz = 5.0;
const _swayDegreesPerPluck = 1.1;
const _curlRedrawStart = 0.63;
const _curlRedrawEnd = 1.25;
const _curlRedrawFrom = 0.72;
const _liftStart = 0.95;
const _liftEnd = 1.4;
const _exitStart = 1.85;

/// What the intro shows at one instant.
class IntroFrame {
  const IntroFrame({
    required this.bends,
    required this.lit,
    required this.swayDegrees,
    required this.curlDraw,
    required this.lift,
    required this.overlayOpacity,
  });

  /// Sideways bend of each string, in logo units.
  final List<double> bends;

  /// Strings that flash because they were just plucked.
  final List<bool> lit;

  /// Tilt of the whole logo while it rings.
  final double swayDegrees;

  /// How much of the curled string is drawn, 0..1.
  final double curlDraw;

  /// 0..1: the logo moves up and the wordmark appears.
  final double lift;

  /// 1 while the intro covers the tuner, 0 once it has faded away.
  final double overlayOpacity;
}

double _ramp(double t, double from, double to) =>
    ((t - from) / (to - from)).clamp(0.0, 1.0);

double _easeOut(double x) => 1 - math.pow(1 - x, 3).toDouble();

double _seconds(Duration t) =>
    t.inMicroseconds / Duration.microsecondsPerSecond;

/// The intro at time [t]: pure, so the storyboard is testable without a widget.
/// Times before 0 and after [introDuration] are clamped.
IntroFrame introFrame(Duration t) {
  final end = _seconds(introDuration);
  final now = _seconds(t).clamp(0.0, end);
  final bends = <double>[];
  final lit = <bool>[];
  var sway = 0.0;
  for (var string = 0; string < introStringCount; string++) {
    final since = now - (_strumStart + string * _strumStep);
    if (since < 0) {
      bends.add(0);
      lit.add(false);
      continue;
    }
    bends.add(
      _bendAmplitude *
          math.exp(-since / _bendDecay) *
          math.sin(since * 2 * math.pi * _bendHz),
    );
    lit.add(since < _litFor);
    sway +=
        math.exp(-since / _swayDecay) *
        math.sin(since * 2 * math.pi * _swayHz) *
        _swayDegreesPerPluck;
  }
  final curl = now < _curlRedrawStart
      ? 1.0
      : _curlRedrawFrom +
            (1 - _curlRedrawFrom) *
                _easeOut(_ramp(now, _curlRedrawStart, _curlRedrawEnd));
  return IntroFrame(
    bends: bends,
    lit: lit,
    swayDegrees: sway,
    curlDraw: curl,
    lift: _easeOut(_ramp(now, _liftStart, _liftEnd)),
    overlayOpacity: 1 - _ramp(now, _exitStart, end),
  );
}
