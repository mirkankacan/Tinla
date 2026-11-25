import '../../domain/entities/entitlement.dart';
import '../../domain/repositories/entitlement_repository.dart';

/// Everyone is free until the Play Billing adapter replaces this (Task 10).
class FreeEntitlementRepository implements EntitlementRepository {
  @override
  Stream<Entitlement> watch() => Stream.value(Entitlement.free);

  @override
  Future<PurchaseOutcome> purchasePro() async => PurchaseOutcome.failed;

  @override
  Future<void> restore() async {}

  @override
  String? get proPrice => null;
}
