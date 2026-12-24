/// Words of [s] without case, accents or punctuation.
List<String> speechWords(String s) {
  const accents = {
    'à': 'a', 'á': 'a', 'è': 'e', 'é': 'e', 'ì': 'i', 'í': 'i', //
    'ò': 'o', 'ó': 'o', 'ù': 'u', 'ú': 'u',
  };
  final lower = s.toLowerCase().split('').map((c) => accents[c] ?? c).join();
  return lower
      .replaceAll(RegExp(r"[^a-z0-9' ]"), ' ')
      .split(RegExp(r'\s+'))
      .where((w) => w.isNotEmpty)
      .toList();
}

/// Numbers a transcript may write as digits. "1" can be un, uno or una.
const _digits = {
  '2': 'due', '3': 'tre', '4': 'quattro', '5': 'cinque', '6': 'sei', //
  '7': 'sette', '8': 'otto', '9': 'nove', '10': 'dieci',
};

/// Tokens to compare: apostrophes split words, because "un'arena" and
/// "un arena" sound the same and a transcript may write either.
List<String> _tokens(String s) => [
  for (final w in speechWords(s.replaceAll(RegExp("['’‘]"), ' ')))
    _digits[w] ?? w,
];

/// The tokens of [expected]; null stands for a name (a capitalized word
/// inside a sentence), which speech recognition often mishears.
List<String?> _wanted(String expected) {
  final out = <String?>[];
  var sentenceStart = true;
  for (final raw in expected.split(RegExp(r'\s+'))) {
    final tokens = _tokens(raw);
    if (tokens.isNotEmpty) {
      final name =
          !sentenceStart && RegExp(r'^\p{Lu}', unicode: true).hasMatch(raw);
      out.addAll(name ? [for (final _ in tokens) null] : tokens);
      sentenceStart = false;
    }
    if (RegExp(r'[.!?…]$').hasMatch(raw)) sentenceStart = true;
  }
  return out;
}

bool _sameWord(String? want, String got) =>
    want == null ||
    want == got ||
    (got == '1' && const {'un', 'uno', 'una'}.contains(want));

/// True when [heard] says [expected]: every word, in order, in its right
/// form. It may sit inside a longer answer. Case, accents, punctuation and
/// misheard names are ignored; a wrong ending, article or verb is not, so a
/// learner's mistake is never called correct.
bool phraseMatches(String heard, String expected) {
  final want = _wanted(expected);
  final got = _tokens(heard);
  if (want.isEmpty) return false;
  for (var at = 0; at + want.length <= got.length; at++) {
    // "Non ho comprato" is not "Ho comprato".
    if (at > 0 && got[at - 1] == 'non') continue;
    var same = true;
    for (var i = 0; i < want.length && same; i++) {
      same = _sameWord(want[i], got[at + i]);
    }
    if (same) return true;
  }
  return false;
}

/// Shows the learner the words that were heard, or null for silence.
String? heardLine(String? heard) {
  final said = heard?.trim() ?? '';
  return said.isEmpty ? null : 'I heard: “$said”';
}
