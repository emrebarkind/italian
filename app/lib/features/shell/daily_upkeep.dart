import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../data/analytics.dart';
import '../../domain/progress/streak.dart';
import '../../domain/user/user_profile.dart';
import '../reminders/reminder_scheduler.dart';

/// Once per calendar day, whichever tab is open: reconciles the streak and
/// resyncs the reminder.
class DailyUpkeep extends ConsumerStatefulWidget {
  const DailyUpkeep({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<DailyUpkeep> createState() => _DailyUpkeepState();
}

class _DailyUpkeepState extends ConsumerState<DailyUpkeep> {
  DateTime? _reconciledOn;

  /// Covers a missed day with a freeze (or resets the streak), once per
  /// calendar day.
  void _reconcile(UserProfile? profile) {
    if (profile == null) return;
    final today = ref.read(currentDateProvider);
    if (_reconciledOn == today) return;
    _reconciledOn = today;
    final next = reconcile(profile.streak, today);
    final repo = ref.read(userRepositoryProvider);
    if (next != profile.streak) {
      unawaited(repo.saveProfile(profile.copyWith(streak: next)));
    }
    unawaited(_resyncReminder(profile));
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
    unawaited(repo.saveProfile(latest.copyWith(timezone: tz)));
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(profileProvider, (_, next) => _reconcile(next.value));
    // A new calendar day (midnight or app resume) reconciles the streak and
    // resyncs the reminder again.
    ref.listen(
      currentDateProvider,
      (_, _) => _reconcile(ref.read(profileProvider).value),
    );
    _reconcile(ref.read(profileProvider).value);
    return widget.child;
  }
}
