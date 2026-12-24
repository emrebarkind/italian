import 'package:flutter_test/flutter_test.dart';
import 'package:viaggio/domain/progress/streak.dart';
import 'package:viaggio/domain/user/user_profile.dart';
import 'package:viaggio/features/paywall/paywall_attributes.dart';

void main() {
  const base = UserProfile(
    name: 'Ada',
    interests: [],
    measuredLevel: 'a1',
    dailyMinutes: 10,
    reminderTime: '08:00',
    timezone: 'UTC',
    streak: StreakState.initial(),
  );

  test('only learning attributes, annual highlighted', () {
    expect(paywallAttributes(base), {
      'level': 'A1',
      'goal': 'personal_growth',
      'daily_minutes': 10,
      'self_level': 'unknown',
      'highlighted_plan': 'annual',
    });
  });

  test('self-reported level is passed through', () {
    expect(
      paywallAttributes(base.copyWith(selfLevel: 'rusty'))['self_level'],
      'rusty',
    );
  });
}
