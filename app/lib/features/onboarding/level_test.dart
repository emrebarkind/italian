import '../../domain/curriculum/cefr.dart';

export '../../domain/curriculum/cefr.dart';

class LevelTestWord {
  const LevelTestWord(this.id, this.word, this.group, {this.isPseudo = false});

  final String id;
  final String word;

  /// 1 = very common (A1), 2 = A2, 3 = B1.
  final int group;

  /// An invented word that only looks Italian.
  final bool isPseudo;
}

/// 3 groups x 10 words; each group has exactly 2 pseudo-words.
const levelTestWords = <LevelTestWord>[
  // Group 1: very common A1 words.
  LevelTestWord('g1-ciao', 'ciao', 1),
  LevelTestWord('g1-casa', 'casa', 1),
  LevelTestWord('g1-gattoro', 'gattoro', 1, isPseudo: true),
  LevelTestWord('g1-acqua', 'acqua', 1),
  LevelTestWord('g1-pane', 'pane', 1),
  LevelTestWord('g1-grazie', 'grazie', 1),
  LevelTestWord('g1-amico', 'amico', 1),
  LevelTestWord('g1-pandice', 'pandice', 1, isPseudo: true),
  LevelTestWord('g1-mangiare', 'mangiare', 1),
  LevelTestWord('g1-famiglia', 'famiglia', 1),
  // Group 2: A2 words.
  LevelTestWord('g2-finestra', 'finestra', 2),
  LevelTestWord('g2-sprevare', 'sprevare', 2, isPseudo: true),
  LevelTestWord('g2-vicino', 'vicino', 2),
  LevelTestWord('g2-dimenticare', 'dimenticare', 2),
  LevelTestWord('g2-preoccupato', 'preoccupato', 2),
  LevelTestWord('g2-aspettare', 'aspettare', 2),
  LevelTestWord('g2-crondolo', 'crondolo', 2, isPseudo: true),
  LevelTestWord('g2-cucchiaio', 'cucchiaio', 2),
  LevelTestWord('g2-stanco', 'stanco', 2),
  LevelTestWord('g2-soldi', 'soldi', 2),
  // Group 3: B1 words.
  LevelTestWord('g3-nonostante', 'nonostante', 3),
  LevelTestWord('g3-scarpendere', 'scarpendere', 3, isPseudo: true),
  LevelTestWord('g3-sebbene', 'sebbene', 3),
  LevelTestWord('g3-raggiungere', 'raggiungere', 3),
  LevelTestWord('g3-affrontare', 'affrontare', 3),
  LevelTestWord('g3-scadenza', 'scadenza', 3),
  LevelTestWord('g3-rimpiangere', 'rimpiangere', 3),
  LevelTestWord('g3-infremire', 'infremire', 3, isPseudo: true),
  LevelTestWord('g3-soddisfatto', 'soddisfatto', 3),
  LevelTestWord('g3-ambiente', 'ambiente', 3),
];

const _groupSize = 10;
const _passThreshold = 7;

/// Scores answers given in test order, 10 per group. A group passes with at
/// least 7 known words, where every pseudo-word marked known cancels one
/// known real word. Groups must be passed in order: group 1 -> a1,
/// group 2 -> a2, group 3 -> b1; failing group 1 is a0.
Cefr scoreLevelTest(
  List<({String wordId, bool known, bool isPseudo})> answers,
) {
  const levels = [Cefr.a1, Cefr.a2, Cefr.b1];
  var level = Cefr.a0;
  for (var g = 0; g < levels.length; g++) {
    final start = g * _groupSize;
    if (answers.length < start + _groupSize) break;
    var score = 0;
    for (final a in answers.sublist(start, start + _groupSize)) {
      if (!a.known) continue;
      score += a.isPseudo ? -1 : 1;
    }
    if (score < _passThreshold) break;
    level = levels[g];
  }
  return level;
}
