import 'package:flutter_test/flutter_test.dart';
import 'package:viaggio/features/story/narration_controller.dart';

import '../../support/fakes.dart';

void main() {
  const text = 'One. Two two! Three three three? Four';

  test('sentence starts split on . ! ?', () {
    expect(sentenceStarts(text), [0, 5, 14, 33]);
    expect(sentenceStarts(''), isEmpty);
    expect(sentenceStarts('No end'), [0]);
  });

  test('emits the third sentence at its aligned time', () async {
    final player = FakeNarrationPlayer();
    final c = NarrationController(
      player: player,
      text: text,
      alignment: const [
        (charStart: 0, startSec: 0.0),
        (charStart: 5, startSec: 1.5),
        (charStart: 14, startSec: 3.0),
        (charStart: 33, startSec: 6.0),
      ],
    );
    final seen = <int>[];
    final sub = c.currentSentenceIndex.listen(seen.add);
    for (final ms in [0, 500, 1600, 2900, 3000, 4500, 6000]) {
      player.positions.add(Duration(milliseconds: ms));
      await Future<void>.delayed(Duration.zero);
    }
    expect(seen, [0, 1, 2, 3]);
    await sub.cancel();
    await c.dispose();
  });

  test('interpolates between sparse alignment points', () async {
    final c = NarrationController(
      player: FakeNarrationPlayer(),
      text: text,
      alignment: const [
        (charStart: 0, startSec: 0.0),
        (charStart: 33, startSec: 10.0),
      ],
    );
    // Sentence 2 starts at char 14 -> 14/33*10 = 4.24s.
    expect(c.sentenceIndexAt(const Duration(seconds: 4)), 1);
    expect(c.sentenceIndexAt(const Duration(milliseconds: 4300)), 2);
    await c.dispose();
  });

  test('speed is limited to 0.75, 0.85 and 1.0', () async {
    final player = FakeNarrationPlayer();
    final c = NarrationController(player: player, text: text, alignment: null);
    expect(c.speed, 1.0);
    await c.setSpeed(0.75);
    expect(c.speed, 0.75);
    expect(player.speed, 0.75);
    await c.setSpeed(0.85);
    expect(player.speed, 0.85);
    expect(() => c.setSpeed(1.5), throwsArgumentError);
    await c.dispose();
  });

  test('the speed control cycles 1 -> 0.75 -> 0.85 -> 1', () async {
    final player = FakeNarrationPlayer();
    final c = NarrationController(player: player, text: text, alignment: null);
    final seen = <double>[c.speed];
    for (var i = 0; i < 3; i++) {
      seen.add(await c.cycleSpeed());
    }
    expect(seen, [1.0, 0.75, 0.85, 1.0]);
    expect(player.calls.where((x) => x.startsWith('speed:')), [
      'speed:0.75',
      'speed:0.85',
      'speed:1.0',
    ]);
    await c.dispose();
  });

  group('word karaoke', () {
    // Words: One(0) Two(5) two(9) Three(14) three(20) three(26) Four(33).
    const perWord = [
      (charStart: 0, startSec: 0.0),
      (charStart: 5, startSec: 1.0),
      (charStart: 9, startSec: 1.5),
      (charStart: 14, startSec: 2.0),
      (charStart: 20, startSec: 2.5),
      (charStart: 26, startSec: 3.0),
      (charStart: 33, startSec: 4.0),
    ];

    test('the word index follows the aligned word starts', () async {
      final player = FakeNarrationPlayer();
      final c = NarrationController(
        player: player,
        text: text,
        alignment: perWord,
      );
      expect(c.wordIndexAt(Duration.zero), 0);
      expect(c.wordIndexAt(const Duration(milliseconds: 1499)), 1);
      expect(c.wordIndexAt(const Duration(milliseconds: 1500)), 2);
      expect(c.wordIndexAt(const Duration(seconds: 9)), 6);
      final seen = <int>[];
      final sub = c.currentWordIndex.listen(seen.add);
      for (final ms in [0, 400, 1000, 1200, 2100, 2600, 4100]) {
        player.positions.add(Duration(milliseconds: ms));
        await Future<void>.delayed(Duration.zero);
      }
      expect(seen, [0, 1, 3, 4, 6]);
      await sub.cancel();
      await c.dispose();
    });

    test('sparse alignment is interpolated per word', () async {
      final c = NarrationController(
        player: FakeNarrationPlayer(),
        text: text,
        alignment: const [
          (charStart: 0, startSec: 0.0),
          (charStart: 33, startSec: 3.3),
        ],
      );
      // "Three" (char 14) starts at 1.4 s.
      expect(c.wordIndexAt(const Duration(milliseconds: 1390)), 2);
      expect(c.wordIndexAt(const Duration(milliseconds: 1410)), 3);
      await c.dispose();
    });

    test('without alignment no word is emitted', () async {
      final player = FakeNarrationPlayer();
      final c = NarrationController(
        player: player,
        text: text,
        alignment: null,
      );
      final seen = <int>[];
      final sub = c.currentWordIndex.listen(seen.add);
      player.positions.add(const Duration(seconds: 2));
      await Future<void>.delayed(Duration.zero);
      expect(seen, isEmpty);
      expect(c.hasAlignment, isFalse);
      await sub.cancel();
      await c.dispose();
    });
  });

  group('seeking by sentence', () {
    const url = 'https://x/story.mp3';
    NarrationController make(FakeNarrationPlayer player) => NarrationController(
      player: player,
      text: text,
      alignment: const [
        (charStart: 0, startSec: 0.0),
        (charStart: 5, startSec: 1.5),
        (charStart: 14, startSec: 3.0),
        (charStart: 33, startSec: 6.0),
      ],
    );

    test('replay seeks to the start of the sentence being read', () async {
      final player = FakeNarrationPlayer();
      final c = make(player);
      await c.play(url);
      player.positions.add(const Duration(milliseconds: 4500));
      await Future<void>.delayed(Duration.zero);
      player.calls.clear();
      await c.replaySentence(url);
      expect(player.calls, ['seek:3000', 'play']);
      await c.dispose();
    });

    test('play from a sentence loads once, seeks and plays', () async {
      final player = FakeNarrationPlayer();
      final c = make(player);
      await c.playFromSentence(1, url);
      expect(player.calls, ['load:$url', 'speed:1.0', 'seek:1500', 'play']);
      expect(c.sentenceStart(3), const Duration(seconds: 6));
      expect(c.sentenceStart(9), isNull);
      await c.dispose();
    });

    test('without alignment there is nothing to seek to', () async {
      final player = FakeNarrationPlayer();
      final c = NarrationController(
        player: player,
        text: text,
        alignment: null,
      );
      expect(c.sentenceStart(0), isNull);
      await c.replaySentence(url);
      expect(player.calls.where((x) => x.startsWith('seek')), isEmpty);
      await c.dispose();
    });
  });

  test('without alignment no sentence is emitted', () async {
    final player = FakeNarrationPlayer();
    final c = NarrationController(player: player, text: text, alignment: null);
    final seen = <int>[];
    final sub = c.currentSentenceIndex.listen(seen.add);
    player.positions.add(const Duration(seconds: 2));
    await Future<void>.delayed(Duration.zero);
    expect(seen, isEmpty);
    await sub.cancel();
    await c.dispose();
  });
}
