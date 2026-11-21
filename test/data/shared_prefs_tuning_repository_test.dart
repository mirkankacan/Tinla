import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tinla/data/repositories/shared_prefs_saz_settings_repository.dart';
import 'package:tinla/data/repositories/shared_prefs_tuning_repository.dart';
import 'package:tinla/domain/entities/saz_settings.dart';
import 'package:tinla/domain/entities/tuning.dart';
import 'package:tinla/domain/tunings.dart';
import 'package:tinla/domain/usecases/load_saved_tuning.dart';
import 'package:tinla/domain/usecases/save_tuning.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('SharedPrefsTuningRepository', () {
    test('reads null when nothing is stored', () async {
      expect(await SharedPrefsTuningRepository().readTuningId(), isNull);
    });

    test('round-trips the id', () async {
      final repository = SharedPrefsTuningRepository();
      await repository.writeTuningId('drop-d');
      expect(await SharedPrefsTuningRepository().readTuningId(), 'drop-d');
    });
  });

  group('SharedPrefsSazSettingsRepository', () {
    test('reads defaults when nothing is stored', () async {
      final settings = await SharedPrefsSazSettingsRepository().read();
      expect(settings.size, SazSize.uzunSap);
      expect(settings.totalOffset, 0);
    });

    test('round-trips size and per-size shifts', () async {
      await SharedPrefsSazSettingsRepository().write(
        const SazSettings(
          size: SazSize.kisaSap,
          userShift: {SazSize.kisaSap: -1, SazSize.uzunSap: 2},
        ),
      );
      final settings = await SharedPrefsSazSettingsRepository().read();
      expect(settings.size, SazSize.kisaSap);
      expect(settings.userShift[SazSize.kisaSap], -1);
      expect(settings.userShift[SazSize.uzunSap], 2);
      expect(settings.totalOffset, 4);
    });

    test('an unknown stored size falls back to uzunSap', () async {
      SharedPreferences.setMockInitialValues({'saz_size': 'divan'});
      final settings = await SharedPrefsSazSettingsRepository().read();
      expect(settings.size, SazSize.uzunSap);
    });
  });

  group('SazSettings', () {
    test('totalOffset is the default offset plus the shift of the size', () {
      expect(
        const SazSettings(
          size: SazSize.kisaSap,
          userShift: {SazSize.uzunSap: 3},
        ).totalOffset,
        5,
      );
    });
  });

  group('LoadSavedTuning and SaveTuning', () {
    test('missing id gives standard', () async {
      final load = LoadSavedTuning(SharedPrefsTuningRepository());
      expect((await load()).id, standardTuning.id);
    });

    test('unknown id gives standard', () async {
      SharedPreferences.setMockInitialValues({'tuning_id': 'nope'});
      final load = LoadSavedTuning(SharedPrefsTuningRepository());
      expect((await load()).id, standardTuning.id);
    });

    test('a saved tuning is restored', () async {
      final repository = SharedPrefsTuningRepository();
      await SaveTuning(repository)(defaultTuningFor(Instrument.baglama));
      expect((await LoadSavedTuning(repository)()).id, 'baglama-bozuk');
    });
  });
}
