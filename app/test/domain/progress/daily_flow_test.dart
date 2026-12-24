import 'package:flutter_test/flutter_test.dart';
import 'package:viaggio/domain/progress/daily_flow.dart';

void main() {
  test('stored steps keep their names and order', () {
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

  test('the lesson is listen, notice, say, keep', () {
    expect(lessonSteps(hasNotice: true), [
      FlowStep.listen,
      FlowStep.notice,
      FlowStep.say,
      FlowStep.keep,
    ]);
  });

  test('a day without notice content skips the notice step', () {
    final steps = lessonSteps(hasNotice: false);
    expect(steps, [FlowStep.listen, FlowStep.say, FlowStep.keep]);
    expect(
      isStepUnlocked(FlowStep.say, {FlowStep.listen}, steps: steps),
      isTrue,
    );
    expect(nextStep({FlowStep.listen}, steps: steps), FlowStep.say);
  });

  test('nextStep resumes after app restart', () {
    expect(nextStep({FlowStep.listen}), FlowStep.notice);
  });

  test('nextStep is null when the lesson is done', () {
    expect(nextStep(lessonSteps(hasNotice: true).toSet()), isNull);
  });

  test('Keep follows Say', () {
    const done = {FlowStep.listen, FlowStep.notice, FlowStep.say};
    expect(nextStep(done), FlowStep.keep);
    expect(isStepUnlocked(FlowStep.keep, done), isTrue);
  });

  test('an unfinished day with the scene played still offers Keep', () {
    const done = {FlowStep.listen, FlowStep.notice, FlowStep.say, FlowStep.use};
    expect(nextStep(done), FlowStep.keep);
    expect(isStepUnlocked(FlowStep.keep, done), isTrue);
  });

  test('the scene unlocks once every lesson step is done', () {
    const done = {FlowStep.listen, FlowStep.notice, FlowStep.say};
    expect(isStepUnlocked(FlowStep.use, done), isFalse);
    expect(isStepUnlocked(FlowStep.use, {...done, FlowStep.keep}), isTrue);
  });

  test('use means the scene was played', () {
    expect(scenePlayed({FlowStep.use}), isTrue);
    expect(scenePlayed({FlowStep.keep}), isFalse);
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
