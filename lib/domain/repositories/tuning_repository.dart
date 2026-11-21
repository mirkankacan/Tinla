/// Persistence of the selected tuning id.
abstract interface class TuningRepository {
  /// The stored tuning id, or null when none was saved.
  Future<String?> readTuningId();

  /// Stores [id] as the selected tuning.
  Future<void> writeTuningId(String id);
}
