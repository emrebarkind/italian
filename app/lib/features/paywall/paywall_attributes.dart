import '../../domain/user/readiness_plan.dart';
import '../../domain/user/trip_countdown.dart';
import '../../domain/user/user_profile.dart';

Map<String, Object> paywallAttributes(UserProfile profile, DateTime now) => {
  'learning_path': profile.path.name,
  'trip_cities': profile.tripCities.join(','),
  'days_until_trip': daysUntilTrip(profile.tripDate, now) ?? -1,
  'biggest_fear': profile.biggestFear ?? 'none',
  'level': profile.measuredLevel.toUpperCase(),
  'daily_minutes': profile.dailyMinutes,
  'primary_fear': profile.biggestFear ?? 'none',
  'self_level': profile.selfLevel ?? 'unknown',
  'trip_city_primary': profile.tripCities.firstOrNull ?? 'none',
  'highlighted_plan': highlightedPlanFor(profile.path),
};
