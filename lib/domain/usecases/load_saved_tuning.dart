import '../entities/tuning.dart';
import '../repositories/tuning_repository.dart';
import '../tunings.dart';

/// Restores the stored tuning.
class LoadSavedTuning {
  LoadSavedTuning(this._repository);

  final TuningRepository _repository;

  /// The stored tuning; a missing or unknown id gives [standardTuning].
  Future<Tuning> call() async {
    final id = await _repository.readTuningId();
    return allTunings.where((tuning) => tuning.id == id).firstOrNull ??
        standardTuning;
  }
}
