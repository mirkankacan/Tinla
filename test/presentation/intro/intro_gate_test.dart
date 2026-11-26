import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tinla/presentation/intro/intro_gate.dart';
import 'package:tinla/presentation/intro/intro_logo_painter.dart';
import 'package:tinla/presentation/intro/intro_timeline.dart';
import 'package:tinla/presentation/theme.dart';

class _Probe extends StatefulWidget {
  const _Probe(this.onInit);
  final VoidCallback onInit;

  @override
  State<_Probe> createState() => _ProbeState();
}

class _ProbeState extends State<_Probe> {
  @override
  void initState() {
    super.initState();
    widget.onInit();
  }

  @override
  Widget build(BuildContext context) => const Text('tuner', key: Key('tuner'));
}

IntroFrame _paintedFrame(WidgetTester tester) => tester
    .widgetList<CustomPaint>(find.byType(CustomPaint))
    .map((paint) => paint.painter)
    .whereType<IntroLogoPainter>()
    .single
    .frame;

void main() {
  late int probeInits;

  /// Builds the app and runs the two frames after which the clock starts.
  Future<void> pumpGate(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTunerTheme(),
        home: IntroGate(child: _Probe(() => probeInits++)),
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  setUp(() => probeInits = 0);

  testWidgets('the storyboard does not advance before the clock starts', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTunerTheme(),
        home: IntroGate(child: _Probe(() => probeInits++)),
      ),
    );
    // A long stall in the first frame must not eat into the intro.
    await tester.binding.delayed(const Duration(seconds: 5));
    await tester.pump();
    expect(find.byKey(const Key('intro-overlay')), findsOneWidget);
    final frame = _paintedFrame(tester);
    expect(frame.overlayOpacity, 1);
    expect(frame.bends, everyElement(0), reason: 'still the splash logo');
  });

  testWidgets('plays over a tuner that is already built, then reveals it', (
    tester,
  ) async {
    await pumpGate(tester);
    expect(find.byKey(const Key('intro-overlay')), findsOneWidget);
    expect(find.byKey(const Key('tuner')), findsOneWidget);
    expect(probeInits, 1);

    await tester.pump(const Duration(milliseconds: 1600));
    expect(_paintedFrame(tester).lift, 1);
    expect(find.text('TINLA'), findsOneWidget);

    await tester.pump(introDuration);
    await tester.pump();
    expect(find.byKey(const Key('intro-overlay')), findsNothing);
    expect(find.byKey(const Key('tuner')), findsOneWidget);
    expect(probeInits, 1, reason: 'the tuner is not rebuilt from scratch');
  });

  testWidgets('a tap skips the intro at once', (tester) async {
    await pumpGate(tester);
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(find.byKey(const Key('intro-overlay')));
    await tester.pump();

    expect(find.byKey(const Key('intro-overlay')), findsNothing);
    expect(probeInits, 1);
  });

  testWidgets('does not play when the system removes animations', (
    tester,
  ) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);

    await pumpGate(tester);

    expect(find.byKey(const Key('intro-overlay')), findsNothing);
    expect(find.byKey(const Key('tuner')), findsOneWidget);
  });
}
