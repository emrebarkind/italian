import '../../domain/user/user_profile.dart';

/// Superwall attributes for a learner. Only learning facts; the annual
/// subscription is the one plan we sell.
Map<String, Object> paywallAttributes(UserProfile profile) => {
  'level': profile.measuredLevel.toUpperCase(),
  'goal': profile.goal.id,
  'daily_minutes': profile.dailyMinutes,
  'self_level': profile.selfLevel ?? 'unknown',
  'highlighted_plan': 'annual',
};
