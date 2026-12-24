import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/region_palette.dart';
import '../../data/analytics.dart';
import '../../data/user_repository.dart';
import '../../domain/content/models.dart';
import '../../domain/progress/daily_flow.dart';
import '../../domain/user/gatto_opener.dart';
import '../../domain/progress/day_unlock_policy.dart';
import '../../domain/progress/streak.dart';
import '../../domain/progress/writing_schedule.dart';
import '../../domain/user/user_profile.dart';
import '../journey/journey_progress.dart';
import '../reminders/reminder_scheduler.dart';
import 'step_card.dart';
import 'streak_badge.dart';

const String _regionId = 'rome';

/// The daily flow: today's four steps, or what to do instead.
class TodayScreen extends ConsumerStatefulWidget {
  const TodayScreen({super.key});

  @override
  ConsumerState<TodayScreen> createState() => _TodayScreenState();
}

class _TodayScreenState extends ConsumerState<TodayScreen> {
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
    final progress = ref.watch(daysProgressProvider);
    final now = ref.watch(currentDateProvider);

    final Widget body = progress.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => _Message(
        title: 'We could not load your progress',
        action: ('Try again', () => ref.invalidate(daysProgressProvider)),
      ),
      data: (days) {
        final availability = regionAvailability(
          regionId: _regionId,
          progress: days,
          now: now,
        );
        for (final e in availability.entries) {
          if (e.value == DayAvailability.available ||
              e.value == DayAvailability.inProgress) {
            return _DayView(number: e.key, progress: days);
          }
        }
        final streak = ref.watch(profileProvider).value?.streak.current ?? 0;
        if (availability.values.contains(DayAvailability.comingTomorrow)) {
          return _Finished(
            title: 'Come back tomorrow',
            subtitle: 'Your next day in Rome unlocks at midnight.',
            streak: streak,
          );
        }
        return _Finished(
          title: 'Tuscany is coming soon',
          subtitle: 'You finished Rome. The next region is on its way.',
          streak: streak,
        );
      },
    );

    return Scaffold(
      key: const ValueKey('screen-today'),
      body: SafeArea(child: body),
    );
  }
}

class _DayView extends ConsumerWidget {
  const _DayView({required this.number, required this.progress});

  final int number;
  final Map<String, DayProgress> progress;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = dayIdFor(_regionId, number);
    final mine = progress[id] ?? const DayProgress();
    final key = (regionId: _regionId, number: number);
    final day = ref.watch(dayContentProvider(key));
    final palette = RegionPalette.of(_regionId);
    final text = Theme.of(context).textTheme;

    void open(FlowStep step) {
      // startDay overwrites startedAt, so only the very first open calls it.
      if (!mine.started && mine.doneSteps.isEmpty) {
        unawaited(ref.read(userRepositoryProvider).startDay(id));
      }
      // Revisiting a finished step is not a new attempt.
      if (!mine.doneSteps.contains(step)) {
        ref.read(flowTrackerProvider).stepStarted(id, step);
      }
      context.push(switch (step) {
        FlowStep.listen => '/day/$id/story',
        FlowStep.notice => '/day/$id/notice',
        FlowStep.say => '/day/$id/game',
        FlowStep.use => '/day/$id/chat',
        FlowStep.keep => '/review?dayId=$id',
      });
    }

    Widget notice(String title, {String? subtitle, VoidCallback? retry}) =>
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: palette.accentSoft,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: palette.accent, width: 2),
          ),
          child: Column(
            key: const ValueKey('day-notice'),
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: text.titleLarge),
              if (subtitle != null) Text(subtitle, style: text.bodyMedium),
              if (retry != null) ...[
                const SizedBox(height: 12),
                FilledButton(
                  key: const ValueKey('day-retry'),
                  onPressed: retry,
                  child: const Text('Retry'),
                ),
              ],
            ],
          ),
        );

    final Widget content = day.when(
      loading: () => const Padding(
        padding: EdgeInsets.all(32),
        child: Center(child: CircularProgressIndicator()),
      ),
      error: (_, _) => Column(
        children: [
          notice(
            "Can't load today's chapter. Check your connection.",
            retry: () => ref.invalidate(dayContentProvider(key)),
          ),
          const SizedBox(height: 12),
          const _ReviewEntry(),
        ],
      ),
      data: (d) {
        // A day is playable only when story, game and chat are all approved.
        if (d.story == null || d.game == null || d.chat == null) {
          return Column(
            children: [
              notice("Today's chapter isn't ready yet \u2014 check back soon."),
              const SizedBox(height: 12),
              const _ReviewEntry(),
            ],
          );
        }
        final steps = stepsFor(hasNotice: d.notice != null);
        final name = ref.watch(profileProvider).value?.name;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (name != null) ...[
              Text(
                gattoOpener(
                  name: name,
                  lastMistake: ref.watch(latestCorrectionProvider).value,
                  todayGrammar: d.grammarFocus,
                ),
                key: const ValueKey('gatto-opener'),
                style: text.bodyLarge,
              ),
              const SizedBox(height: 12),
            ],
            Text(d.theme, style: text.headlineLarge),
            const SizedBox(height: 4),
            Text('Short steps, about ten minutes.', style: text.bodyMedium),
            const SizedBox(height: 20),
            for (final step in steps) ...[
              StepCard(
                key: ValueKey('step-${step.name}'),
                step: step,
                palette: palette,
                done: mine.doneSteps.contains(step),
                unlocked: isStepUnlocked(step, mine.doneSteps, steps: steps),
                onOpen: () => open(step),
                subtitle: step == FlowStep.say
                    ? switch (d.game!) {
                        WordMatchGame() => "Meet today's words",
                        PaintingWordGame() => 'Find the words in the painting',
                      }
                    : null,
              ),
              const SizedBox(height: 12),
            ],
            const _WritingEntry(),
          ],
        );
      },
    );

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
      children: [
        Text(
          'Day $number',
          style: text.labelLarge?.copyWith(
            color: palette.accent,
            letterSpacing: 1.4,
          ),
        ),
        const SizedBox(height: 4),
        content,
      ],
    );
  }
}

/// "Weekly writing": shown only when the weekly writing is due.
class _WritingEntry extends ConsumerWidget {
  const _WritingEntry();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final last = ref.watch(lastWritingProvider);
    if (!last.hasValue) return const SizedBox.shrink();
    if (!isWritingDue(last.value, ref.watch(currentDateProvider))) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Card(
        child: ListTile(
          key: const ValueKey('weekly-writing-entry'),
          leading: const Icon(Icons.edit_note),
          title: const Text('Weekly writing'),
          subtitle: const Text('Write 3 to 5 sentences. Gatto gives feedback.'),
          onTap: () => context.push('/writing'),
        ),
      ),
    );
  }
}

class _ReviewEntry extends StatelessWidget {
  const _ReviewEntry();

  @override
  Widget build(BuildContext context) => SizedBox(
    width: double.infinity,
    child: OutlinedButton(
      key: const ValueKey('review-entry'),
      onPressed: () => context.push('/review'),
      child: const Text('Review your cards'),
    ),
  );
}

class _Finished extends StatelessWidget {
  const _Finished({
    required this.title,
    required this.subtitle,
    required this.streak,
  });

  final String title;
  final String subtitle;
  final int streak;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 32, 20, 32),
      children: [
        if (streak > 0) ...[
          Center(child: StreakBadge(days: streak)),
          const SizedBox(height: 24),
        ],
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: RegionPalette.rome.accentSoft,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: RegionPalette.rome.accent, width: 2),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: text.headlineSmall),
              const SizedBox(height: 6),
              Text(subtitle, style: text.bodyMedium),
            ],
          ),
        ),
        const SizedBox(height: 8),
        const _WritingEntry(),
        const SizedBox(height: 8),
        FilledButton(
          key: const ValueKey('review-entry'),
          onPressed: () => context.push('/review'),
          child: const Text('Review your cards'),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          key: const ValueKey('free-chat-entry'),
          onPressed: () => context.push('/chat'),
          icon: const Icon(Icons.chat_bubble_outline),
          label: const Text('Chat with Gatto'),
        ),
        const SizedBox(height: 8),
        OutlinedButton(
          onPressed: () => context.go('/journey'),
          child: const Text('Back to the map'),
        ),
      ],
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.title, required this.action});

  final String title;
  final (String, VoidCallback) action;

  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(title, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 12),
        FilledButton(onPressed: action.$2, child: Text(action.$1)),
      ],
    ),
  );
}
