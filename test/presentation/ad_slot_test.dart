import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tinla/domain/entities/entitlement.dart';
import 'package:tinla/presentation/ad_slot.dart';

const _bannerKey = Key('banner');

Future<void> _pump(WidgetTester tester, Entitlement? entitlement) =>
    tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Column(
          children: [
            AdSlot(
              entitlement: entitlement,
              builder: (_) => const SizedBox(key: _bannerKey, height: 50),
            ),
          ],
        ),
      ),
    );

void main() {
  testWidgets('a free user sees the banner', (tester) async {
    await _pump(tester, Entitlement.free);
    expect(find.byKey(_bannerKey), findsOneWidget);
    expect(tester.getSize(find.byType(AdSlot)).height, 50);
  });

  for (final entitlement in [null, Entitlement.pro]) {
    testWidgets('$entitlement shows no banner and takes no height', (
      tester,
    ) async {
      await _pump(tester, entitlement);
      expect(find.byKey(_bannerKey), findsNothing);
      expect(tester.getSize(find.byType(AdSlot)).height, 0);
    });
  }
}
