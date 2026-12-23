import 'package:flutter_test/flutter_test.dart';
import 'package:viaggio/domain/progress/streak.dart';
import 'package:viaggio/domain/user/user_profile.dart';
import 'package:viaggio/features/paywall/paywall_attributes.dart';

void main() {
  for (final path in LearningPath.values) {
    final profile = UserProfile(
      path: path,
      name: 'Ada',
      reason: '',
      interests: [],
      measuredLevel: 'A1',
      dailyMinutes: 10,
      reminderTime: '08:00',
      timezone: 'UTC',
      streak: const StreakState.initial(),
    );
    test('unbooked $path', () {
      expect(paywallAttributes(profile, DateTime(2027)), {
        'learning_path': path.name,
        'trip_cities': '',
        'days_until_trip': -1,
        'biggest_fear': 'none',
        'level': 'A1',
        'daily_minutes': 10,
      });
    });
  }
}
