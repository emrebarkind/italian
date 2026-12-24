import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/gatto_colors.dart';
import '../../data/user_repository.dart';
import '../../domain/content/models.dart';
import '../../domain/progress/daily_flow.dart';
import '../../domain/progress/day_unlock_policy.dart';
import '../../domain/progress/region_progress.dart';
import '../../ui/gatto_bubble.dart';
import '../../ui/gatto_button.dart';
import '../../ui/gatto_stage.dart';
import 'lesson_steps_row.dart';
import 'writing_entry.dart';

/// One place on the path: a node on the left, its content on the right, and
/// the line that runs down to the next place.
class PathPlace extends StatelessWidget {
  const PathPlace({
    super.key,
    required this.node,
    required this.child,
    this.lineColor,
  });

  final Widget node;
  final Widget child;

  /// Null ends the path here.
  final Color? lineColor;

  static const double railWidth = 56;
  static const double _line = 3;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        if (lineColor != null)
          Positioned(
            left: (railWidth - _line) / 2,
            top: railWidth / 2,
            bottom: 0,
            width: _line,
            child: ColoredBox(color: lineColor!),
          ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: railWidth,
              child: Align(alignment: Alignment.topCenter, child: node),
            ),
            const SizedBox(width: GattoSpace.md),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(bottom: GattoSpace.xl),
                child: child,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// A round 44 pt mark on the path.
class PathNode extends StatelessWidget {
  const PathNode({
    super.key,
    required this.color,
    required this.onColor,
    required this.icon,
  });

  final Color color;
  final Color onColor;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Container(
    width: 44,
    height: 44,
    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    child: Icon(icon, size: 20, color: onColor),
  );
}

/// One stop of the course: its theme and goal, and, when [open], the lesson
/// or Gatto's word on why it cannot be played yet.
class CourseStopTile extends ConsumerWidget {
  const CourseStopTile({
    super.key,
    required this.regionId,
    required this.number,
    required this.stop,
    required this.availability,
    required this.progress,
    required this.current,
    required this.open,
    required this.onTap,
  });

  final String regionId;
  final int number;

  /// Null when the day has no approved content.
  final CourseStop? stop;
  final DayAvailability availability;
  final DayProgress progress;

  /// The stop the learner is on: Gatto sits here and it is always open.
  final bool current;
  final bool open;

  /// Null for a stop that has nothing to open or close.
  final VoidCallback? onTap;

  bool get _done => availability == DayAvailability.completed;

  String get _theme => stop?.theme ?? 'Lesson $number';

  String get _state => switch (availability) {
    DayAvailability.completed => 'done',
    DayAvailability.locked => 'locked',
    DayAvailability.comingTomorrow => 'tomorrow',
    DayAvailability.available || DayAvailability.inProgress => 'today',
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = GattoColors.of(context);
    final text = Theme.of(context).textTheme;
    final goal = stop?.goalEn;
    final titleStyle = (current ? text.titleLarge : text.titleMedium)?.copyWith(
      color: _done || current ? c.text : c.textMuted,
    );

    // Sighted cue only: the semantics label already says the state.
    final marker = switch (availability) {
      DayAvailability.available || DayAvailability.inProgress => 'TODAY',
      DayAvailability.comingTomorrow => 'Tomorrow',
      _ => null,
    };

    final title = Semantics(
      container: true,
      button: onTap != null,
      expanded: onTap == null ? null : open,
      label: 'Stop $number, $_theme, $_state',
      onTap: onTap,
      child: ExcludeSemantics(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('$number', style: titleStyle?.copyWith(color: c.textMuted)),
            const SizedBox(width: GattoSpace.sm),
            Expanded(
              child: Wrap(
                spacing: GattoSpace.sm,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(_theme, style: titleStyle),
                  if (marker != null)
                    Text(
                      marker,
                      style: text.bodySmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );

    return PathPlace(
      lineColor: _done ? c.accent : c.surfaceMuted,
      node: GestureDetector(
        excludeFromSemantics: true,
        onTap: onTap,
        child: ExcludeSemantics(
          child: current
              ? const GattoPortrait(size: PathPlace.railWidth, ring: true)
              : PathNode(
                  color: _done ? c.accent : c.surfaceMuted,
                  onColor: _done ? c.onAccent : c.textMuted,
                  icon: _done
                      ? CupertinoIcons.check_mark
                      : availability == DayAvailability.comingTomorrow
                      ? CupertinoIcons.clock
                      : CupertinoIcons.lock_fill,
                ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GestureDetector(
            excludeFromSemantics: true,
            behavior: HitTestBehavior.opaque,
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  title,
                  if (goal != null)
                    Semantics(
                      container: true,
                      child: Text(
                        goal,
                        style: text.bodyMedium?.copyWith(color: c.textMuted),
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (open) ..._opened(context, ref),
        ],
      ),
    );
  }

  List<Widget> _opened(BuildContext context, WidgetRef ref) {
    final stop = this.stop;
    final ready = stop != null && stop.lessonReady;
    final playable = _done || current;
    final sample = stop?.sample;
    final steps = lessonSteps(hasNotice: stop?.hasNotice ?? false);

    final says = switch (availability) {
      DayAvailability.locked => 'Finish stop ${number - 1} first.',
      DayAvailability.comingTomorrow => 'This one opens tomorrow.',
      _ when !ready => "This lesson isn't ready yet.",
      _ when current && _done => 'Bravo! Lesson done. Shall we talk?',
      _ => null,
    };

    return [
      if (playable && ready && sample != null) ...[
        const SizedBox(height: GattoSpace.sm),
        Text(
          'You\'ll say: "${sample.italian}"',
          style: Theme.of(context).textTheme.bodyLarge,
        ),
      ],
      if (says != null) ...[
        const SizedBox(height: GattoSpace.md),
        // On the current stop Gatto is already beside the bubble.
        _GattoSays(says, portrait: !current),
      ],
      if (playable && ready) ...[
        const SizedBox(height: GattoSpace.lg),
        LessonStepsRow(
          dayId: dayIdFor(regionId, number),
          steps: steps,
          progress: progress,
        ),
      ],
      if (current) ...[
        if (_done || ready) ...[
          const SizedBox(height: GattoSpace.lg),
          _cta(context, ref, steps),
        ],
        const WritingEntry(),
      ],
    ];
  }

  /// The screen's one primary action.
  Widget _cta(BuildContext context, WidgetRef ref, List<FlowStep> steps) =>
      GattoButton(
        key: const ValueKey('course-cta'),
        label: _done
            ? 'Go to Speak'
            : availability == DayAvailability.inProgress
            ? 'Continue'
            : 'Start lesson',
        trailingIcon: CupertinoIcons.arrow_right,
        maxLines: 2,
        onPressed: _done
            ? () => context.go('/speak')
            : () => openLessonStep(
                context,
                ref,
                dayId: dayIdFor(regionId, number),
                // Keep closes the day, so it is also the way out when every
                // step is stored but the day is not.
                step:
                    nextStep(progress.doneSteps, steps: steps) ?? FlowStep.keep,
                progress: progress,
              ),
      );
}

class _GattoSays extends StatelessWidget {
  const _GattoSays(this.line, {required this.portrait});

  final String line;
  final bool portrait;

  @override
  Widget build(BuildContext context) {
    final bubble = Semantics(
      container: true,
      liveRegion: true,
      child: GattoBubble.text(line, fontSize: 15),
    );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        if (portrait) ...[
          const GattoPortrait(size: 36),
          const SizedBox(width: GattoSpace.sm),
        ],
        Flexible(child: bubble),
      ],
    );
  }
}
