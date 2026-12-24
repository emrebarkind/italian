import 'dart:math' as math;

import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/gatto_colors.dart';
import '../../app/providers.dart';
import '../../data/content_repository.dart';
import '../../data/user_repository.dart';
import '../../domain/assessment/level_exam.dart';
import '../../domain/content/models.dart';
import '../../domain/curriculum/units.dart';
import '../../domain/progress/day_unlock_policy.dart';
import '../../domain/progress/region_progress.dart';
import '../../ui/gatto_state_view.dart';
import 'course_stop_tile.dart';
import 'streak_badge.dart';

/// The unit the course is in, and the one after it.
final UnitRef _unit = courseUnits.first;
const String _nextUnitName = 'Tuscany';

/// The stop the learner is on: the lesson to play, else the last one done.
int _currentStop(Map<int, DayAvailability> days) {
  var current = 1;
  for (final MapEntry(key: number, value: a) in days.entries) {
    if (a == DayAvailability.available || a == DayAvailability.inProgress) {
      return number;
    }
    if (a == DayAvailability.completed) current = number;
  }
  return current;
}

/// The Course tab: the unit as a path of lessons, open at today's.
class CourseScreen extends ConsumerWidget {
  const CourseScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final progress = ref.watch(daysProgressProvider);
    final course = ref.watch(courseProvider(_unit.id));
    final now = ref.watch(currentDateProvider);
    final streak = ref.watch(profileProvider).value?.streak.current ?? 0;

    int? current;
    var finished = 0;
    final Widget body;
    if (progress.value case final days? when course.hasValue) {
      final availability = regionAvailability(
        regionId: _unit.id,
        progress: days,
        now: now,
      );
      current = _currentStop(availability);
      finished = availability.values
          .where((a) => a == DayAvailability.completed)
          .length;
      body = _CoursePath(
        stops: course.requireValue,
        progress: days,
        availability: availability,
        current: current,
      );
    } else if (_failed(progress)) {
      body = GattoStateView(
        title: 'I lost your progress for a second',
        message: 'Check your connection and try again.',
        actionLabel: 'Try again',
        onAction: () {
          ref.invalidate(daysProgressProvider);
          if (course.hasError) ref.invalidate(courseProvider(_unit.id));
        },
      );
    } else if (_failed(course)) {
      final notWritten = course.error is ContentNotApproved;
      body = GattoStateView(
        title: notWritten
            ? "Your lessons aren't ready yet"
            : "I can't find your lessons right now",
        message: notWritten
            ? "I'm still working on them. Come back a little later."
            : 'Check your connection and try again.',
        actionLabel: 'Try again',
        onAction: () => ref.invalidate(courseProvider(_unit.id)),
      );
    } else {
      body = const GattoStateView.loading();
    }

    // No top safe area: the header runs under the status bar.
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        key: const ValueKey('screen-course'),
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Header(current: current, finished: finished, streak: streak),
            Expanded(
              child: Padding(
                // Ends above the tab bar, so nothing opens behind it.
                padding: EdgeInsets.only(
                  bottom: MediaQuery.paddingOf(context).bottom,
                ),
                child: body,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// A failure to show. While a retry is loading, the loading view shows.
  static bool _failed(AsyncValue<Object?> v) =>
      v.hasError && !v.hasValue && !v.isLoading;
}

/// Where the learner is, the streak and the profile. It stays put while the
/// path scrolls and in every state of the screen.
class _Header extends StatelessWidget {
  const _Header({
    required this.current,
    required this.finished,
    required this.streak,
  });

  /// The stop the learner is on. Null while the progress is unknown.
  final int? current;

  /// How many lessons are finished: what the giallo bar shows.
  final int finished;
  final int streak;

  @override
  Widget build(BuildContext context) {
    final c = GattoColors.of(context);
    final text = Theme.of(context).textTheme;
    final current = this.current;
    final lessons = switch (finished) {
      0 => 'no lessons finished yet',
      1 => '1 lesson finished',
      _ => '$finished lessons finished',
    };
    return DecoratedBox(
      decoration: BoxDecoration(
        color: c.stage,
        borderRadius: const BorderRadius.vertical(
          bottom: Radius.circular(GattoRadius.stage),
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            GattoSpace.page,
            GattoSpace.md,
            GattoSpace.page,
            GattoSpace.page,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    // Large text shrinks to stay on one line.
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        '${_unit.name} · ${_unit.level.label}',
                        style: text.titleLarge?.copyWith(color: c.onStage),
                      ),
                    ),
                  ),
                  if (streak > 0) ...[
                    const SizedBox(width: GattoSpace.sm),
                    StreakBadge(days: streak),
                  ],
                  const SizedBox(width: GattoSpace.sm),
                  const _ProfileButton(),
                ],
              ),
              if (current != null) ...[
                const SizedBox(height: GattoSpace.sm),
                Semantics(
                  label: 'Stop $current of $daysPerRegion, $lessons',
                  excludeSemantics: true,
                  child: Row(
                    children: [
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(GattoSpace.xs),
                          child: LinearProgressIndicator(
                            value: finished / daysPerRegion,
                            minHeight: 6,
                            color: c.accent,
                            backgroundColor: c.onStage.withValues(alpha: 0.16),
                          ),
                        ),
                      ),
                      const SizedBox(width: GattoSpace.md),
                      Text(
                        '$current / $daysPerRegion',
                        style: text.titleMedium?.copyWith(color: c.onStage),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Opens the profile: a 44 pt round target.
class _ProfileButton extends StatelessWidget {
  const _ProfileButton();

  @override
  Widget build(BuildContext context) {
    final c = GattoColors.of(context);
    return Semantics(
      button: true,
      label: 'Profile',
      child: GestureDetector(
        key: const ValueKey('open-profile'),
        behavior: HitTestBehavior.opaque,
        onTap: () {
          HapticFeedback.selectionClick();
          context.push('/me');
        },
        child: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: c.onStage.withValues(alpha: 0.12),
          ),
          child: Icon(CupertinoIcons.person_fill, size: 20, color: c.onStage),
        ),
      ),
    );
  }
}

/// The stops in order, then the exams and what comes next.
class _CoursePath extends StatefulWidget {
  const _CoursePath({
    required this.stops,
    required this.progress,
    required this.availability,
    required this.current,
  });

  final List<CourseStop> stops;
  final Map<String, DayProgress> progress;
  final Map<int, DayAvailability> availability;
  final int current;

  @override
  State<_CoursePath> createState() => _CoursePathState();
}

class _CoursePathState extends State<_CoursePath> {
  final _keys = {for (var n = 1; n <= daysPerRegion; n++) n: GlobalKey()};

  /// The stop the learner tapped open, besides the current one.
  int? _tapped;

  @override
  void initState() {
    super.initState();
    _showCurrent();
  }

  @override
  void didUpdateWidget(_CoursePath old) {
    super.didUpdateWidget(old);
    if (old.current != widget.current) {
      _tapped = null;
      _showCurrent();
    }
  }

  /// Puts the current stop near the top of the view, without animation.
  void _showCurrent() => _afterLayout(widget.current, (stop) {
    Scrollable.ensureVisible(stop);
    // Leave the end of the path so far in sight above it.
    final position = Scrollable.of(stop).position;
    position.jumpTo(math.max(0, position.pixels - GattoSpace.xl));
  });

  void _afterLayout(int number, void Function(BuildContext) show) =>
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final stop = _keys[number]!.currentContext;
        if (stop != null && stop.mounted) show(stop);
      });

  void _toggle(int number) {
    HapticFeedback.selectionClick();
    setState(() => _tapped = _tapped == number ? null : number);
    // What just opened may be below the edge.
    if (_tapped != null) {
      _afterLayout(
        number,
        (stop) => Scrollable.ensureVisible(
          stop,
          duration: GattoMotion.quick,
          curve: Curves.easeOutCubic,
          alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final byNumber = {for (final s in widget.stops) s.number: s};
    final finished = widget.availability.values.every(
      (a) => a == DayAvailability.completed,
    );
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: GattoSpace.page),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: GattoSpace.xl),
          for (final MapEntry(key: n, value: a) in widget.availability.entries)
            KeyedSubtree(
              key: _keys[n],
              child: CourseStopTile(
                key: ValueKey('stop-${_unit.id}-$n'),
                regionId: _unit.id,
                number: n,
                stop: byNumber[n],
                availability: a,
                progress:
                    widget.progress[dayIdFor(_unit.id, n)] ??
                    const DayProgress(),
                current: n == widget.current,
                open: n == widget.current || n == _tapped,
                onTap: n == widget.current ? null : () => _toggle(n),
              ),
            ),
          _UnitExamEntry(unlocked: finished),
          const _LevelExamEntry(),
          const _PathEntry(
            icon: CupertinoIcons.map,
            title: 'Next: $_nextUnitName',
            subtitle: 'Coming soon',
          ),
        ],
      ),
    );
  }
}

/// A place on the path after the stops: an exam, or what comes next.
class _PathEntry extends StatelessWidget {
  const _PathEntry({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.passed = false,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool passed;

  /// Null while it is not open.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = GattoColors.of(context);
    final text = Theme.of(context).textTheme;
    final open = onTap != null;
    final (Color bg, Color fg) = passed
        ? (c.accent, c.onAccent)
        : open
        ? (c.text, c.ground)
        : (c.surfaceMuted, c.textMuted);
    return Semantics(
      container: true,
      button: open,
      label: '$title. $subtitle',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: open
            ? () {
                HapticFeedback.selectionClick();
                onTap!();
              }
            : null,
        child: ExcludeSemantics(
          child: PathPlace(
            node: PathNode(color: bg, onColor: fg, icon: icon),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: text.titleMedium?.copyWith(
                            color: open ? c.text : c.textMuted,
                          ),
                        ),
                        Text(
                          subtitle,
                          style: text.bodyMedium?.copyWith(color: c.textMuted),
                        ),
                      ],
                    ),
                  ),
                  if (open)
                    Icon(
                      CupertinoIcons.chevron_right,
                      size: 18,
                      color: c.textMuted,
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The unit exam: open once every lesson is done. Scenes do not count.
class _UnitExamEntry extends ConsumerWidget {
  const _UnitExamEntry({required this.unlocked});

  final bool unlocked;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final name = _unit.name;
    if (!unlocked) {
      return _PathEntry(
        key: const ValueKey('exam-entry-locked'),
        icon: CupertinoIcons.lock_fill,
        title: '$name exam',
        subtitle: 'After all seven lessons',
      );
    }
    final exam = ref.watch(unitExamProvider(_unit.id));
    if (exam.hasValue) {
      final passed =
          ref.watch(examResultsProvider).value?[_unit.id]?.passed ?? false;
      return _PathEntry(
        key: const ValueKey('exam-entry'),
        icon: passed
            ? CupertinoIcons.checkmark_seal_fill
            : CupertinoIcons.doc_text,
        title: passed ? '$name exam passed' : 'Take the $name exam',
        subtitle: passed
            ? 'Your $name stamp is earned. You can retake it any time.'
            : 'Listening, reading, speaking and writing.',
        passed: passed,
        onTap: () => context.push('/unit/${_unit.id}/exam'),
      );
    }
    if (exam.isLoading) {
      return _PathEntry(
        key: const ValueKey('exam-entry-loading'),
        icon: CupertinoIcons.hourglass,
        title: '$name exam',
        subtitle: 'One moment…',
      );
    }
    if (exam.error is ContentNotApproved) {
      return _PathEntry(
        key: const ValueKey('exam-entry-soon'),
        icon: CupertinoIcons.hourglass,
        title: '$name exam',
        subtitle: 'Coming soon',
      );
    }
    return _PathEntry(
      key: const ValueKey('exam-entry-retry'),
      icon: CupertinoIcons.arrow_clockwise,
      title: '$name exam',
      subtitle: "I couldn't load it. Tap to try again.",
      onTap: () => ref.invalidate(unitExamProvider(_unit.id)),
    );
  }
}

/// The level exam: open once every unit exam of the level is passed.
class _LevelExamEntry extends ConsumerWidget {
  const _LevelExamEntry();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final level = _unit.level;
    final results = ref.watch(examResultsProvider).value ?? const {};
    final open = levelExamUnlocked(level, results, courseUnits);
    final passed = results[levelExamId(level)]?.passed ?? false;
    return _PathEntry(
      key: ValueKey(open ? 'level-exam-entry' : 'level-exam-entry-locked'),
      icon: passed
          ? CupertinoIcons.checkmark_seal_fill
          : open
          ? CupertinoIcons.rosette
          : CupertinoIcons.lock_fill,
      title: passed ? '${level.label} complete' : '${level.label} level exam',
      subtitle: open
          ? 'Every unit of ${level.label}, mixed. Pass it for your certificate.'
          : 'Pass every unit exam of ${level.label} to unlock it.',
      passed: passed,
      onTap: open ? () => context.push('/level/${level.name}/exam') : null,
    );
  }
}
