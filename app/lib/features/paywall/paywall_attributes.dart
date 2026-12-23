import '../../domain/user/trip_countdown.dart';
import '../../domain/user/user_profile.dart';

Map<String, Object> paywallAttributes(UserProfile profile, DateTime now) => {
  'learning_path': profile.path.name,
  'trip_cities': profile.tripCities.join(','),
  'days_until_trip': daysUntilTrip(profile.tripDate, now) ?? -1,
  'biggest_fear': profile.biggestFear ?? 'none',
  'level': profile.measuredLevel.toUpperCase(),
  'daily_minutes': profile.dailyMinutes,
};
