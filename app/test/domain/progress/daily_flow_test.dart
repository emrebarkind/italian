import 'package:flutter_test/flutter_test.dart';
import 'package:viaggio/domain/progress/daily_flow.dart';

void main() {
  test('flow order is listen, notice, say, use, keep', () {
    expect(FlowStep.values, [
      FlowStep.listen,
      FlowStep.notice,
      FlowStep.say,
      FlowStep.use,
      FlowStep.keep,
    ]);
  });

  test('nextStep of nothing done is listen', () {
    expect(nextStep({}), FlowStep.listen);
  });

  test('a step is locked until earlier steps are done', () {
    expect(isStepUnlocked(FlowStep.say, {FlowStep.listen}), isFalse);
    expect(isStepUnlocked(FlowStep.listen, {}), isTrue);
    expect(
      isStepUnlocked(FlowStep.say, {FlowStep.listen, FlowStep.notice}),
      isTrue,
    );
  });

  test('a day without notice content skips the notice step', () {
    final steps = stepsFor(hasNotice: false);
    expect(steps, isNot(contains(FlowStep.notice)));
    expect(
      isStepUnlocked(FlowStep.say, {FlowStep.listen}, steps: steps),
      isTrue,
    );
    expect(nextStep({FlowStep.listen}, steps: steps), FlowStep.say);
    expect(stepsFor(hasNotice: true), FlowStep.values);
  });

  test('nextStep resumes after app restart', () {
    expect(nextStep({FlowStep.listen}), FlowStep.notice);
  });

  test('nextStep is null when everything is done', () {
    expect(nextStep(FlowStep.values.toSet()), isNull);
  });

  test('old stored step names map to the new steps', () {
    expect(flowStepFromStored('story'), FlowStep.listen);
    expect(flowStepFromStored('game'), FlowStep.say);
    expect(flowStepFromStored('chat'), FlowStep.use);
    expect(flowStepFromStored('review'), FlowStep.keep);
    for (final s in FlowStep.values) {
      expect(flowStepFromStored(s.name), s);
    }
    expect(flowStepFromStored('unknown'), isNull);
  });
}
