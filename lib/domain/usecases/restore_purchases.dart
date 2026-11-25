import '../repositories/entitlement_repository.dart';

/// Restores earlier purchases.
class RestorePurchases {
  RestorePurchases(this._repository);

  final EntitlementRepository _repository;

  /// Asks the store to replay owned purchases.
  Future<void> call() => _repository.restore();
}
