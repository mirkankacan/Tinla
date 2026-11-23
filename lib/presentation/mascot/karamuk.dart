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
import 'mascot_purr_motion.dart';
import 'mascot_rig.dart';

/// Screen reader label: the cat is decoration with a name, nothing to tap.
const karamukLabel = 'Karamuk, kedi';

/// Height of the bust in the top bar (dp).
const karamukHeight = 60.0;

/// Width of the box the bust is drawn in: wide enough for the tail and for the
/// tufts of the spooked pose.
const karamukWidth = 68.0;

/// Time since the cat appeared; injected so tests run on fake time.
typedef MascotClock = Duration Function();

/// Karamuk the cat: reacts to the tuner state, silent, decorative.
///
/// It listens to the tuner itself and repaints only its own small canvas, so
/// the screen around it does not rebuild. With reduce motion on it shows the
/// static pose of the current mood: no tween, no idle loops.
///
/// The idle micro animations and the purr loop of the celebration run on ONE
/// timer at a time, set for the next moment the pose can change. The timer is
/// cancelled while the app is paused or hidden, while the route is not visible
/// (`TickerMode` off), with reduce motion (the celebration then holds the
/// static purr frame), and in spooked, which does not idle-animate.
///
/// A second timer, `_holdTimer`, owns the minimum dwell of the current mood:
/// the policy announces it through `hold` and `holdGeneration`, and the timer
/// is replaced or cancelled whenever the generation changes.
class Karamuk extends ConsumerStatefulWidget {
  /// Creates the cat; [random] seeds the idle micro animations and [clock]
  /// measures elapsed time (tests).
  const Karamuk({
    super.key,
    this.height = karamukHeight,
    this.width = karamukWidth,
    this.random,
    this.clock,
  });

  /// Height of the bust.
  final double height;

  /// Width of the box the bust is centred in.
  final double width;

  /// Source of the irregular idle intervals.
  final math.Random? random;

  /// Elapsed time source; defaults to a stopwatch started with the cat.
  final MascotClock? clock;

  @override
  ConsumerState<Karamuk> createState() => _KaramukState();
}

class _KaramukState extends ConsumerState<Karamuk>
    with SingleTickerProviderStateMixin {
  final _policy = MascotMoodPolicy();
  late final MascotIdleMotion _motion = MascotIdleMotion(random: widget.random);
  late final Stopwatch _stopwatch = Stopwatch()..start();
  late final MascotClock _clock = widget.clock ?? (() => _stopwatch.elapsed);
  late final AnimationController _tween = AnimationController(vsync: this)
    ..addListener(_onTween);
  late final AppLifecycleListener _lifecycle;
  final ValueNotifier<MascotPose> _pose = ValueNotifier(MascotPose.idle);

  MascotMood _mood = MascotMood.idle;
  MascotPose _from = MascotPose.idle;
  MascotPose _to = MascotPose.idle;
  MascotPose _base = MascotPose.idle;
  Timer? _holdTimer;
  int _holdGeneration = 0;
  Timer? _motionTimer;
  bool _reduceMotion = false;
  bool _tickersOn = true;
  bool _appVisible = true;
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onStateChange: _onLifecycle);
    _applyMood(_policy.onState(ref.read(tunerProvider)), animate: false);
    _syncHold();
    // Parse the art after the first frame so that frame is not spent on it.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      MascotRig.warm();
      setState(() => _ready = true);
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _tickersOn = TickerMode.valuesOf(context).enabled;
    final reduce = MediaQuery.disableAnimationsOf(context);
    if (reduce != _reduceMotion) {
      _reduceMotion = reduce;
      if (reduce) {
        _tween.stop();
        _base = _to;
        _publish();
      }
    }
    _syncMotion();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _holdTimer?.cancel();
    _motionTimer?.cancel();
    _tween.dispose();
    _pose.dispose();
    super.dispose();
  }

  void _onLifecycle(AppLifecycleState state) {
    _appVisible =
        state == AppLifecycleState.resumed ||
        state == AppLifecycleState.inactive;
    _syncMotion();
  }

  void _onState(TunerState state) {
    final mood = _policy.onState(state);
    _syncHold();
    _applyMood(mood, animate: true);
  }

  /// Starts (or replaces, or cancels) the timer of the dwell of the mood.
  void _syncHold() {
    if (_policy.holdGeneration == _holdGeneration) return;
    _holdGeneration = _policy.holdGeneration;
    _holdTimer?.cancel();
    final hold = _policy.hold;
    if (hold == null) return;
    _holdTimer = Timer(hold, () {
      if (!mounted) return;
      _applyMood(_policy.holdElapsed(), animate: true);
      _syncHold();
    });
  }

  void _applyMood(MascotMood next, {required bool animate}) {
    if (next == _mood && _to == MascotPose.forMood(next)) return;
    final previous = _mood;
    final bakeIdle = _idleRuns && !_idleMovesIn(next);
    _mood = next;
    // The purr loop needs no hand-over (it is weighted by `purr`, so the
    // pose is continuous), but the idle micro animation must not snap to 0
    // when the next mood does not idle-animate: bake it into the start pose.
    _from = bakeIdle
        ? _base.withMotion(MascotIdleMotion.quantize(_motion.at(_clock())))
        : _base;
    _to = MascotPose.forMood(next);
    if (!animate || _reduceMotion) {
      _tween.stop();
      _base = _to;
      _publish();
    } else {
      _tween.duration = MascotPose.durationFor(previous, next);
      _tween.forward(from: 0);
    }
    _syncMotion();
  }

  void _onTween() {
    final t = Curves.easeInOut.transform(_tween.value);
    _base = MascotPose.lerp(_from, _to, t);
    _publish();
  }

  static bool _idleMovesIn(MascotMood mood) =>
      mood != MascotMood.spooked && mood != MascotMood.celebration;

  bool get _canAnimate => !_reduceMotion && _tickersOn && _appVisible;

  bool get _idleRuns => _canAnimate && _idleMovesIn(_mood);

  /// The purr loop runs while the cat purrs and while it fades in or out.
  bool get _purrRuns => _canAnimate && (_to.purr > 0 || _base.purr > 0);

  bool get _runMotion => _idleRuns || _purrRuns;

  /// Runs the motion timer exactly while the cat can be seen idling.
  void _syncMotion() {
    if (!_runMotion) {
      _motionTimer?.cancel();
      _motionTimer = null;
      return;
    }
    if (_motionTimer == null) _tickMotion();
  }

  /// Samples the motion now and sets the one timer for its next change.
  void _tickMotion() {
    final now = _clock();
    _publish(now);
    var delay = _idleRuns ? _motion.nextChange(now) - now : mascotPurrStep;
    if (_purrRuns && mascotPurrStep < delay) delay = mascotPurrStep;
    if (delay < const Duration(milliseconds: 1)) {
      delay = const Duration(milliseconds: 1);
    }
    _motionTimer = Timer(delay, () {
      _motionTimer = null;
      if (mounted) _syncMotion();
    });
  }

  void _publish([Duration? now]) {
    var pose = _base;
    if (_runMotion) {
      final at = now ?? _clock();
      if (_purrRuns) pose = pose.withPurr(MascotPurr.at(at));
      if (_idleRuns) {
        pose = pose.withMotion(MascotIdleMotion.quantize(_motion.at(at)));
      }
    }
    if (pose != _pose.value) _pose.value = pose;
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
          child: _ready
              ? ValueListenableBuilder<MascotPose>(
                  valueListenable: _pose,
                  builder: (context, pose, _) => CustomPaint(
                    size: Size(widget.width, widget.height),
                    painter: KaramukPainter(pose: pose),
                  ),
                )
              : null,
        ),
      ),
    );
  }
}
