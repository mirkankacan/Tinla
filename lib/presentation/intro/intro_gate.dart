import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import '../turkish_case.dart';
import 'intro_logo_painter.dart';
import 'intro_timeline.dart';

/// The logo box, the size of the native Android splash icon, so the hand-over
/// from the system splash does not jump.
const _logoSize = 288.0;

/// How far the logo rises to make room for the wordmark.
const _logoRise = 36.0;

/// Wordmark centre below the screen centre, and how far it slides up into it.
const _wordOffset = 128.0;
const _wordSlide = 16.0;
const _wordSize = 44.0;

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

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      _finished = true;
      return;
    }
    // The first frame builds the tuner underneath and is slow, and the tuner's
    // cat compiles its art right after it. The clock runs on wall time, so
    // starting it earlier would spend the storyboard inside those stalls: it
    // starts on the frame after both, while the logo stays up.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      WidgetsBinding.instance
        ..addPostFrameCallback((_) {
          if (mounted) _controller.forward();
        })
        ..scheduleFrame();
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
                ),
              ),
            ),
          ),
        ),
    ],
  );
}

class _IntroOverlay extends StatelessWidget {
  const _IntroOverlay({required this.frame});

  final IntroFrame frame;

  @override
  Widget build(BuildContext context) {
    final colors = TunerColors.of(context);
    final ink = Theme.of(context).colorScheme.surface;
    return Opacity(
      opacity: frame.overlayOpacity,
      child: ColoredBox(
        color: ink,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Center(
              child: Transform.translate(
                offset: Offset(0, -_logoRise * frame.lift),
                child: Transform.rotate(
                  angle: frame.swayDegrees * math.pi / 180,
                  child: CustomPaint(
                    size: const Size.square(_logoSize),
                    painter: IntroLogoPainter(
                      frame: frame,
                      body: colors.copper,
                      shadow: colors.copperDeep,
                      light: colors.copperLight,
                      ink: ink,
                      string: logoStringColor,
                      litString: colors.enamelWhite,
                    ),
                  ),
                ),
              ),
            ),
            Center(
              child: Transform.translate(
                offset: Offset(0, _wordOffset + _wordSlide * (1 - frame.lift)),
                child: Opacity(
                  opacity: frame.lift,
                  child: Text(
                    turkishUpper('Tınla'),
                    style: tunerText(
                      size: _wordSize,
                      weight: 800,
                      width: 112,
                      spacingEm: 0.22,
                      color: colors.copperLight,
                    ).copyWith(decoration: TextDecoration.none),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
