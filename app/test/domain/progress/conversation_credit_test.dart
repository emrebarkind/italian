import 'package:flutter_test/flutter_test.dart';
import 'package:viaggio/domain/progress/conversation_credit.dart';

void main() {
  test('a scene counts once the learner spoke three times', () {
    // A time-up, a drop and leaving are all "not ended by the Director".
    expect(sceneCountsAsPlayed(endedByDirector: false, learnerTurns: 0), false);
    expect(sceneCountsAsPlayed(endedByDirector: false, learnerTurns: 2), false);
    expect(sceneCountsAsPlayed(endedByDirector: false, learnerTurns: 3), true);
  });

  test('a scene the Director ended counts, however short', () {
    expect(sceneCountsAsPlayed(endedByDirector: true, learnerTurns: 1), true);
  });

  test('a conversation keeps the streak only with no lesson to play', () {
    expect(conversationKeepsStreak(learnerTurns: 3, lessonToPlay: false), true);
    expect(
      conversationKeepsStreak(learnerTurns: 2, lessonToPlay: false),
      false,
    );
    expect(conversationKeepsStreak(learnerTurns: 3, lessonToPlay: true), false);
  });
}
