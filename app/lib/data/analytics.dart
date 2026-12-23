import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/progress/daily_flow.dart';

/// Product analytics. Implementations must never let a failure reach the
/// app: callers fire and forget through the typed helpers below.
abstract class Analytics {
  const Analytics();

  Future<void> log(String name, Map<String, Object> params);

  void onboardingStep(String step) => _send('onboarding_step', {'step': step});

  void onboardingStepViewed(String stepName, int stepIndex, String path) =>
      _send('onboarding_step_viewed', {
        'step': stepName,
        'step_index': stepIndex,
        'path': path,
      });
  void onboardingStepCompleted(String stepName, int stepIndex, String path) =>
      _send('onboarding_step_completed', {
        'step': stepName,
        'step_index': stepIndex,
        'path': path,
      });
  void onboardingAhaCompleted({
    required int phrasesCount,
    required bool timedOut,
    required bool usedVoice,
  }) => _send('onboarding_aha_completed', {
    'phrases_count': phrasesCount,
    'timed_out': timedOut,
    'used_voice': usedVoice,
  });
  void reviewPromptShown() => _send('review_prompt_shown', const {});
  void reviewPromptAnswered(String answer) =>
      _send('review_prompt_answered', {'answer': answer});
  void paywallPresented(String placement, String highlightedPlan) => _send(
    'paywall_presented',
    {'placement': placement, 'highlighted_plan': highlightedPlan},
  );
  void onboardingCompleted({required String path, required int durationSec}) =>
      _send('onboarding_completed', {
        'path': path,
        'duration_sec': durationSec,
      });

  /// Person properties (PostHog person, Firebase user properties). Fire and
  /// forget like events.
  void setUserProperties(Map<String, Object> properties) {
    try {
      unawaited(applyUserProperties(properties).catchError((Object _) {}));
    } catch (_) {}
  }

  /// Sink hook for [setUserProperties]; no-op unless a sink supports it.
  Future<void> applyUserProperties(Map<String, Object> properties) async {}

  void flowStepStart(String dayId, FlowStep step) =>
      _send('flow_step_start', {'day': dayId, 'step': step.name});

  void flowStepComplete(String dayId, FlowStep step, int seconds) => _send(
    'flow_step_complete',
    {'day': dayId, 'step': step.name, 'seconds': seconds},
  );

  void dayComplete(String dayId, int totalSeconds) =>
      _send('day_complete', {'day': dayId, 'total_seconds': totalSeconds});

  void chatEnd(String mode, int seconds, String reason) =>
      _send('chat_end', {'mode': mode, 'seconds': seconds, 'reason': reason});

  void chatFlag() => _send('chat_flag', const {});

  void paywallShown(String placement) =>
      _send('paywall_shown', {'placement': placement});
  void paywallResult(String placement, String outcome) =>
      _send('paywall_result', {'placement': placement, 'outcome': outcome});
  void reviewPrompted() => _send('review_prompted', const {});
  void purchase(String productId) =>
      _send('purchase', {'product_id': productId});

  void _send(String name, Map<String, Object> params) {
    try {
      unawaited(log(name, params).catchError((Object _) {}));
    } catch (_) {
      // Analytics must never break the app.
    }
  }
}

/// Default: drops every event (used until Firebase is configured).
class NoopAnalytics extends Analytics {
  const NoopAnalytics();

  @override
  Future<void> log(String name, Map<String, Object> params) async {}
}

class FanOutAnalytics extends Analytics {
  const FanOutAnalytics(this.sinks);
  final List<Analytics> sinks;
  @override
  Future<void> log(String name, Map<String, Object> params) async {
    await Future.wait(
      sinks.map((sink) async {
        try {
          await sink.log(name, params);
        } catch (_) {}
      }),
    );
  }

  @override
  Future<void> applyUserProperties(Map<String, Object> properties) async {
    await Future.wait(
      sinks.map((sink) async {
        try {
          await sink.applyUserProperties(properties);
        } catch (_) {}
      }),
    );
  }
}

/// Measures step and day durations in memory and emits the matching events.
/// A day's clock starts at its first step start in this app session; if the
/// app was restarted mid-day, durations cover the time since the restart (the
/// cost report derives authoritative flow duration from Firestore instead).
class FlowTracker {
  FlowTracker({required this.analytics, required this.now});

  final Analytics analytics;
  final DateTime Function() now;
  final _stepStarts = <String, DateTime>{};
  final _dayStarts = <String, DateTime>{};
  final _completed = <String>{};
  final _completedDays = <String>{};

  String _key(String dayId, FlowStep step) => '$dayId/${step.name}';

  int _since(DateTime? start) {
    if (start == null) return 0;
    final s = now().difference(start).inSeconds;
    return s < 0 ? 0 : s;
  }

  /// Idempotent: re-opening a step keeps the first start time.
  void stepStarted(String dayId, FlowStep step) {
    final at = now();
    _dayStarts.putIfAbsent(dayId, () => at);
    final key = _key(dayId, step);
    if (_stepStarts.containsKey(key) || _completed.contains(key)) return;
    _stepStarts[key] = at;
    analytics.flowStepStart(dayId, step);
  }

  void stepCompleted(String dayId, FlowStep step) {
    final key = _key(dayId, step);
    if (!_completed.add(key)) return; // once per (day, step)
    final start = _stepStarts.remove(key);
    analytics.flowStepComplete(dayId, step, _since(start));
  }

  void dayCompleted(String dayId) {
    if (!_completedDays.add(dayId)) return;
    analytics.dayComplete(dayId, _since(_dayStarts.remove(dayId)));
  }
}

/// Analytics sink. Defaults to a no-op; overridden with the Firebase adapter
/// once Firebase is configured, and with a recording fake in tests.
final analyticsProvider = Provider<Analytics>((ref) => const NoopAnalytics());
