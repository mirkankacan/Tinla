import 'package:shared_preferences/shared_preferences.dart';

import '../../domain/entities/saz_settings.dart';
import '../../domain/entities/tuning.dart';
import '../../domain/repositories/saz_settings_repository.dart';

/// [SazSettingsRepository] backed by `shared_preferences`.
class SharedPrefsSazSettingsRepository implements SazSettingsRepository {
  static const String _sizeKey = 'saz_size';
  static const String _shiftKeyPrefix = 'saz_shift_';

  @override
  Future<SazSettings> read() async {
    final preferences = await SharedPreferences.getInstance();
    final storedName = preferences.getString(_sizeKey);
    final size =
        SazSize.values.where((value) => value.name == storedName).firstOrNull ??
        SazSize.uzunSap;
    final shifts = <SazSize, int>{
      for (final value in SazSize.values)
        value: ?preferences.getInt('$_shiftKeyPrefix${value.name}'),
    };
    return SazSettings(size: size, userShift: Map.unmodifiable(shifts));
  }

  @override
  Future<void> write(SazSettings settings) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(_sizeKey, settings.size.name);
    for (final entry in settings.userShift.entries) {
      await preferences.setInt(
        '$_shiftKeyPrefix${entry.key.name}',
        entry.value,
      );
    }
  }
}
