import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../providers.dart';
import '../tuner_state.dart';
import 'mascot_idle_motion.dart';
import 'mascot_mood.dart';
import 'mascot_painter.dart';
import 'mascot_pose.dart';

/// Screen reader label: the cat is decoration with a name, nothing to tap.
const karamukLabel = 'Karamuk, kedi';

/// Height of the bust in the top bar (dp).
const karamukHeight = 60.0;

/// Width of the box the bust is drawn in: wide enough for the tail and for the
/// tufts of the spooked pose.
const karamukWidth = 68.0;

/// How often the idle micro animations are sampled. A timer instead of a
/// vsync ticker: no frame is forced while the pose does not change.
const _motionPeriod = Duration(milliseconds: 33);

/// Resolution the idle motion is rounded to, so that slow drifts (breathing,
/// a glance) repaint a few times per second, not every sample.
const _breathStep = 0.3;
const _lookStep = 0.3;
const _degreeStep = 0.5;
const _blinkStep = 0.1;

/// Karamuk the cat: reacts to the tuner state, silent, decorative.
///
/// It listens to the tuner itself and repaints only its own small canvas, so
/// the screen around it does not rebuild. With reduce motion on it shows the
/// static pose of the current mood: no tween, no idle loops.
class Karamuk extends ConsumerStatefulWidget {
  /// Creates the cat; [random] seeds the idle micro animations (tests).
  const Karamuk({
    super.key,
    this.height = karamukHeight,
    this.width = karamukWidth,
    this.random,
  });

  /// Height of the bust.
  final double height;

  /// Width of the box the bust is centred in.
  final double width;

  /// Source of the irregular idle intervals.
  final math.Random? random;

  @override
  ConsumerState<Karamuk> createState() => _KaramukState();
}

class _KaramukState extends ConsumerState<Karamuk>
    with SingleTickerProviderStateMixin {
  final _policy = MascotMoodPolicy();
  late final MascotIdleMotion _motion = MascotIdleMotion(random: widget.random);
  late final AnimationController _tween = AnimationController(vsync: this)
    ..addListener(_onTween);
  final ValueNotifier<MascotPose> _pose = ValueNotifier(MascotPose.idle);

  MascotMood _mood = MascotMood.idle;
  MascotPose _from = MascotPose.idle;
  MascotPose _to = MascotPose.idle;
  MascotPose _base = MascotPose.idle;
  Timer? _holdTimer;
  int _holdGeneration = 0;
  Timer? _motionTimer;
  Duration _idleClock = Duration.zero;
  bool _reduceMotion = false;

  @override
  void initState() {
    super.initState();
    _applyMood(_policy.onState(ref.read(tunerProvider)), animate: false);
    _syncHold();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduce = MediaQuery.disableAnimationsOf(context);
    if (reduce == _reduceMotion && _motionTimer != null) return;
    _reduceMotion = reduce;
    if (reduce) {
      _tween.stop();
      _base = _to;
      _stopMotion();
      _publish();
    } else {
      _startMotion();
    }
  }

  @override
  void dispose() {
    _holdTimer?.cancel();
    _motionTimer?.cancel();
    _tween.dispose();
    _pose.dispose();
    super.dispose();
  }

  void _onState(TunerState state) {
    final mood = _policy.onState(state);
    _syncHold();
    _applyMood(mood, animate: true);
  }

  /// Starts (or replaces) the timer of a done or celebration hold.
  void _syncHold() {
    if (_policy.holdGeneration == _holdGeneration) return;
    _holdGeneration = _policy.holdGeneration;
    _holdTimer?.cancel();
    final hold = _policy.hold;
    if (hold == null) return;
    _holdTimer = Timer(hold, () {
      if (!mounted) return;
      _applyMood(_policy.holdElapsed(), animate: true);
    });
  }

  void _applyMood(MascotMood next, {required bool animate}) {
    if (next == _mood && _to == MascotPose.forMood(next)) return;
    final previous = _mood;
    _mood = next;
    _from = _base;
    _to = MascotPose.forMood(next);
    if (!animate || _reduceMotion) {
      _tween.stop();
      _base = _to;
      _publish();
      return;
    }
    _tween.duration = MascotPose.durationFor(previous, next);
    _tween.forward(from: 0);
  }

  void _onTween() {
    final t = Curves.easeInOut.transform(_tween.value);
    _base = MascotPose.lerp(_from, _to, t);
    _publish();
  }

  void _startMotion() {
    _motionTimer ??= Timer.periodic(_motionPeriod, (_) {
      _idleClock += _motionPeriod;
      _publish();
    });
  }

  void _stopMotion() {
    _motionTimer?.cancel();
    _motionTimer = null;
  }

  void _publish() {
    var pose = _base;
    final moves =
        !_reduceMotion &&
        _mood != MascotMood.spooked &&
        _mood != MascotMood.celebration;
    if (moves) pose = pose.withMotion(_quantized(_motion.at(_idleClock)));
    if (pose != _pose.value) _pose.value = pose;
  }

  MascotMotion _quantized(MascotMotion m) {
    double snap(double v, double step) => (v / step).round() * step;
    return MascotMotion(
      blink: snap(m.blink, _blinkStep),
      earTwitchLeft: snap(m.earTwitchLeft, _degreeStep),
      earTwitchRight: snap(m.earTwitchRight, _degreeStep),
      tailWag: snap(m.tailWag, _degreeStep),
      breath: snap(m.breath, _breathStep),
      lookX: snap(m.lookX, _lookStep),
      lookY: snap(m.lookY, _lookStep),
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(tunerProvider, (_, next) => _onState(next));
    return Semantics(
      label: karamukLabel,
      image: true,
      excludeSemantics: true,
      child: RepaintBoundary(
        child: SizedBox(
          width: widget.width,
          height: widget.height,
          child: ValueListenableBuilder<MascotPose>(
            valueListenable: _pose,
            builder: (context, pose, _) => CustomPaint(
              size: Size(widget.width, widget.height),
              painter: KaramukPainter(pose: pose),
            ),
          ),
        ),
      ),
    );
  }
}
