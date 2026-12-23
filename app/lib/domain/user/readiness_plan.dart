import 'package:meta/meta.dart';

import 'trip_countdown.dart';
import 'user_profile.dart';

/// What the post-win screen promises: a one-line plan and what it focuses on.
@immutable
class ReadinessPlan {
  const ReadinessPlan({required this.headline, required this.focus});
  final String headline;
  final String focus;
}

const _fearFocus = <String, String>{
  'freeze_ordering': 'Focus: ordering food and drinks without freezing.',
  'fast_replies': 'Focus: catching fast replies, one phrase at a time.',
  'being_rude': 'Focus: polite phrases that always sound friendly.',
  'emergencies': 'Focus: asking for help when something goes wrong.',
};

ReadinessPlan buildReadinessPlan({
  required LearningPath path,
  required List<String> cities,
  required int? daysUntilTrip,
  required int dailyMinutes,
  required String? biggestFear,
}) {
  final pace = '$dailyMinutes min/day';
  if (path == LearningPath.general) {
    return ReadinessPlan(
      headline: 'Your Italian plan · $pace',
      focus:
          _fearFocus[biggestFear] ??
          'Focus: everyday phrases you can use right away.',
    );
  }
  final where = tripCitiesLabel(cities);
  final days = daysUntilTrip;
  final headline = days != null && days > 0
      ? 'Your $where readiness plan: $days ${days == 1 ? 'day' : 'days'} · $pace'
      : 'Your $where readiness plan · $pace';
  return ReadinessPlan(
    headline: headline,
    focus: _fearFocus[biggestFear] ?? 'Focus: everyday phrases for your trip.',
  );
}

/// The one plan the paywall highlights: Trip Pass for travellers, annual
/// otherwise.
String highlightedPlanFor(LearningPath path) =>
    path == LearningPath.trip ? 'trip_pass' : 'annual';
