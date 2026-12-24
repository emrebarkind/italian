import 'package:flutter_test/flutter_test.dart';
import 'package:viaggio/domain/content/models.dart';
import 'package:viaggio/domain/speech/speaking_ladder.dart';

void main() {
  test('each pattern climbs listen, shadow, anticipate, make it yours', () {
    expect(ladderSteps(2), [
      const LadderStep(0, LadderRung.listen),
      const LadderStep(0, LadderRung.shadow),
      const LadderStep(0, LadderRung.anticipate),
      const LadderStep(0, LadderRung.makeItYours),
      const LadderStep(1, LadderRung.listen),
      const LadderStep(1, LadderRung.shadow),
      const LadderStep(1, LadderRung.anticipate),
      const LadderStep(1, LadderRung.makeItYours),
    ]);
    expect(ladderSteps(0), isEmpty);
  });

  test('make it yours asks for the variant when the content has one', () {
    const v = LessonPattern(
      italian: 'Vorrei un cornetto.',
      english: 'I would like a croissant.',
    );
    const p = LessonPattern(
      italian: 'Vorrei un caffè.',
      english: 'I would like a coffee.',
      variant: v,
    );
    final ask = makeItYours(p);
    expect(ask.target, same(v));
    expect(ask.textHidden, isFalse);
  });

  test('without a variant it repeats the anticipate rung, text hidden', () {
    const p = LessonPattern(italian: 'Piacere!', english: 'Nice to meet you!');
    final ask = makeItYours(p);
    expect(ask.target, same(p));
    expect(ask.textHidden, isTrue);
  });

  test('feedback is friendly, never a score', () {
    expect(speakingFeedback(matched: true), 'Got it');
    expect(speakingFeedback(matched: false), 'Close! Listen once more.');
  });

  test('the countdown before speaking is 2.5 seconds', () {
    expect(anticipateCountdown, const Duration(milliseconds: 2500));
  });

  test('speaking evidence is the share of scored attempts that matched', () {
    final tally = SpeakingTally();
    expect(tally.score, isNull);
    tally
      ..add(matched: true)
      ..add(matched: false)
      ..add(matched: true)
      ..add(matched: true);
    expect(tally.scored, 4);
    expect(tally.score, 0.75);
  });
}
