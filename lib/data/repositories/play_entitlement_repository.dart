import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../domain/entities/entitlement.dart';
import '../../domain/repositories/entitlement_repository.dart';
import '../config.dart';
import '../datasources/entitlement_cache.dart';
import '../datasources/purchase_gateway.dart';

/// Pro entitlement from Google Play, cached for offline starts.
///
/// shortcut: a refunded purchase stays Pro on this device, because the cache
/// only grants; revoke on a missing restore once refunds show up in Play Console.
class PlayEntitlementRepository implements EntitlementRepository {
  /// Listens to [_gateway] at once, so no purchase update is missed.
  PlayEntitlementRepository(this._gateway, this._cache) {
    _subscription = _gateway.events.listen(_onEvents);
    _ready = _cache.readPro().then((pro) {
      if (pro) _current = Entitlement.pro;
    }, onError: _report);
    unawaited(_ready.then((_) => _gateway.restore()).catchError(_report));
    unawaited(
      _gateway
          .priceOf(proProductId)
          .then((price) => _price = price)
          .catchError(_report),
    );
  }

  final PurchaseGateway _gateway;
  final EntitlementCache _cache;
  late final StreamSubscription<List<PurchaseEvent>> _subscription;
  late final Future<void> _ready;
  final _changes = StreamController<Entitlement>.broadcast();
  final _outcomes = StreamController<PurchaseOutcome>.broadcast();
  Entitlement _current = Entitlement.free;
  String? _price;

  @override
  Stream<Entitlement> watch() {
    final controller = StreamController<Entitlement>();
    StreamSubscription<Entitlement>? changes;
    controller
      ..onListen = () {
        // Subscribe before the first value, so a change cannot fall between.
        changes = _changes.stream.listen(controller.add);
        _ready.then((_) {
          if (!controller.isClosed) controller.add(_current);
        });
      }
      ..onCancel = () => changes?.cancel();
    return controller.stream.distinct();
  }

  @override
  Future<PurchaseOutcome> purchasePro() async {
    // Listen before buying: the store may answer before buy() returns.
    final outcome = _outcomes.stream.first..ignore();
    if (!await _gateway.buy(proProductId)) return PurchaseOutcome.failed;
    return outcome;
  }

  @override
  Future<void> restore() => _gateway.restore();

  @override
  String? get proPrice => _price;

  Future<void> _onEvents(List<PurchaseEvent> events) async {
    for (final event in events) {
      if (event.productId != proProductId) continue;
      final outcome = switch (event.status) {
        PurchaseEventStatus.purchased ||
        PurchaseEventStatus.restored => PurchaseOutcome.success,
        PurchaseEventStatus.pending => PurchaseOutcome.pending,
        PurchaseEventStatus.error => PurchaseOutcome.failed,
        PurchaseEventStatus.canceled => PurchaseOutcome.cancelled,
      };
      if (outcome == PurchaseOutcome.success) await _grantPro();
      if (event.needsCompletion) await _gateway.complete(event);
      _outcomes.add(outcome);
    }
  }

  Future<void> _grantPro() async {
    if (_current != Entitlement.pro) {
      _current = Entitlement.pro;
      _changes.add(Entitlement.pro);
    }
    await _cache.writePro();
  }

  static void _report(Object error, StackTrace stack) =>
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: 'tinla billing',
        ),
      );

  /// Stops listening to the store.
  Future<void> dispose() async {
    await _subscription.cancel();
    await _changes.close();
    await _outcomes.close();
  }
}
