import 'package:flutter_riverpod/flutter_riverpod.dart';

enum PaywallOutcome { purchased, restored, declined, skipped }

abstract class PaywallService {
  Future<PaywallOutcome> present(
    String placement,
    Map<String, Object> attributes,
  );

  /// Superwall user attributes, for paywall copy and audience rules.
  Future<void> setUserAttributes(Map<String, Object> attributes);
}

class NoopPaywallService implements PaywallService {
  @override
  Future<PaywallOutcome> present(
    String placement,
    Map<String, Object> attributes,
  ) async => PaywallOutcome.skipped;

  @override
  Future<void> setUserAttributes(Map<String, Object> attributes) async {}
}

final paywallServiceProvider = Provider<PaywallService>(
  (ref) => NoopPaywallService(),
);
