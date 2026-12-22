import 'package:meta/meta.dart';

import '../progress/streak.dart';

/// Onboarding answers plus streak, stored at `users/{uid}`.
@immutable
class UserProfile {
  const UserProfile({
    required this.name,
    required this.reason,
    required this.interests,
    required this.measuredLevel,
    required this.dailyMinutes,
    required this.reminderTime,
    required this.timezone,
    required this.streak,
  });

  final String name;
  final String reason;
  final List<String> interests;

  /// CEFR level as a plain string until the onboarding domain exists.
  final String measuredLevel;
  final int dailyMinutes;

  /// Local reminder time, "HH:mm".
  final String reminderTime;

  /// IANA timezone name, e.g. "Europe/Istanbul".
  final String timezone;
  final StreakState streak;

  UserProfile copyWith({
    String? reminderTime,
    String? timezone,
    StreakState? streak,
  }) => UserProfile(
    name: name,
    reason: reason,
    interests: interests,
    measuredLevel: measuredLevel,
    dailyMinutes: dailyMinutes,
    reminderTime: reminderTime ?? this.reminderTime,
    timezone: timezone ?? this.timezone,
    streak: streak ?? this.streak,
  );

  @override
  bool operator ==(Object other) =>
      other is UserProfile &&
      other.name == name &&
      other.reason == reason &&
      _listEq(other.interests, interests) &&
      other.measuredLevel == measuredLevel &&
      other.dailyMinutes == dailyMinutes &&
      other.reminderTime == reminderTime &&
      other.timezone == timezone &&
      other.streak == streak;

  @override
  int get hashCode => Object.hash(
    name,
    reason,
    Object.hashAll(interests),
    measuredLevel,
    dailyMinutes,
    reminderTime,
    timezone,
    streak,
  );

  static bool _listEq(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}

/// Where a vocabulary card came from.
enum CardSource { game, story, chat }
