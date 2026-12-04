import 'dart:async';

import 'package:tinla/domain/entities/entitlement.dart';
import 'package:tinla/domain/repositories/entitlement_repository.dart';

/// An entitlement source the test can change; emits the current value first.
class FakeEntitlementRepository implements EntitlementRepository {
  FakeEntitlementRepository([this._current = Entitlement.free]);

  Entitlement _current;
  final _changes = StreamController<Entitlement>.broadcast();

  /// Publishes [next] to every watcher.
  void set(Entitlement next) {
    _current = next;
    _changes.add(next);
  }

  @override
  Stream<Entitlement> watch() async* {
    yield _current;
    yield* _changes.stream;
  }

  /// What the next [purchasePro] returns.
  PurchaseOutcome outcome = PurchaseOutcome.success;

  /// The price the store reports.
  String? price;

  int purchaseCalls = 0;
  int restoreCalls = 0;

  @override
  Future<PurchaseOutcome> purchasePro() async {
    purchaseCalls++;
    return outcome;
  }

  @override
  Future<void> restore() async => restoreCalls++;

  @override
  String? get proPrice => price;
}
