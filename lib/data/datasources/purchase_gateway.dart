import 'package:in_app_purchase/in_app_purchase.dart';

/// The store's view of one purchase update.
enum PurchaseEventStatus { pending, purchased, restored, error, canceled }

/// One purchase update from the store.
class PurchaseEvent {
  /// Creates an event; [handle] is the store's own object, for [PurchaseGateway.complete].
  const PurchaseEvent({
    required this.productId,
    required this.status,
    required this.needsCompletion,
    this.handle,
  });

  final String productId;
  final PurchaseEventStatus status;

  /// The store refunds a purchase that is not completed (acknowledged).
  final bool needsCompletion;
  final Object? handle;
}

/// The app store, reduced to what the entitlement needs.
abstract interface class PurchaseGateway {
  /// Every purchase update, including restored ones.
  Stream<List<PurchaseEvent>> get events;

  /// Starts the purchase flow; false when the store cannot start it.
  Future<bool> buy(String productId);

  /// Asks the store to replay owned purchases on [events].
  Future<void> restore();

  /// The localized price, or null when the store does not know the product.
  Future<String?> priceOf(String productId);

  /// Acknowledges [event] to the store.
  Future<void> complete(PurchaseEvent event);
}

/// [PurchaseGateway] on Google Play Billing.
class InAppPurchaseGateway implements PurchaseGateway {
  /// Creates the gateway over [store], the plugin singleton by default.
  InAppPurchaseGateway([InAppPurchase? store])
    : _store = store ?? InAppPurchase.instance;

  final InAppPurchase _store;
  final _products = <String, ProductDetails>{};

  @override
  Stream<List<PurchaseEvent>> get events => _store.purchaseStream.map(
    (purchases) => [
      for (final purchase in purchases)
        PurchaseEvent(
          productId: purchase.productID,
          status: switch (purchase.status) {
            PurchaseStatus.pending => PurchaseEventStatus.pending,
            PurchaseStatus.purchased => PurchaseEventStatus.purchased,
            PurchaseStatus.restored => PurchaseEventStatus.restored,
            PurchaseStatus.error => PurchaseEventStatus.error,
            PurchaseStatus.canceled => PurchaseEventStatus.canceled,
          },
          needsCompletion: purchase.pendingCompletePurchase,
          handle: purchase,
        ),
    ],
  );

  Future<ProductDetails?> _product(String productId) async {
    final known = _products[productId];
    if (known != null) return known;
    if (!await _store.isAvailable()) return null;
    final response = await _store.queryProductDetails({productId});
    for (final product in response.productDetails) {
      _products[product.id] = product;
    }
    return _products[productId];
  }

  @override
  Future<bool> buy(String productId) async {
    final product = await _product(productId);
    if (product == null) return false;
    return _store.buyNonConsumable(
      purchaseParam: PurchaseParam(productDetails: product),
    );
  }

  @override
  Future<void> restore() => _store.restorePurchases();

  @override
  Future<String?> priceOf(String productId) async =>
      (await _product(productId))?.price;

  @override
  Future<void> complete(PurchaseEvent event) =>
      _store.completePurchase(event.handle! as PurchaseDetails);
}
