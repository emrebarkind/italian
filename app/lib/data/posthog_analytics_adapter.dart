import 'package:posthog_flutter/posthog_flutter.dart';

import 'analytics.dart';

class PosthogAnalyticsAdapter extends Analytics {
  final _client = Posthog();
  Future<void> setup(String key) =>
      _client.setup(PostHogConfig(key)..host = 'https://us.i.posthog.com');
  Future<void> identify(String uid) => _client.identify(userId: uid);
  @override
  Future<void> log(String name, Map<String, Object> params) =>
      _client.capture(eventName: name, properties: params);

  /// PostHog `$set`: updates the current person without re-identifying.
  @override
  Future<void> applyUserProperties(Map<String, Object> properties) =>
      _client.capture(eventName: r'$set', userProperties: properties);
}
