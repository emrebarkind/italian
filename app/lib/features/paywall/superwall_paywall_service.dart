import 'dart:async';

import 'package:superwallkit_flutter/superwallkit_flutter.dart' as sw;

import '../../data/analytics.dart';
import '../../data/purchases.dart';
import 'paywall_service.dart';

class SuperwallPaywallService extends sw.PurchaseController
    implements PaywallService {
  SuperwallPaywallService(this.purchases, this.analytics);
  final Purchases purchases;
  final Analytics analytics;

  Future<void> configure(String key, String uid) async {
    final ready = Completer<void>();
    sw.Superwall.configure(
      key,
      purchaseController: this,
      completion: () => ready.complete(),
    );
    await ready.future;
    await sw.Superwall.shared.identify(uid);
  }

  Future<void> _sync() async {
    final active = await purchases.active();
    await sw.Superwall.shared.setSubscriptionStatus(
      active.isEmpty
          ? sw.SubscriptionStatusInactive()
          : sw.SubscriptionStatusActive(
              entitlements: {
                for (final item in active)
                  sw.Entitlement(
                    id: item == Entitlement.tripPass ? 'trip_pass' : 'premium',
                  ),
              },
            ),
    );
  }

  @override
  Future<sw.PurchaseResult> purchaseFromAppStore(String productId) async {
    switch (await purchases.buy(productId)) {
      case Checkout.purchased:
        analytics.purchase(productId);
        try {
          await _sync();
        } catch (_) {}
        return sw.PurchaseResult.purchased;
      case Checkout.pending:
        return sw.PurchaseResult.pending;
      case Checkout.cancelled:
        return sw.PurchaseResult.cancelled;
      case Checkout.failed:
        return sw.PurchaseResult.failed('Purchase failed. Try again.');
    }
  }

  @override
  Future<sw.PurchaseResult> purchaseFromGooglePlay(
    String productId,
    String? basePlanId,
    String? offerId,
  ) async => sw.PurchaseResult.failed('iOS only');

  @override
  Future<sw.RestorationResult> restorePurchases() async {
    try {
      final restored = await purchases.restore();
      await _sync();
      return restored
          ? sw.RestorationResult.restored
          : sw.RestorationResult.failed('No active purchases found.');
    } catch (_) {
      return sw.RestorationResult.failed('Could not restore purchases.');
    }
  }

  @override
  Future<PaywallOutcome> present(
    String placement,
    Map<String, Object> attributes,
  ) async {
    final done = Completer<PaywallOutcome>();
    void finish(PaywallOutcome outcome) {
      if (!done.isCompleted) done.complete(outcome);
    }

    Timer? watchdog;
    final handler = sw.PaywallPresentationHandler()
      ..onPresent((info) {
        watchdog?.cancel();
        analytics.paywallShown(placement);
      })
      ..onSkip((reason) => finish(PaywallOutcome.skipped))
      ..onError((error) => finish(PaywallOutcome.skipped))
      ..onDismiss(
        (info, result) => finish(switch (result) {
          sw.PurchasedPaywallResult() => PaywallOutcome.purchased,
          sw.RestoredPaywallResult() => PaywallOutcome.restored,
          sw.DeclinedPaywallResult() => PaywallOutcome.declined,
        }),
      );
    try {
      await _sync().timeout(const Duration(seconds: 5));
      watchdog = Timer(
        const Duration(seconds: 8),
        () => finish(PaywallOutcome.skipped),
      );
      unawaited(
        sw.Superwall.shared
            .registerPlacement(placement, params: attributes, handler: handler)
            .catchError((Object error) => finish(PaywallOutcome.skipped)),
      );
    } catch (_) {
      finish(PaywallOutcome.skipped);
    }
    final outcome = await done.future;
    watchdog?.cancel();
    analytics.paywallResult(placement, outcome.name);
    return outcome;
  }

  @override
  Future<void> setUserAttributes(Map<String, Object> attributes) async {
    try {
      await sw.Superwall.shared
          .setUserAttributes(attributes)
          .timeout(const Duration(seconds: 3));
    } catch (_) {
      // Attributes only tune the paywall; never block onboarding on them.
    }
  }
}
