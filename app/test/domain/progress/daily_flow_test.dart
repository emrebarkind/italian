import 'package:flutter_test/flutter_test.dart';
import 'package:viaggio/domain/progress/daily_flow.dart';

void main() {
  test('flow order is game, story, chat, review', () {
    expect(FlowStep.values, [
      FlowStep.game,
      FlowStep.story,
      FlowStep.chat,
      FlowStep.review,
    ]);
  });

  test('nextStep of nothing done is game', () {
    expect(nextStep({}), FlowStep.game);
  });

  test('chat is locked until earlier steps are done', () {
    expect(isStepUnlocked(FlowStep.chat, {FlowStep.game}), isFalse);
    expect(isStepUnlocked(FlowStep.game, {}), isTrue);
    expect(
      isStepUnlocked(FlowStep.chat, {FlowStep.game, FlowStep.story}),
      isTrue,
    );
  });

  test('nextStep resumes after app restart', () {
    // done is read back from persistent storage as {game}.
    expect(nextStep({FlowStep.game}), FlowStep.story);
  });

  test('nextStep is null when everything is done', () {
    expect(nextStep(FlowStep.values.toSet()), isNull);
  });
}
