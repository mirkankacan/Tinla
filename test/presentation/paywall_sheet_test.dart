import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tinla/domain/entities/entitlement.dart';
import 'package:tinla/domain/tunings.dart';
import 'package:tinla/presentation/paywall_sheet.dart';
import 'package:tinla/presentation/providers.dart';
import 'package:tinla/presentation/theme.dart';
import 'package:tinla/presentation/tuner_state.dart';

import '../support/fake_entitlement.dart';
import '../support/fake_tuner_notifier.dart';

Listening _listening(Entitlement entitlement) => Listening(
  tuning: standardTuning,
  manualStringIndex: null,
  doneIndices: const {},
  entitlement: entitlement,
);

Future<({FakeEntitlementRepository store, FakeTunerNotifier notifier})> _open(
  WidgetTester tester,
) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final store = FakeEntitlementRepository()..price = '₺49,99';
  final notifier = FakeTunerNotifier(_listening(Entitlement.free));
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        tunerProvider.overrideWith(() => notifier),
        entitlementRepositoryProvider.overrideWithValue(store),
      ],
      child: MaterialApp(
        theme: buildTunerTheme(),
        home: Scaffold(
          body: Builder(
            builder: (context) => GestureDetector(
              key: const Key('open'),
              behavior: HitTestBehavior.opaque,
              onTap: () => PaywallSheet.show(context),
              child: const SizedBox.expand(),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('open')));
  await tester.pumpAndSettle();
  return (store: store, notifier: notifier);
}

void main() {
  setUpAll(loadTunerFont);

  testWidgets('shows the store price and what Pro gives', (tester) async {
    await _open(tester);
    expect(find.textContaining('₺49,99'), findsOneWidget);
    expect(find.byKey(const Key('paywall-benefits')), findsOneWidget);
  });

  testWidgets('buying calls the store; success closes the sheet', (
    tester,
  ) async {
    final (:store, notifier: _) = await _open(tester);
    await tester.tap(find.byKey(const Key('paywall-buy')));
    await tester.pumpAndSettle();
    expect(store.purchaseCalls, 1);
    expect(find.byType(PaywallSheet), findsNothing);
    expect(find.byKey(const Key('open')), findsOneWidget);
  });

  testWidgets('a pending purchase explains the wait and stays open', (
    tester,
  ) async {
    final (:store, notifier: _) = await _open(tester);
    store.outcome = PurchaseOutcome.pending;
    await tester.tap(find.byKey(const Key('paywall-buy')));
    await tester.pumpAndSettle();
    expect(find.byType(PaywallSheet), findsOneWidget);
    expect(find.byKey(const Key('paywall-message')), findsOneWidget);
  });

  testWidgets('a failed purchase shows a message', (tester) async {
    final (:store, notifier: _) = await _open(tester);
    store.outcome = PurchaseOutcome.failed;
    await tester.tap(find.byKey(const Key('paywall-buy')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('paywall-message')), findsOneWidget);
  });

  testWidgets('a cancelled purchase stays quiet', (tester) async {
    final (:store, notifier: _) = await _open(tester);
    store.outcome = PurchaseOutcome.cancelled;
    await tester.tap(find.byKey(const Key('paywall-buy')));
    await tester.pumpAndSettle();
    expect(find.byType(PaywallSheet), findsOneWidget);
    expect(find.byKey(const Key('paywall-message')), findsNothing);
  });

  testWidgets('restore asks the store', (tester) async {
    final (:store, notifier: _) = await _open(tester);
    await tester.tap(find.byKey(const Key('paywall-restore')));
    await tester.pumpAndSettle();
    expect(store.restoreCalls, 1);
  });

  testWidgets('becoming Pro closes the sheet once', (tester) async {
    final (store: _, :notifier) = await _open(tester);
    notifier.emit(_listening(Entitlement.pro));
    await tester.pumpAndSettle();
    expect(find.byType(PaywallSheet), findsNothing);
    expect(find.byKey(const Key('open')), findsOneWidget);
  });
}
