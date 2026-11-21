import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// Cents covered on each side of the centre.
const needleGaugeRangeCents = 50.0;

/// Gap between the canvas edge and the centre of the outermost tick.
const needleGaugeMargin = 5.0;

/// Height of the gauge.
const needleGaugeHeight = 44.0;

/// Time the needle takes to follow a new reading.
const needleGaugeDuration = Duration(milliseconds: 120);

const _needleWidth = 8.0;
const _needleTop = 1.0;
const _needleHeight = 40.0;
const _tickWidth = 2.0;
const _majorTop = 17.0;
const _minorTop = 25.0;
const _tickBottom = 38.0;
const _centreLineTop = 4.0;

/// The +-50 cent ruler with a needle bar.
///
/// [cents] is clamped to the scale; null hides the needle. The needle follows
/// new readings with a short implicit animation.
class NeedleGauge extends StatefulWidget {
  /// Creates the gauge.
  const NeedleGauge({required this.cents, required this.inTune, super.key});

  /// Signed deviation of the string, or null when nothing is detected.
  final double? cents;

  /// Colours the needle with the in-tune colour instead of the warning colour.
  final bool inTune;

  @override
  State<NeedleGauge> createState() => _NeedleGaugeState();
}

class _NeedleGaugeState extends State<NeedleGauge> {
  double _lastCents = 0;

  @override
  Widget build(BuildContext context) {
    final cents = widget.cents;
    if (cents != null) _lastCents = cents;
    final colors = TunerColors.of(context);
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(end: _lastCents),
      duration: needleGaugeDuration,
      builder: (context, animatedCents, _) => CustomPaint(
        size: const Size(double.infinity, needleGaugeHeight),
        painter: NeedleGaugePainter(
          cents: cents == null ? null : animatedCents,
          inTune: widget.inTune,
          colors: colors,
        ),
      ),
    );
  }
}

/// Paints the ruler and the needle.
class NeedleGaugePainter extends CustomPainter {
  /// Creates the painter.
  const NeedleGaugePainter({
    required this.cents,
    required this.inTune,
    required this.colors,
  });

  /// Needle position in cents, or null for no needle.
  final double? cents;

  /// Whether the needle uses the in-tune colour.
  final bool inTune;

  /// Palette to draw with.
  final TunerColors colors;

  @override
  void paint(Canvas canvas, Size size) {
    final centre = size.width / 2;
    final pixelsPerCent =
        (size.width - 2 * needleGaugeMargin) / (2 * needleGaugeRangeCents);

    // Copper guide line behind the ruler, at the centre.
    canvas.drawRect(
      Rect.fromLTRB(
        centre - _tickWidth / 2,
        _centreLineTop,
        centre + _tickWidth / 2,
        _tickBottom,
      ),
      Paint()..color = colors.copper,
    );

    final minorPaint = Paint()..color = colors.rulerMinor;
    final majorPaint = Paint()..color = colors.stringLine;
    for (var step = -5; step <= 5; step++) {
      final isMajor = step == -5 || step == 0 || step == 5;
      final x = centre + step * 10 * pixelsPerCent;
      canvas.drawRect(
        Rect.fromLTRB(
          x - _tickWidth / 2,
          isMajor ? _majorTop : _minorTop,
          x + _tickWidth / 2,
          _tickBottom,
        ),
        isMajor ? majorPaint : minorPaint,
      );
    }

    final value = cents;
    if (value == null) return;
    final needleX =
        centre +
        value.clamp(-needleGaugeRangeCents, needleGaugeRangeCents) *
            pixelsPerCent;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(
          needleX - _needleWidth / 2,
          _needleTop,
          _needleWidth,
          _needleHeight,
        ),
        const Radius.circular(1),
      ),
      Paint()..color = inTune ? colors.inTune : colors.warning,
    );
  }

  @override
  bool shouldRepaint(NeedleGaugePainter oldDelegate) =>
      oldDelegate.cents != cents ||
      oldDelegate.inTune != inTune ||
      oldDelegate.colors != colors;
}
