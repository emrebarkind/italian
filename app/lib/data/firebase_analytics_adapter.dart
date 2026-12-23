import 'package:firebase_analytics/firebase_analytics.dart';

import 'analytics.dart';

/// Sends events to Firebase Analytics. Only construct it after
/// `Firebase.initializeApp` has succeeded.
class FirebaseAnalyticsAdapter extends Analytics {
  FirebaseAnalyticsAdapter([FirebaseAnalytics? analytics])
    : _analytics = analytics ?? FirebaseAnalytics.instance;

  final FirebaseAnalytics _analytics;

  @override
  Future<void> log(String name, Map<String, Object> params) => _analytics
      .logEvent(name: name, parameters: params.isEmpty ? null : params);

  /// Firebase user properties are strings of at most 36 characters.
  @override
  Future<void> applyUserProperties(Map<String, Object> properties) async {
    for (final e in properties.entries) {
      final value = '${e.value}';
      await _analytics.setUserProperty(
        name: e.key,
        value: value.length > 36 ? value.substring(0, 36) : value,
      );
    }
  }
}
