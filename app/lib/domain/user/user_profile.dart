import 'package:meta/meta.dart';

import '../progress/streak.dart';

/// Why the learner is here: an upcoming trip to Italy, or Italian in general.
enum LearningPath { trip, general }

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
    this.path = LearningPath.general,
    this.tripCities = const [],
    this.tripDate,
    this.biggestFear,
    this.onboardingRoleplayDone = false,
    this.selfLevel,
    this.reviewPromptAnswer,
    this.highlightedPlan,
    this.onboardingCompletedAt,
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

  final LearningPath path;

  /// Trip city ids (`rome`, `florence`, `venice`, `amalfi`); empty on the
  /// general path.
  final List<String> tripCities;

  /// Local calendar date of the trip; null when it is not booked yet.
  final DateTime? tripDate;

  /// `freeze_ordering`, `fast_replies`, `being_rude` or `emergencies`.
  final String? biggestFear;

  /// The onboarding café roleplay was played to the end (or timed out).
  final bool onboardingRoleplayDone;

  /// `beginner`, `few_words` or `rusty`, as the learner described themselves.
  final String? selfLevel;

  /// `yes` or `not_yet` from the in-app review pre-prompt.
  final String? reviewPromptAnswer;

  /// The plan the onboarding paywall highlighted (`trip_pass` or `annual`).
  final String? highlightedPlan;

  /// When onboarding was saved (UTC).
  final DateTime? onboardingCompletedAt;

  UserProfile copyWith({
    String? reminderTime,
    String? timezone,
    StreakState? streak,
    DateTime? tripDate,
    bool clearTripDate = false,
    bool? onboardingRoleplayDone,
    String? selfLevel,
    String? reviewPromptAnswer,
    String? highlightedPlan,
    DateTime? onboardingCompletedAt,
  }) => UserProfile(
    name: name,
    reason: reason,
    interests: interests,
    measuredLevel: measuredLevel,
    dailyMinutes: dailyMinutes,
    reminderTime: reminderTime ?? this.reminderTime,
    timezone: timezone ?? this.timezone,
    streak: streak ?? this.streak,
    path: path,
    tripCities: tripCities,
    tripDate: clearTripDate ? null : (tripDate ?? this.tripDate),
    biggestFear: biggestFear,
    onboardingRoleplayDone:
        onboardingRoleplayDone ?? this.onboardingRoleplayDone,
    selfLevel: selfLevel ?? this.selfLevel,
    reviewPromptAnswer: reviewPromptAnswer ?? this.reviewPromptAnswer,
    highlightedPlan: highlightedPlan ?? this.highlightedPlan,
    onboardingCompletedAt: onboardingCompletedAt ?? this.onboardingCompletedAt,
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
      other.streak == streak &&
      other.path == path &&
      _listEq(other.tripCities, tripCities) &&
      other.tripDate == tripDate &&
      other.biggestFear == biggestFear &&
      other.onboardingRoleplayDone == onboardingRoleplayDone &&
      other.selfLevel == selfLevel &&
      other.reviewPromptAnswer == reviewPromptAnswer &&
      other.highlightedPlan == highlightedPlan &&
      other.onboardingCompletedAt == onboardingCompletedAt;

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
    path,
    Object.hashAll(tripCities),
    tripDate,
    biggestFear,
    onboardingRoleplayDone,
    selfLevel,
    reviewPromptAnswer,
    highlightedPlan,
    onboardingCompletedAt,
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
