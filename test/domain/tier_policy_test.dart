import 'package:flutter_test/flutter_test.dart';
import 'package:tinla/domain/entities/entitlement.dart';
import 'package:tinla/domain/entities/tuning.dart';
import 'package:tinla/domain/services/tier_policy.dart';
import 'package:tinla/domain/tunings.dart';

Tuning _byId(String id) => allTunings.firstWhere((tuning) => tuning.id == id);

void main() {
  test('free users get the free tunings, pro users everything', () {
    expect(isTuningAvailable(_byId('drop-d'), Entitlement.free), isTrue);
    expect(isTuningAvailable(_byId('open-c'), Entitlement.free), isFalse);
    expect(isTuningAvailable(_byId('open-c'), Entitlement.pro), isTrue);
  });

  test('baglama: Bozuk and Baglama Duzeni are free, Misket is not', () {
    expect(isTuningAvailable(_byId('baglama-bozuk'), Entitlement.free), isTrue);
    expect(
      isTuningAvailable(_byId('baglama-duzeni'), Entitlement.free),
      isTrue,
    );
    expect(
      isTuningAvailable(_byId('baglama-misket'), Entitlement.free),
      isFalse,
    );
  });

  test(
    'resolveAvailable keeps an allowed tuning, else the instrument default',
    () {
      expect(resolveAvailable(_byId('drop-d'), Entitlement.free).id, 'drop-d');
      expect(
        resolveAvailable(_byId('open-c'), Entitlement.free).id,
        'standard',
      );
      expect(resolveAvailable(_byId('open-c'), Entitlement.pro).id, 'open-c');
      expect(
        resolveAvailable(_byId('baglama-misket'), Entitlement.free).id,
        'baglama-bozuk',
      );
    },
  );
}
