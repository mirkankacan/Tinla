import 'package:material_ui/material_ui.dart';

import '../../domain/tunings.dart';
import '../instrument_headstock.dart';
import '../mascot/mascot_painter.dart';
import '../mascot/mascot_pose.dart';
import '../mascot/mascot_rig.dart';
import 'intro_timeline.dart';

/// The splash logo, drawn at the size of the native Android splash icon so the
/// hand-over from the system splash does not jump.
const introLogoAsset = 'assets/brand/icon-foreground-1024.png';
const _logoSize = 288.0;
const _headstockMaxWidth = 360.0;
const _catHeight = 96.0;
const _catWidth = 110.0;

/// Plays the opening animation over [child] once per cold start.
///
/// [child] is built from the first frame underneath, so its own start-up (the
/// microphone session) never waits for the intro. A tap skips the intro; with
/// the system's "remove animations" on, it does not play at all. The gate is
/// created once with the app, so resuming from the background does not replay.
class IntroGate extends StatefulWidget {
  /// Creates the gate.
  const IntroGate({required this.child, super.key});

  /// The screen the intro reveals.
  final Widget child;

  @override
  State<IntroGate> createState() => _IntroGateState();
}

class _IntroGateState extends State<IntroGate>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller =
      AnimationController(vsync: this, duration: introDuration)
        ..addStatusListener((status) {
          if (status == AnimationStatus.completed) _finish();
        });
  bool _started = false;
  bool _finished = false;
  bool _catReady = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      _finished = true;
      return;
    }
    // The first frame builds the tuner underneath and is slow, and compiling
    // the cat stalls the next one. The clock runs on wall time, so starting it
    // earlier would spend the storyboard inside those stalls: it starts on the
    // frame after both, while the logo stays up.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      MascotRig.warm();
      setState(() => _catReady = true);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _controller.forward();
      });
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _finish() {
    if (_finished || !mounted) return;
    setState(() => _finished = true);
  }

  void _skip() {
    _controller.stop();
    _finish();
  }

  @override
  Widget build(BuildContext context) => Stack(
    // The child keeps its slot (index 0) when the overlay leaves, so its state
    // and the running microphone session survive.
    textDirection: TextDirection.ltr,
    children: [
      widget.child,
      if (!_finished)
        Positioned.fill(
          child: GestureDetector(
            key: const Key('intro-overlay'),
            behavior: HitTestBehavior.opaque,
            onTap: _skip,
            child: ExcludeSemantics(
              child: AnimatedBuilder(
                animation: _controller,
                builder: (context, _) => _IntroOverlay(
                  frame: introFrame(introDuration * _controller.value),
                  catReady: _catReady,
                ),
              ),
            ),
          ),
        ),
    ],
  );
}

class _IntroOverlay extends StatelessWidget {
  const _IntroOverlay({required this.frame, required this.catReady});

  final IntroFrame frame;
  final bool catReady;

  @override
  Widget build(BuildContext context) {
    final active = frame.activeString;
    return Opacity(
      opacity: frame.overlayOpacity,
      child: ColoredBox(
        color: Theme.of(context).colorScheme.surface,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Center(
              child: Opacity(
                opacity: frame.logoOpacity,
                child: Transform.scale(
                  scale: frame.logoScale,
                  child: Image.asset(
                    introLogoAsset,
                    width: _logoSize,
                    height: _logoSize,
                    cacheWidth: (_logoSize * 3).round(),
                  ),
                ),
              ),
            ),
            Opacity(
              opacity: frame.headstockOpacity,
              child: SafeArea(
                child: Column(
                  children: [
                    Expanded(
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(
                            maxWidth: _headstockMaxWidth,
                          ),
                          child: InstrumentHeadstock(
                            tuning: standardTuning,
                            detectedIndex: active,
                            detectedInTune: active != null,
                            lockedIndex: null,
                            doneIndices: {
                              for (var i = 0; i < frame.doneCount; i++) i,
                            },
                            onTapString: (_) {},
                          ),
                        ),
                      ),
                    ),
                    SizedBox(
                      width: _catWidth,
                      height: _catHeight,
                      child: catReady && frame.catOpacity > 0
                          ? Opacity(
                              opacity: frame.catOpacity,
                              child: CustomPaint(
                                painter: KaramukPainter(
                                  pose: MascotPose.lerp(
                                    MascotPose.idle,
                                    MascotPose.done,
                                    frame.catBlink,
                                  ),
                                ),
                              ),
                            )
                          : null,
                    ),
                    const SizedBox(height: 24),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
