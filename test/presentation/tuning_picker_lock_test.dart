import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tinla/domain/entities/entitlement.dart';
import 'package:tinla/domain/entities/tuning.dart';
import 'package:tinla/domain/tunings.dart';
import 'package:tinla/presentation/paywall_sheet.dart';
import 'package:tinla/presentation/providers.dart';
import 'package:tinla/presentation/theme.dart';
import 'package:tinla/presentation/tuner_notifier.dart';
import 'package:tinla/presentation/tuner_screen.dart';
import 'package:tinla/presentation/tuner_state.dart';
import 'package:tinla/presentation/tuning_picker.dart';

import '../support/fake_entitlement.dart';
import '../support/fake_tuner_notifier.dart';

Future<void> _pumpPicker(WidgetTester tester, Entitlement entitlement) =>
    tester.pumpWidget(
      MaterialApp(
        theme: buildTunerTheme(),
        home: Scaffold(
          body: TuningPicker(
            instrument: Instrument.guitar,
            currentTuningId: standardTuning.id,
            entitlement: entitlement,
            onSelect: (_) {},
          ),
        ),
      ),
    );

void main() {
  setUpAll(loadTunerFont);

  testWidgets('a free user sees locks on Pro tunings only', (tester) async {
    await _pumpPicker(tester, Entitlement.free);
    expect(find.byKey(const Key('tuning-locked-open-g')), findsOneWidget);
    expect(find.byKey(const Key('tuning-locked-dadgad')), findsOneWidget);
    expect(find.byKey(const Key('tuning-locked-drop-d')), findsNothing);
    expect(find.byKey(const Key('tuning-locked-standard')), findsNothing);
  });

  testWidgets('a Pro user sees no locks', (tester) async {
    await _pumpPicker(tester, Entitlement.pro);
    expect(
      find.byWidgetPredicate(
        (widget) => '${widget.key}'.contains('tuning-locked-'),
      ),
      findsNothing,
    );
  });

  testWidgets('a locked tuning opens the paywall and changes nothing', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final notifier = FakeTunerNotifier(
      Listening(
        tuning: standardTuning,
        manualStringIndex: null,
        doneIndices: const {},
      ),
    )..selectResult = SelectTuningResult.locked;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          noAdBanner,
          tunerProvider.overrideWith(() => notifier),
          entitlementRepositoryProvider.overrideWithValue(
            FakeEntitlementRepository(),
          ),
        ],
        child: MaterialApp(theme: buildTunerTheme(), home: const TunerScreen()),
      ),
    );
    await tester.pump();

    await tester.tap(find.byKey(const Key('tuning-chip')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('tuning-open-g')));
    await tester.pumpAndSettle();

    expect(find.byType(PaywallSheet), findsOneWidget);
    expect(notifier.calls, contains('selectTuning(open-g)'));
    expect(notifier.state, isA<Listening>());
    expect((notifier.state as Listening).tuning.id, standardTuning.id);
  });
}
