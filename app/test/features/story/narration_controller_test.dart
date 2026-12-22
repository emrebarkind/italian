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

  test('speed is limited to 0.75 and 1.0', () async {
    final player = FakeNarrationPlayer();
    final c = NarrationController(player: player, text: text, alignment: null);
    expect(c.speed, 1.0);
    await c.setSpeed(0.75);
    expect(c.speed, 0.75);
    expect(player.speed, 0.75);
    expect(() => c.setSpeed(1.5), throwsArgumentError);
    await c.dispose();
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
