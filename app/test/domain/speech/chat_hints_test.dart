import 'package:flutter_test/flutter_test.dart';
import 'package:viaggio/domain/speech/chat_hints.dart';

void main() {
  group('hintFor', () {
    test('a chunk fades in: key word, then its start, then all of it', () {
      const p = 'Vorrei un caffè, per favore.';
      expect(hintFor(p, HintLevel.keyWord), 'Key word: favore');
      expect(hintFor(p, HintLevel.start), 'Start with: Vorrei…');
      expect(
        hintFor(p, HintLevel.full),
        'Try saying: Vorrei un caffè, per favore.',
      );
    });

    test('the key word is never part of the start', () {
      expect(hintFor('Vorrei un caffè', HintLevel.keyWord), 'Key word: caffè');
      expect(
        hintFor('Vorrei un caffè', HintLevel.start),
        'Start with: Vorrei…',
      );
    });

    test('placeholders and punctuation are not words', () {
      expect(hintFor('Mi chiamo ...', HintLevel.keyWord), 'Key word: chiamo');
      expect(hintFor('Mi chiamo ...', HintLevel.start), 'Start with: Mi…');
      expect(
        hintFor('Ciao, mi chiamo Sam.', HintLevel.start),
        'Start with: Ciao…',
      );
      expect(
        hintFor('Mi chiamo ...', HintLevel.full),
        'Try saying: Mi chiamo ...',
      );
    });

    test('a one-word phrase shows a few letters, then half, then all', () {
      expect(hintFor('Buongiorno!', HintLevel.keyWord), 'Starts with: B…');
      expect(hintFor('Buongiorno!', HintLevel.start), 'Starts with: Buong…');
      expect(hintFor('Buongiorno!', HintLevel.full), 'Try saying: Buongiorno!');
    });
  });

  group('HintLadder', () {
    test('repeated taps step up and stay at the full phrase', () {
      final h = HintLadder();
      expect(h.next('Vorrei un caffè'), 'Key word: caffè');
      expect(h.next('Vorrei un caffè'), 'Start with: Vorrei…');
      expect(h.next('Vorrei un caffè'), 'Try saying: Vorrei un caffè');
      expect(h.next('Vorrei un caffè'), 'Try saying: Vorrei un caffè');
    });

    test('reset (the learner spoke) starts again at the key word', () {
      final h = HintLadder()
        ..next('Vorrei un caffè')
        ..next('Vorrei un caffè');
      h.reset();
      expect(h.next('Vorrei un caffè'), 'Key word: caffè');
    });

    test('a new phrase starts at the key word', () {
      final h = HintLadder()
        ..next('Vorrei un caffè')
        ..next('Vorrei un caffè');
      expect(h.next('Il conto, per favore'), 'Key word: favore');
    });
  });

  group('matchedTargets', () {
    const phrases = ['Buongiorno!', 'Mi chiamo ...', 'Piacere!', 'Grazie!'];

    test('ticks every phrase a transcript says', () {
      expect(matchedTargets(['buongiorno', 'Ciao, mi chiamo Emre'], phrases), {
        0,
        1,
      });
    });

    test('nothing said, nothing ticked', () {
      expect(matchedTargets(const [], phrases), isEmpty);
      expect(matchedTargets(['come stai'], phrases), isEmpty);
    });

    test('the next phrase to hint is the first one not yet said', () {
      expect(nextUnsaid(phrases, {0, 2}), 'Mi chiamo ...');
      expect(nextUnsaid(phrases, {0, 1, 2, 3}), isNull);
    });
  });
}
