import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:viaggio/data/analytics.dart';
import 'package:viaggio/domain/progress/daily_flow.dart';

import '../support/recording_analytics.dart';

void main() {
  test('fan out isolates a broken destination', () async {
    final sink = RecordingAnalytics();
    await FanOutAnalytics([_Broken(), sink])
        .log('purchase', {'product_id': 'gatto_annual'});
    expect(sink.named('purchase'), hasLength(1));
  });
  test('onboarding funnel helpers', () {
    final a = RecordingAnalytics();
    a.onboardingStepViewed('cities', 2, 'trip');
    a.onboardingStepCompleted('cities', 2, 'trip');
    a.onboardingAhaCompleted(phrasesCount: 3, timedOut: false, usedVoice: true);
    a.reviewPromptShown();
    a.reviewPromptAnswered('yes');
    a.paywallPresented('onboarding_win', 'trip_pass');
    a.onboardingCompleted(path: 'trip', durationSec: 180);
    expect(a.events.map((e) => '${e.name} ${jsonEncode(e.params)}').toList(), [
      'onboarding_step_viewed {"step":"cities","step_index":2,"path":"trip"}',
      'onboarding_step_completed {"step":"cities","step_index":2,"path":"trip"}',
      'onboarding_aha_completed {"phrases_count":3,"timed_out":false,"used_voice":true}',
      'review_prompt_shown {}',
      'review_prompt_answered {"answer":"yes"}',
      'paywall_presented {"placement":"onboarding_win","highlighted_plan":"trip_pass"}',
      'onboarding_completed {"path":"trip","duration_sec":180}',
    ]);
  });

  test('user properties reach every sink and never throw', () async {
    final sink = RecordingAnalytics();
    final fan = FanOutAnalytics([_Broken(), sink]);
    fan.setUserProperties({'learning_path': 'trip'});
    await Future<void>.delayed(Duration.zero);
    expect(sink.userProperties, [
      {'learning_path': 'trip'},
    ]);
  });

  test('typed helpers emit the exact event names and params', () {
    final a = RecordingAnalytics();
    a.onboardingStep('name');
    a.flowStepStart('rome-1', FlowStep.game);
    a.flowStepComplete('rome-1', FlowStep.game, 42);
    a.dayComplete('rome-1', 600);
    a.chatEnd('daily', 90, 'user');
    a.chatFlag();
    expect(a.events.map((e) => '${e.name} ${jsonEncode(e.params)}').toList(), [
      'onboarding_step {"step":"name"}',
      'flow_step_start {"day":"rome-1","step":"game"}',
      'flow_step_complete {"day":"rome-1","step":"game","seconds":42}',
      'day_complete {"day":"rome-1","total_seconds":600}',
      'chat_end {"mode":"daily","seconds":90,"reason":"user"}',
      'chat_flag {}',
    ]);
  });

  test('FlowTracker measures seconds from step start and day start', () {
    final a = RecordingAnalytics();
    var now = DateTime(2026, 12, 22, 9);
    final t = FlowTracker(analytics: a, now: () => now);
    t.stepStarted('rome-1', FlowStep.game);
    now = now.add(const Duration(seconds: 30));
    t.stepCompleted('rome-1', FlowStep.game);
    now = now.add(const Duration(seconds: 570));
    t.dayCompleted('rome-1');
    expect(a.named('flow_step_complete').single['seconds'], 30);
    expect(a.named('day_complete').single['total_seconds'], 600);
  });

  test(
    'step and day completion are emitted once; no restart after completion',
    () {
      final a = RecordingAnalytics();
      final t = FlowTracker(analytics: a, now: DateTime.now);
      t.stepStarted('rome-1', FlowStep.story);
      t.stepStarted('rome-1', FlowStep.story);
      t.stepCompleted('rome-1', FlowStep.story);
      t.stepCompleted('rome-1', FlowStep.story);
      t.stepStarted('rome-1', FlowStep.story);
      t.dayCompleted('rome-1');
      t.dayCompleted('rome-1');
      expect(a.named('flow_step_start'), hasLength(1));
      expect(a.named('flow_step_complete'), hasLength(1));
      expect(a.named('day_complete'), hasLength(1));
    },
  );

  test('a failing analytics backend never throws', () async {
    final t = FlowTracker(analytics: _Broken(), now: DateTime.now);
    t.stepStarted('rome-1', FlowStep.game);
    t.stepCompleted('rome-1', FlowStep.game);
    await Future<void>.delayed(Duration.zero);
  });
}

class _Broken extends Analytics {
  @override
  Future<void> log(String name, Map<String, Object> params) =>
      throw StateError('boom');

  @override
  Future<void> applyUserProperties(Map<String, Object> properties) =>
      throw StateError('boom');
}
