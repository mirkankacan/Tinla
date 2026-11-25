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

  @override
  Future<PurchaseOutcome> purchasePro() async => PurchaseOutcome.success;

  @override
  Future<void> restore() async {}

  @override
  String? get proPrice => null;
}
