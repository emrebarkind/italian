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
        'primary_fear': 'none',
        'self_level': 'unknown',
        'trip_city_primary': 'none',
        'highlighted_plan': path == LearningPath.trip ? 'trip_pass' : 'annual',
      });
    });
  }

  test('trip with a fear, cities and a self-reported level', () {
    final profile = UserProfile(
      path: LearningPath.trip,
      name: 'Ada',
      reason: 'travel',
      interests: const [],
      measuredLevel: 'a0',
      dailyMinutes: 5,
      reminderTime: '08:00',
      timezone: 'UTC',
      streak: const StreakState.initial(),
      tripCities: const ['venice', 'rome'],
      biggestFear: 'fast_replies',
      selfLevel: 'rusty',
    );
    final a = paywallAttributes(profile, DateTime(2027));
    expect(a['primary_fear'], 'fast_replies');
    expect(a['biggest_fear'], 'fast_replies');
    expect(a['self_level'], 'rusty');
    expect(a['trip_city_primary'], 'venice');
    expect(a['highlighted_plan'], 'trip_pass');
  });
}
