import 'package:flutter/services.dart';
import 'package:purchases_flutter/purchases_flutter.dart' as rc;

import 'purchases.dart';

/// RevenueCat checkout for the one product, the `gatto_annual`
/// subscription, which grants the `premium` entitlement.
class RevenueCatPurchases implements Purchases {
  RevenueCatPurchases(this.key);
  final String key;

  @override
  Future<void> identify(String uid) =>
      rc.Purchases.configure(rc.PurchasesConfiguration(key)..appUserID = uid);

  @override
  Future<Set<Entitlement>> active() async {
    final entitlements =
        (await rc.Purchases.getCustomerInfo()).entitlements.active;
    return {if (entitlements.containsKey('premium')) Entitlement.premium};
  }

  @override
  Future<bool> restore() async {
    await rc.Purchases.restorePurchases();
    return (await active()).isNotEmpty;
  }

  @override
  Future<Checkout> buy(String productId) async {
    if (productId != 'gatto_annual') return Checkout.failed;
    try {
      final products = await rc.Purchases.getProducts([
        productId,
      ], productCategory: rc.ProductCategory.subscription);
      if (products.isEmpty) return Checkout.failed;
      await rc.Purchases.purchase(
        rc.PurchaseParams.storeProduct(products.first),
      );
      return Checkout.purchased;
    } on PlatformException catch (error) {
      return switch (rc.PurchasesErrorHelper.getErrorCode(error)) {
        rc.PurchasesErrorCode.purchaseCancelledError => Checkout.cancelled,
        rc.PurchasesErrorCode.paymentPendingError => Checkout.pending,
        _ => Checkout.failed,
      };
    } catch (_) {
      return Checkout.failed;
    }
  }
}
