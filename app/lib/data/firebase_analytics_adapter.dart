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
}
