import '../entities/saz_settings.dart';

/// Persistence of the saz size and shift settings.
abstract interface class SazSettingsRepository {
  /// The stored settings, or defaults when nothing was saved.
  Future<SazSettings> read();

  /// Stores [settings].
  Future<void> write(SazSettings settings);
}
