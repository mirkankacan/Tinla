import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tinla/data/config.dart';
import 'package:tinla/data/datasources/entitlement_cache.dart';
import 'package:tinla/data/datasources/purchase_gateway.dart';
import 'package:tinla/data/repositories/play_entitlement_repository.dart';
import 'package:tinla/domain/entities/entitlement.dart';

/// A store the test drives: [emit] plays a purchase update.
class _FakeGateway implements PurchaseGateway {
  final _events = StreamController<List<PurchaseEvent>>.broadcast();
  bool launches = true;
  String? price = '₺49,99';
  int buyCalls = 0;
  int restoreCalls = 0;
  final completed = <PurchaseEvent>[];

  void emit(PurchaseEventStatus status, {String productId = proProductId}) =>
      _events.add([
        PurchaseEvent(
          productId: productId,
          status: status,
          needsCompletion: status != PurchaseEventStatus.pending,
        ),
      ]);

  @override
  Stream<List<PurchaseEvent>> get events => _events.stream;

  @override
  Future<bool> buy(String productId) async {
    buyCalls++;
    return launches;
  }

  @override
  Future<void> restore() async => restoreCalls++;

  @override
  Future<String?> priceOf(String productId) async => price;

  @override
  Future<void> complete(PurchaseEvent event) async => completed.add(event);
}

void main() {
  late _FakeGateway gateway;

  Future<PlayEntitlementRepository> start({bool cachedPro = false}) async {
    SharedPreferences.setMockInitialValues({
      if (cachedPro) 'entitlement_pro': true,
    });
    final repository = PlayEntitlementRepository(gateway, EntitlementCache());
    addTearDown(repository.dispose);
    return repository;
  }

  Future<List<Entitlement>> collect(
    PlayEntitlementRepository repository,
  ) async {
    final seen = <Entitlement>[];
    final subscription = repository.watch().listen(seen.add);
    addTearDown(subscription.cancel);
    await pumpEventQueue();
    return seen;
  }

  setUp(() => gateway = _FakeGateway());

  test('a fresh install starts free and restores purchases once', () async {
    final seen = await collect(await start());
    expect(seen, [Entitlement.free]);
    expect(gateway.restoreCalls, 1);
  });

  test('offline start with a cached purchase is pro at once', () async {
    final seen = await collect(await start(cachedPro: true));
    expect(seen.first, Entitlement.pro);
  });

  for (final status in [
    PurchaseEventStatus.purchased,
    PurchaseEventStatus.restored,
  ]) {
    test('$status grants pro, caches it and completes the purchase', () async {
      final repository = await start();
      final seen = await collect(repository);

      gateway.emit(status);
      await pumpEventQueue();

      expect(seen, [Entitlement.free, Entitlement.pro]);
      expect(await EntitlementCache().readPro(), isTrue);
      expect(gateway.completed, hasLength(1));
    });
  }

  for (final status in [
    PurchaseEventStatus.pending,
    PurchaseEventStatus.error,
    PurchaseEventStatus.canceled,
  ]) {
    test('$status keeps the user free', () async {
      final repository = await start();
      final seen = await collect(repository);

      gateway.emit(status);
      await pumpEventQueue();

      expect(seen, [Entitlement.free]);
      expect(await EntitlementCache().readPro(), isFalse);
    });
  }

  test('an unknown product is ignored', () async {
    final repository = await start();
    final seen = await collect(repository);

    gateway.emit(PurchaseEventStatus.purchased, productId: 'other');
    await pumpEventQueue();

    expect(seen, [Entitlement.free]);
    expect(gateway.completed, isEmpty);
  });

  group('purchasePro', () {
    final cases = {
      PurchaseEventStatus.purchased: PurchaseOutcome.success,
      PurchaseEventStatus.restored: PurchaseOutcome.success,
      PurchaseEventStatus.pending: PurchaseOutcome.pending,
      PurchaseEventStatus.error: PurchaseOutcome.failed,
      PurchaseEventStatus.canceled: PurchaseOutcome.cancelled,
    };
    cases.forEach((status, outcome) {
      test('$status ends as $outcome', () async {
        final repository = await start();
        await collect(repository);

        final result = repository.purchasePro();
        await pumpEventQueue();
        gateway.emit(status);

        expect(await result, outcome);
        expect(gateway.buyCalls, 1);
      });
    });

    test('a store that cannot start the purchase fails at once', () async {
      gateway.launches = false;
      final repository = await start();
      expect(await repository.purchasePro(), PurchaseOutcome.failed);
    });
  });

  test('the price comes from the store', () async {
    final repository = await start();
    await collect(repository);
    expect(repository.proPrice, '₺49,99');
  });

  test('restore asks the store again', () async {
    final repository = await start();
    await collect(repository);
    await repository.restore();
    expect(gateway.restoreCalls, 2);
  });
}
