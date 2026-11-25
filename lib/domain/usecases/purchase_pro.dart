import '../entities/entitlement.dart';
import '../repositories/entitlement_repository.dart';

/// Starts the Pro purchase.
class PurchasePro {
  PurchasePro(this._repository);

  final EntitlementRepository _repository;

  /// How the purchase ended.
  Future<PurchaseOutcome> call() => _repository.purchasePro();
}
