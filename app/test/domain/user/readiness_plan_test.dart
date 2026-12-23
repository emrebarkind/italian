import 'package:flutter_test/flutter_test.dart';
import 'package:viaggio/domain/user/readiness_plan.dart';
import 'package:viaggio/domain/user/user_profile.dart';

void main() {
  ReadinessPlan plan({
    LearningPath path = LearningPath.trip,
    List<String> cities = const ['rome'],
    int? days,
    int minutes = 10,
    String? fear,
  }) => buildReadinessPlan(
    path: path,
    cities: cities,
    daysUntilTrip: days,
    dailyMinutes: minutes,
    biggestFear: fear,
  );

  test('trip with a date', () {
    expect(
      plan(days: 12).headline,
      'Your Rome readiness plan: 12 days · 10 min/day',
    );
    expect(
      plan(days: 1).headline,
      'Your Rome readiness plan: 1 day · 10 min/day',
    );
  });

  test('trip without a date, or already started', () {
    expect(plan().headline, 'Your Rome readiness plan · 10 min/day');
    expect(plan(days: 0).headline, 'Your Rome readiness plan · 10 min/day');
    expect(
      plan(cities: const ['rome', 'venice'], minutes: 5).headline,
      'Your Rome & Venice readiness plan · 5 min/day',
    );
  });

  test('general path', () {
    final p = plan(path: LearningPath.general, cities: const [], days: 30);
    expect(p.headline, 'Your Italian plan · 10 min/day');
    expect(p.focus, 'Focus: everyday phrases you can use right away.');
  });

  test('each fear has its own focus', () {
    expect(
      plan(fear: 'freeze_ordering').focus,
      'Focus: ordering food and drinks without freezing.',
    );
    expect(
      plan(fear: 'fast_replies').focus,
      'Focus: catching fast replies, one phrase at a time.',
    );
    expect(
      plan(fear: 'being_rude').focus,
      'Focus: polite phrases that always sound friendly.',
    );
    expect(
      plan(fear: 'emergencies').focus,
      'Focus: asking for help when something goes wrong.',
    );
    expect(plan().focus, 'Focus: everyday phrases for your trip.');
    expect(
      plan(fear: 'unknown').focus,
      'Focus: everyday phrases for your trip.',
    );
  });

  test('highlighted plan per path', () {
    expect(highlightedPlanFor(LearningPath.trip), 'trip_pass');
    expect(highlightedPlanFor(LearningPath.general), 'annual');
  });
}
