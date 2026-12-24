import 'package:meta/meta.dart';

import '../progress/streak.dart';
import 'learning_goal.dart';

/// Onboarding answers plus streak, stored at `users/{uid}`.
@immutable
class UserProfile {
  const UserProfile({
    required this.name,
    required this.interests,
    required this.measuredLevel,
    required this.dailyMinutes,
    required this.reminderTime,
    required this.timezone,
    required this.streak,
    this.goal = LearningGoal.personalGrowth,
    this.onboardingRoleplayDone = false,
    this.selfLevel,
    this.reviewPromptAnswer,
    this.highlightedPlan,
    this.onboardingCompletedAt,
  });

  final String name;
  final List<String> interests;

  /// CEFR level as a plain string until the onboarding domain exists.
  final String measuredLevel;
  final int dailyMinutes;

  /// Local reminder time, "HH:mm".
  final String reminderTime;

  /// IANA timezone name, e.g. "Europe/Istanbul".
  final String timezone;
  final StreakState streak;

  /// Why the learner studies Italian.
  final LearningGoal goal;

  /// The onboarding café roleplay was played to the end (or timed out).
  final bool onboardingRoleplayDone;

  /// `beginner`, `few_words` or `rusty`, as the learner described themselves.
  final String? selfLevel;

  /// `yes` or `not_yet` from the in-app review pre-prompt.
  final String? reviewPromptAnswer;

  /// The plan the onboarding paywall highlighted (`annual`).
  final String? highlightedPlan;

  /// When onboarding was saved (UTC).
  final DateTime? onboardingCompletedAt;

  UserProfile copyWith({
    String? measuredLevel,
    String? reminderTime,
    LearningGoal? goal,
    String? timezone,
    StreakState? streak,
    bool? onboardingRoleplayDone,
    String? selfLevel,
    String? reviewPromptAnswer,
    String? highlightedPlan,
    DateTime? onboardingCompletedAt,
  }) => UserProfile(
    name: name,
    interests: interests,
    measuredLevel: measuredLevel ?? this.measuredLevel,
    dailyMinutes: dailyMinutes,
    reminderTime: reminderTime ?? this.reminderTime,
    timezone: timezone ?? this.timezone,
    streak: streak ?? this.streak,
    goal: goal ?? this.goal,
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
      other.goal == goal &&
      _listEq(other.interests, interests) &&
      other.measuredLevel == measuredLevel &&
      other.dailyMinutes == dailyMinutes &&
      other.reminderTime == reminderTime &&
      other.timezone == timezone &&
      other.streak == streak &&
      other.onboardingRoleplayDone == onboardingRoleplayDone &&
      other.selfLevel == selfLevel &&
      other.reviewPromptAnswer == reviewPromptAnswer &&
      other.highlightedPlan == highlightedPlan &&
      other.onboardingCompletedAt == onboardingCompletedAt;

  @override
  int get hashCode => Object.hash(
    name,
    goal,
    Object.hashAll(interests),
    measuredLevel,
    dailyMinutes,
    reminderTime,
    timezone,
    streak,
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
enum CardSource { game, story, chat, writing }

/// A word card (front: the Italian word) or a pattern card made from a
/// chat mistake (front: the better sentence, back: what the learner said).
enum CardKind { word, pattern }
