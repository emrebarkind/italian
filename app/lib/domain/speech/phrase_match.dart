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

/// True when [heard] says [expected] closely enough for a beginner: at least
/// 60% of the expected words are there (a misheard name still passes).
bool phraseMatches(String heard, String expected) {
  final want = speechWords(expected);
  final got = speechWords(heard).toSet();
  if (want.isEmpty || got.isEmpty) return false;
  final hits = want.where(got.contains).length;
  return hits / want.length >= 0.6;
}
