import 'package:flutter_test/flutter_test.dart';
import 'package:viaggio/features/onboarding/level_test.dart';

typedef Answers = List<({String wordId, bool known, bool isPseudo})>;

/// Builds answers from [levelTestWords]; [knowReal] real words and
/// [knowPseudo] pseudo words per group are answered "known".
Answers build(List<int> knowReal, List<int> knowPseudo) {
  final out = <({String wordId, bool known, bool isPseudo})>[];
  for (var g = 0; g < 3; g++) {
    var r = 0, p = 0;
    for (final w in levelTestWords.where((w) => w.group == g + 1)) {
      if (w.isPseudo) {
        out.add((wordId: w.id, known: p++ < knowPseudo[g], isPseudo: true));
      } else {
        out.add((wordId: w.id, known: r++ < knowReal[g], isPseudo: false));
      }
    }
  }
  return out;
}

void main() {
  test('word list is 3 groups x 10 with exactly 2 pseudo words each', () {
    expect(levelTestWords, hasLength(30));
    for (final g in [1, 2, 3]) {
      final ws = levelTestWords.where((w) => w.group == g).toList();
      expect(ws, hasLength(10));
      expect(ws.where((w) => w.isPseudo), hasLength(2));
    }
    expect(levelTestWords.map((w) => w.id).toSet(), hasLength(30));
  });

  test('knowing nothing is a0', () {
    expect(scoreLevelTest(build([0, 0, 0], [0, 0, 0])), Cefr.a0);
    expect(scoreLevelTest(const []), Cefr.a0);
  });

  test('thresholds map groups to levels', () {
    expect(scoreLevelTest(build([8, 0, 0], [0, 0, 0])), Cefr.a1);
    expect(scoreLevelTest(build([8, 8, 0], [0, 0, 0])), Cefr.a2);
    expect(scoreLevelTest(build([8, 8, 8], [0, 0, 0])), Cefr.b1);
    expect(scoreLevelTest(build([7, 0, 0], [0, 0, 0])), Cefr.a1);
    expect(scoreLevelTest(build([6, 0, 0], [0, 0, 0])), Cefr.a0);
  });

  test('each pseudo word marked known lowers the score', () {
    // 8 real known passes (>=7); 8 known minus 1 pseudo = 7 still passes,
    // minus 2 pseudo = 6 fails.
    expect(scoreLevelTest(build([8, 0, 0], [1, 0, 0])), Cefr.a1);
    expect(scoreLevelTest(build([8, 0, 0], [2, 0, 0])), Cefr.a0);
    expect(scoreLevelTest(build([7, 0, 0], [1, 0, 0])), Cefr.a0);
  });

  test('a later group cannot lift a failed earlier group', () {
    expect(scoreLevelTest(build([0, 8, 8], [0, 0, 0])), Cefr.a0);
    expect(scoreLevelTest(build([8, 0, 8], [0, 0, 0])), Cefr.a1);
  });
}
