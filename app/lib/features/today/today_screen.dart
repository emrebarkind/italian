import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/gatto_colors.dart';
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
import '../../ui/gatto_bubble.dart';
import '../../ui/gatto_button.dart';
import '../../ui/gatto_stage.dart';
import '../../ui/gatto_state_view.dart';
import '../../ui/scene_art.dart';
import '../../ui/voice_dots.dart';
import '../gatto/gatto_mood.dart';
import '../reminders/reminder_scheduler.dart';
import 'step_card.dart';
import 'streak_badge.dart';

const String _regionId = 'rome';

/// The daily flow: today's lesson steps, or what to do instead.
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
      loading: () => const GattoStateView.loading(),
      error: (e, _) => GattoStateView(
        title: 'I lost your progress for a second',
        message: 'Check your connection and try again.',
        actionLabel: 'Try again',
        onAction: () => ref.invalidate(daysProgressProvider),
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

    // No top safe area: the stage runs under the status bar.
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(key: const ValueKey('screen-today'), body: body),
    );
  }
}

/// Today, as a scene: Gatto fills the top of the screen and says one
/// thing; below it are today's path and one button.
class _Scene extends StatelessWidget {
  const _Scene({
    required this.stage,
    required this.children,
    this.mood = GattoMood.idle,
  });

  /// Laid over Gatto: labels at the top, the bubble at the bottom.
  final Widget stage;
  final List<Widget> children;
  final GattoMood mood;

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: GattoStage(mood: mood, child: stage),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(
            GattoSpace.page,
            GattoSpace.xl,
            GattoSpace.page,
            GattoSpace.lg + bottom,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: children,
          ),
        ),
      ],
    );
  }
}

/// The labels over the stage: where we are, and the streak.
class _StageTop extends StatelessWidget {
  const _StageTop({required this.label, this.streak = 0, this.withWhom});

  final String label;
  final int streak;

  /// The unit's character: "with Signor Paolo".
  final String? withWhom;

  @override
  Widget build(BuildContext context) {
    final c = GattoColors.of(context);
    return Row(
      children: [
        Text(
          label,
          style: TextStyle(
            fontFamily: gattoDisplayFont,
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: c.onStage,
          ),
        ),
        if (withWhom != null) ...[
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              'with $withWhom',
              key: const ValueKey('today-with'),
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w500,
                color: c.onStageMuted,
              ),
            ),
          ),
        ],
        const Spacer(),
        if (streak > 0)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              color: c.accent,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(CupertinoIcons.flame_fill, size: 16, color: c.onAccent),
                const SizedBox(width: 4),
                Text(
                  '$streak',
                  style: TextStyle(
                    fontFamily: gattoDisplayFont,
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: c.onAccent,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// The stage overlay: labels on top, Gatto's line and voice at the bottom.
class _StageOverlay extends StatelessWidget {
  const _StageOverlay({required this.top, this.line, this.lineKey});

  final Widget top;
  final String? line;
  final Key? lineKey;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          GattoSpace.page,
          GattoSpace.md,
          GattoSpace.page,
          GattoSpace.page,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            top,
            const Spacer(),
            if (line != null) ...[
              const Padding(
                padding: EdgeInsets.only(left: 6, bottom: 10),
                child: VoiceDots(state: VoiceState.speaking, size: 8),
              ),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 300),
                child: GattoBubble.text(line!, textKey: lineKey, onStage: true),
              ),
            ],
          ],
        ),
      ),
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
    final c = GattoColors.of(context);
    final profile = ref.watch(profileProvider).value;
    final top = _StageTop(
      label: 'Day $number',
      streak: profile?.streak.current ?? 0,
      withWhom: sceneCharacterForRegion(_regionId)?.name,
    );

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

    // Today could not be shown: Gatto says why, with one way forward.
    Widget notice(String title, {VoidCallback? retry}) => _Scene(
      mood: GattoMood.thinking,
      stage: _StageOverlay(top: top),
      children: [
        Column(
          key: const ValueKey('day-notice'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title, style: text.headlineSmall),
            const SizedBox(height: GattoSpace.xl),
            if (retry != null) ...[
              GattoButton(
                key: const ValueKey('day-retry'),
                label: 'Retry',
                onPressed: retry,
              ),
              const SizedBox(height: GattoSpace.sm),
            ],
          ],
        ),
        const _ReviewEntry(),
      ],
    );

    return day.when(
      loading: () => _Scene(
        stage: _StageOverlay(top: top),
        children: const [
          SizedBox(height: 120, child: GattoStateView.loading()),
        ],
      ),
      error: (_, _) => notice(
        "Can't load today's chapter. Check your connection.",
        retry: () => ref.invalidate(dayContentProvider(key)),
      ),
      data: (d) {
        // A day is playable only when story, game and chat are all approved.
        if (d.story == null || d.game == null || d.chat == null) {
          return notice("Today's chapter isn't ready yet — check back soon.");
        }
        final steps = lessonSteps(hasNotice: d.notice != null);
        final name = profile?.name;
        String? sayCopy(FlowStep step) => step == FlowStep.say
            ? switch (d.game!) {
                WordMatchGame() => "Meet today's words",
                PaintingWordGame() => 'Find the words in the painting',
              }
            : null;
        FlowStep? next;
        for (final s in steps) {
          if (!mine.doneSteps.contains(s) &&
              isStepUnlocked(s, mine.doneSteps, steps: steps)) {
            next = s;
            break;
          }
        }
        return _Scene(
          mood: GattoMood.talking,
          stage: _StageOverlay(
            top: top,
            lineKey: const ValueKey('gatto-opener'),
            line: name == null
                ? null
                : gattoOpener(
                    name: name,
                    lastMistake: ref.watch(latestCorrectionProvider).value,
                    todayGrammar: d.grammarFocus,
                  ),
          ),
          children: [
            Text(
              d.theme,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: text.headlineMedium,
            ),
            const SizedBox(height: GattoSpace.lg),
            // Today's path: every step, in order, on one line.
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = 0; i < steps.length; i++) ...[
                  if (i > 0)
                    Expanded(
                      child: Container(
                        height: 3,
                        margin: const EdgeInsets.only(top: 24.5),
                        color: mine.doneSteps.contains(steps[i - 1])
                            ? c.accent
                            : c.surfaceMuted,
                      ),
                    ),
                  StepCard(
                    key: ValueKey('step-${steps[i].name}'),
                    step: steps[i],
                    palette: palette,
                    done: mine.doneSteps.contains(steps[i]),
                    unlocked: isStepUnlocked(
                      steps[i],
                      mine.doneSteps,
                      steps: steps,
                    ),
                    onOpen: () => open(steps[i]),
                    subtitle: sayCopy(steps[i]),
                  ),
                ],
              ],
            ),
            const SizedBox(height: GattoSpace.xl),
            if (next != null) ...[
              Text(
                sayCopy(next) ?? StepCard.copy[next]!.$2,
                key: const ValueKey('today-next-line'),
                style: text.bodyMedium?.copyWith(color: c.textMuted),
              ),
              const SizedBox(height: GattoSpace.md),
              GattoButton(
                key: const ValueKey('today-cta'),
                label: mine.doneSteps.isEmpty ? 'Start' : 'Continue',
                trailingIcon: CupertinoIcons.arrow_right,
                onPressed: () => open(next!),
              ),
            ],
            const _WritingEntry(),
          ],
        );
      },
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
  Widget build(BuildContext context) => GattoButton(
    key: const ValueKey('review-entry'),
    label: 'Review your cards',
    kind: GattoButtonKind.quiet,
    onPressed: () => context.push('/review'),
  );
}

/// Nothing left to do today: Gatto is pleased, and offers what is still
/// open.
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
    final c = GattoColors.of(context);
    return _Scene(
      mood: GattoMood.happy,
      stage: _StageOverlay(
        top: const _StageTop(label: 'Today'),
        line: streak > 0 ? null : 'Bravo. That is today done.',
      ),
      children: [
        if (streak > 0) ...[
          Align(
            alignment: Alignment.centerLeft,
            child: StreakBadge(days: streak),
          ),
          const SizedBox(height: GattoSpace.lg),
        ],
        Text(title, style: text.headlineMedium),
        const SizedBox(height: GattoSpace.xs),
        Text(subtitle, style: text.bodyLarge?.copyWith(color: c.textMuted)),
        const SizedBox(height: GattoSpace.xl),
        const _WritingEntry(),
        const SizedBox(height: GattoSpace.sm),
        GattoButton(
          key: const ValueKey('review-entry'),
          label: 'Review your cards',
          onPressed: () => context.push('/review'),
        ),
        const SizedBox(height: GattoSpace.sm),
        Row(
          children: [
            Expanded(
              child: GattoButton(
                key: const ValueKey('free-chat-entry'),
                label: 'Chat with Gatto',
                icon: CupertinoIcons.mic,
                kind: GattoButtonKind.quiet,
                onPressed: () => context.push('/chat'),
              ),
            ),
            const SizedBox(width: GattoSpace.sm),
            GattoButton(
              label: 'Course',
              kind: GattoButtonKind.quiet,
              expand: false,
              onPressed: () => context.go('/journey'),
            ),
          ],
        ),
      ],
    );
  }
}
