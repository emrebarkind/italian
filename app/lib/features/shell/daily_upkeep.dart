import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../data/analytics.dart';
import '../../domain/assessment/level_exam.dart';
import '../../domain/curriculum/cefr.dart';
import '../../domain/progress/streak.dart';
import '../../domain/user/user_profile.dart';
import '../reminders/reminder_scheduler.dart';

/// Once per calendar day, whichever tab is open: reconciles the streak and
/// resyncs the reminder. Also repairs the level whenever a passed level exam
/// has not raised it yet.
class DailyUpkeep extends ConsumerStatefulWidget {
  const DailyUpkeep({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<DailyUpkeep> createState() => _DailyUpkeepState();
}

class _DailyUpkeepState extends ConsumerState<DailyUpkeep> {
  DateTime? _reconciledOn;

  /// The profile saves of the last reconcile.
  Future<void> _saves = Future.value();
  bool _raising = false;

  /// Covers a missed day with a freeze (or resets the streak), once per
  /// calendar day.
  void _reconcile(UserProfile? profile) {
    if (profile == null) return;
    final today = ref.read(currentDateProvider);
    if (_reconciledOn == today) return;
    _reconciledOn = today;
    final next = reconcile(profile.streak, today);
    final repo = ref.read(userRepositoryProvider);
    _saves = Future.wait([
      if (next != profile.streak)
        repo.saveProfile(profile.copyWith(streak: next)),
      _resyncReminder(profile),
    ]);
  }

  /// The passed level exam that should have raised the level but did not (the
  /// app closed or the connection dropped first), or null.
  Cefr? _missedRaise() {
    final profile = ref.read(profileProvider).value;
    final results = ref.read(examResultsProvider).value;
    if (profile == null || results == null) return null;
    final passed = highestPassedLevel(results);
    if (passed == null) return null;
    final level = levelAfterPassing(passed, profile.measuredLevel);
    return level == profile.measuredLevel.toLowerCase() ? null : passed;
  }

  /// Best effort: a raise that fails is tried again on the next change or
  /// start.
  Future<void> _repairLevel() async {
    if (_raising || _missedRaise() == null) return;
    _raising = true;
    try {
      // Those saves write the whole profile, with the old level in it.
      await _saves;
      if (!mounted) return;
      final passed = _missedRaise();
      if (passed == null) return;
      await ref.read(userRepositoryProvider).raiseLevel(passed);
    } on Object catch (e) {
      debugPrint('Level repair failed: $e');
    } finally {
      _raising = false;
    }
  }

  void _onProfile() {
    _reconcile(ref.read(profileProvider).value);
    unawaited(_repairLevel());
  }

  /// Re-applies the reminder schedule (survives reinstalls and OS resets) and
  /// keeps the stored IANA timezone current.
  Future<void> _resyncReminder(UserProfile profile) async {
    final repo = ref.read(userRepositoryProvider);
    final scheduler = ref.read(reminderSchedulerProvider);
    var due = const <String>[];
    try {
      due = await repo.dueConceptNames(ref.read(nowProvider)());
    } catch (_) {}
    ref.read(analyticsProvider).setUserProperties({'concepts_due': due.length});
    final result = await applyReminder(
      scheduler,
      profile.reminderTime,
      lines: progressReminderLines(due),
    );
    final tz = result.timezone;
    if (tz == null || tz == profile.timezone) return;
    final latest = await repo.watchProfile().first;
    if (latest == null || latest.timezone == tz) return;
    await repo.saveProfile(latest.copyWith(timezone: tz));
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(profileProvider, (_, _) => _onProfile());
    ref.listen(examResultsProvider, (_, _) => unawaited(_repairLevel()));
    // A new calendar day (midnight or app resume) reconciles the streak and
    // resyncs the reminder again.
    ref.listen(currentDateProvider, (_, _) => _onProfile());
    _onProfile();
    return widget.child;
  }
}
