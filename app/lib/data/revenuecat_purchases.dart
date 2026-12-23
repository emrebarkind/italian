import 'package:flutter/services.dart';
import 'package:purchases_flutter/purchases_flutter.dart' as rc;

import '../domain/billing/trip_pass_window.dart';
import '../domain/time/local_date.dart';
import 'purchases.dart';

class RevenueCatPurchases implements Purchases {
  RevenueCatPurchases(this.key, this.serverExpiry);
  final String key;
  final Future<DateTime?> Function() serverExpiry;
  DateTime? _tripDate;
  @override
  void setTripDate(DateTime? date) => _tripDate = date;

  @override
  Future<void> identify(String uid) =>
      rc.Purchases.configure(rc.PurchasesConfiguration(key)..appUserID = uid);

  @override
  Future<Set<Entitlement>> active() async {
    final entitlements =
        (await rc.Purchases.getCustomerInfo()).entitlements.active;
    final pass = entitlements['trip_pass'];
    final result = <Entitlement>{
      if (entitlements.containsKey('premium')) Entitlement.premium,
    };
    if (pass != null) {
      final until =
          await serverExpiry() ??
          tripPassUntil(DateTime.parse(pass.originalPurchaseDate), _tripDate);
      if (until.isAfter(DateTime.now())) result.add(Entitlement.tripPass);
    }
    return result;
  }

  @override
  Future<bool> restore() async {
    await rc.Purchases.restorePurchases();
    return (await active()).isNotEmpty;
  }

  @override
  Future<Checkout> buy(String productId) async {
    final pass = productId == 'gatto_trip_pass';
    if (!pass && productId != 'gatto_annual') return Checkout.failed;
    try {
      final products = await rc.Purchases.getProducts(
        [productId],
        productCategory: pass
            ? rc.ProductCategory.nonSubscription
            : rc.ProductCategory.subscription,
      );
      if (products.isEmpty) return Checkout.failed;
      if (pass && _tripDate != null) {
        await rc.Purchases.setAttributes({
          'trip_date': dateOnlyString(_tripDate!),
        });
      }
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
