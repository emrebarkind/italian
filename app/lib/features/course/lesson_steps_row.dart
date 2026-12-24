import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/gatto_colors.dart';
import '../../app/providers.dart';
import '../../data/user_repository.dart';
import '../../domain/progress/daily_flow.dart';
import 'step_card.dart';

/// Opens [step] of the lesson [dayId]. The first step ever opened starts the
/// day; repeating a finished step or lesson is not a new attempt.
void openLessonStep(
  BuildContext context,
  WidgetRef ref, {
  required String dayId,
  required FlowStep step,
  required DayProgress progress,
}) {
  if (progress.completedAtLocal == null) {
    // startDay overwrites startedAt, so only the very first open calls it.
    if (!progress.started && progress.doneSteps.isEmpty) {
      unawaited(ref.read(userRepositoryProvider).startDay(dayId));
    }
    if (!progress.doneSteps.contains(step)) {
      ref.read(flowTrackerProvider).stepStarted(dayId, step);
    }
  }
  context.push(switch (step) {
    FlowStep.listen => '/day/$dayId/story',
    FlowStep.notice => '/day/$dayId/notice',
    FlowStep.say => '/day/$dayId/game',
    FlowStep.use => '/day/$dayId/chat',
    FlowStep.keep => '/review?dayId=$dayId',
  });
}

/// A lesson's steps in order, joined by a line. With large text they stack,
/// so every label stays whole.
class LessonStepsRow extends ConsumerWidget {
  const LessonStepsRow({
    super.key,
    required this.dayId,
    required this.steps,
    required this.progress,
  });

  final String dayId;
  final List<FlowStep> steps;
  final DayProgress progress;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = GattoColors.of(context);
    // A finished lesson is finished, whichever steps its old record names.
    final done = progress.completedAtLocal != null
        ? steps.toSet()
        : progress.doneSteps;
    final stacked = MediaQuery.textScalerOf(context).scale(10) > 12;

    Widget card(FlowStep step) => StepCard(
      key: ValueKey('lesson-step-${step.name}'),
      step: step,
      done: done.contains(step),
      unlocked: isStepUnlocked(step, done, steps: steps),
      labelBeside: stacked,
      onOpen: () => openLessonStep(
        context,
        ref,
        dayId: dayId,
        step: step,
        progress: progress,
      ),
    );

    if (stacked) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [for (final s in steps) card(s)],
      );
    }
    const line = 3.0;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (i, s) in steps.indexed) ...[
          if (i > 0)
            Expanded(
              child: Container(
                height: line,
                margin: const EdgeInsets.only(
                  top: (StepCard.nodeSize - line) / 2,
                ),
                color: done.contains(steps[i - 1]) ? c.accent : c.surfaceMuted,
              ),
            ),
          card(s),
        ],
      ],
    );
  }
}
