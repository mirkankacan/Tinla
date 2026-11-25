import '../entities/entitlement.dart';
import '../repositories/entitlement_repository.dart';

/// Streams the user's entitlement.
class ObserveEntitlement {
  ObserveEntitlement(this._repository);

  final EntitlementRepository _repository;

  /// The current entitlement, then every change.
  Stream<Entitlement> call() => _repository.watch();
}
