/// The five steps of a day (spec §3): hear the words in a story, notice
/// the grammar, say the words and patterns, use them with Gatto, keep them
/// with cards.
enum FlowStep { listen, notice, say, use, keep }

/// Reads a stored step name. Days saved before the five-step lesson used
/// game, story, chat and review; they map onto the new steps.
FlowStep? flowStepFromStored(String name) => switch (name) {
  'story' => FlowStep.listen,
  'game' => FlowStep.say,
  'chat' => FlowStep.use,
  'review' => FlowStep.keep,
  _ => FlowStep.values.asNameMap()[name],
};

/// The steps of a day. A day without notice content has no Notice step.
List<FlowStep> stepsFor({required bool hasNotice}) => [
  for (final s in FlowStep.values)
    if (s != FlowStep.notice || hasNotice) s,
];

/// The first step not yet done, in flow order, or null when all are done.
FlowStep? nextStep(
  Set<FlowStep> done, {
  List<FlowStep> steps = FlowStep.values,
}) {
  for (final step in steps) {
    if (!done.contains(step)) return step;
  }
  return null;
}

/// A step is unlocked once every earlier step of the day is done.
bool isStepUnlocked(
  FlowStep step,
  Set<FlowStep> done, {
  List<FlowStep> steps = FlowStep.values,
}) {
  for (final earlier in steps) {
    if (earlier == step) return true;
    if (!done.contains(earlier)) return false;
  }
  return true;
}
