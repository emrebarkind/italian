enum FlowStep { game, story, chat, review }

/// The first step not yet done, in flow order, or null when all are done.
FlowStep? nextStep(Set<FlowStep> done) {
  for (final step in FlowStep.values) {
    if (!done.contains(step)) return step;
  }
  return null;
}

/// A step is unlocked once every earlier step is done.
bool isStepUnlocked(FlowStep step, Set<FlowStep> done) {
  for (final earlier in FlowStep.values) {
    if (earlier == step) return true;
    if (!done.contains(earlier)) return false;
  }
  return true;
}
