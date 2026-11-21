import '../entities/tuning.dart';
import '../repositories/tuning_repository.dart';

/// Stores the selected tuning.
class SaveTuning {
  SaveTuning(this._repository);

  final TuningRepository _repository;

  /// Persists the id of [tuning].
  Future<void> call(Tuning tuning) => _repository.writeTuningId(tuning.id);
}
