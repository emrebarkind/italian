/// The stored steps of a day. The lesson is hear the words in a story,
/// notice the grammar, say the words and patterns, keep them with cards.
/// [use] is not part of the lesson: it records that the day's scene was
/// played.
enum FlowStep { listen, notice, say, use, keep }

/// Reads a stored step name. The oldest saved days use game, story, chat and
/// review; they map onto the steps.
FlowStep? flowStepFromStored(String name) => switch (name) {
  'story' => FlowStep.listen,
  'game' => FlowStep.say,
  'chat' => FlowStep.use,
  'review' => FlowStep.keep,
  _ => FlowStep.values.asNameMap()[name],
};

/// The steps of a lesson. A day without notice content has no Notice step.
List<FlowStep> lessonSteps({required bool hasNotice}) => [
  for (final s in FlowStep.values)
    if (s != FlowStep.use && (s != FlowStep.notice || hasNotice)) s,
];

/// Whether the day's scene has been played.
bool scenePlayed(Set<FlowStep> done) => done.contains(FlowStep.use);

/// The first lesson step not yet done, in flow order, or null when all are
/// done.
FlowStep? nextStep(Set<FlowStep> done, {List<FlowStep>? steps}) {
  for (final step in steps ?? lessonSteps(hasNotice: true)) {
    if (!done.contains(step)) return step;
  }
  return null;
}

/// A step is unlocked once every earlier step of the lesson is done. A step
/// outside the lesson (the scene) needs every lesson step.
bool isStepUnlocked(
  FlowStep step,
  Set<FlowStep> done, {
  List<FlowStep>? steps,
}) {
  for (final earlier in steps ?? lessonSteps(hasNotice: true)) {
    if (earlier == step) return true;
    if (!done.contains(earlier)) return false;
  }
  return true;
}
