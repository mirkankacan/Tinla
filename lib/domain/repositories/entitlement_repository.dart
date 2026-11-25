import '../entities/entitlement.dart';

/// Pro purchase state and actions.
abstract interface class EntitlementRepository {
  /// The current entitlement first, then every change. Never completes without
  /// emitting: the tuner waits for the first value.
  Stream<Entitlement> watch();

  /// Starts the one-time Pro purchase.
  Future<PurchaseOutcome> purchasePro();

  /// Restores earlier purchases.
  Future<void> restore();

  /// The store's formatted Pro price, or null while unknown.
  String? get proPrice;
}
