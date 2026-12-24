import 'models.dart';

/// A word of a story's surface text: characters [start, end).
typedef StoryToken = ({int start, int end, String text});

/// Letters and digits, with inner apostrophes kept (`c'è`, `dell'arte`).
final RegExp _word = RegExp(
  r"[\p{L}\p{N}]+(?:['’][\p{L}\p{N}]+)*",
  unicode: true,
);

/// Every word of [text], in order. Narration karaoke and word taps both
/// count words this way, so a word index means the same thing to both.
List<StoryToken> storyTokens(String text) => [
  for (final m in _word.allMatches(text))
    (start: m.start, end: m.end, text: m[0]!),
];

/// Character offsets where each sentence starts; kept identical to
/// `sentenceStartsOf` in cms/schemaTypes/storyBody.ts (shared fixture
/// storySentences.fixture.json). A sentence ends after a run of . ! ? … and
/// any closing quotes or brackets, when what follows (after spaces) is an
/// uppercase letter, a digit, an opening quote or bracket, or the end. A
/// lowercase continuation (a dialogue tag, an ellipsis mid-sentence) never
/// ends one, nor do the dots of Mr. Mrs. Ms. Dr. St. Sig. Prof.
List<int> sentenceStarts(String text) {
  final starts = <int>[];
  int skipSpace(int j) {
    while (j < text.length && text[j].trim().isEmpty) {
      j++;
    }
    return j;
  }

  var i = skipSpace(0);
  if (i < text.length) starts.add(i);
  while (i < text.length) {
    if (!_terminator.hasMatch(text[i])) {
      i++;
      continue;
    }
    final runStart = i;
    while (i < text.length && _terminator.hasMatch(text[i])) {
      i++;
    }
    while (i < text.length && _closer.hasMatch(text[i])) {
      i++;
    }
    // A terminator inside a word or number (2.50) is not an end.
    if (i < text.length && text[i].trim().isNotEmpty) continue;
    if (_singleDot.hasMatch(text.substring(runStart, i))) {
      final word = _lastWord
          .firstMatch(text.substring(0, runStart))
          ?.group(1)
          ?.toLowerCase();
      if (word != null && _abbreviations.contains(word)) continue;
    }
    final next = skipSpace(i);
    if (next >= text.length) break;
    final ch = text[next];
    if (_upper.hasMatch(ch) || _digit.hasMatch(ch) || _opener.hasMatch(ch)) {
      starts.add(next);
    }
    i = next;
  }
  return starts;
}

final _terminator = RegExp('[.!?…]');
final _closer = RegExp('["\'”’»)\\]]');
final _opener = RegExp('["\'“‘«(\\[]');
final _upper = RegExp(r'\p{Lu}', unicode: true);
final _digit = RegExp(r'\p{N}', unicode: true);
final _singleDot = RegExp('^\\.["\')\\]]*\$');
final _lastWord = RegExp(r'(\p{L}+)$', unicode: true);

/// Abbreviations whose dot never ends a sentence; kept identical to
/// cms/schemaTypes/storyBody.ts.
const _abbreviations = {'mr', 'mrs', 'ms', 'dr', 'st', 'sig', 'prof'};

/// Each sentence as [start, end): from its start to the next one's (so the
/// space after a sentence belongs to it).
List<({int start, int end})> sentenceRanges(String text) {
  final starts = sentenceStarts(text);
  return [
    for (var i = 0; i < starts.length; i++)
      (
        start: starts[i],
        end: i + 1 < starts.length ? starts[i + 1] : text.length,
      ),
  ];
}

/// Index of the sentence holding [offset], given [starts] from
/// [sentenceStarts]: the last one that starts at or before it.
int sentenceAt(List<int> starts, int offset) {
  var index = 0;
  for (var i = 0; i < starts.length; i++) {
    if (starts[i] <= offset) index = i;
  }
  return index;
}

/// Accent folds, kept identical to `ACCENT_FOLD` in cms storyBody.ts.
const Map<String, String> _accentFold = {
  'à': 'a', 'á': 'a', 'â': 'a', 'ã': 'a', 'ä': 'a', 'å': 'a', //
  'è': 'e', 'é': 'e', 'ê': 'e', 'ë': 'e', //
  'ì': 'i', 'í': 'i', 'î': 'i', 'ï': 'i', //
  'ò': 'o', 'ó': 'o', 'ô': 'o', 'õ': 'o', 'ö': 'o', //
  'ù': 'u', 'ú': 'u', 'û': 'u', 'ü': 'u', //
  'ç': 'c', 'ñ': 'n', 'ý': 'y', 'ÿ': 'y', '’': "'",
};

/// What a story sentence and its editor entry are compared by: lower case,
/// accents and curly apostrophes folded, punctuation dropped, words joined
/// by one space. Same as `sentenceKey` in cms storyBody.ts (shared fixture
/// cms/schemaTypes/storySentences.fixture.json).
String sentenceKey(String text) {
  final folded = text
      .toLowerCase()
      .split('')
      .map((c) => _accentFold[c] ?? c)
      .join();
  return [for (final m in _word.allMatches(folded)) m[0]!].join(' ');
}

/// The editor's English for [sentence], from the story's sentence list.
/// Null when no entry matches: the app never guesses a translation.
String? storySentenceEnglish(String sentence, List<StorySentence> sentences) {
  final key = sentenceKey(sentence);
  if (key.isEmpty) return null;
  for (final s in sentences) {
    if (sentenceKey(s.italian) == key) return s.english;
  }
  return null;
}

String _fold(String word) => word.toLowerCase().replaceAll('’', "'");

List<String> _words(String text) => [
  for (final t in storyTokens(text)) _fold(t.text),
];

/// One of the day's patterns found in the story at characters [start, end).
typedef StoryChunk = ({int start, int end, LessonPattern pattern});

/// Every place a day pattern appears in the story, matched word by word
/// (case and punctuation ignored), in pattern order.
List<StoryChunk> findChunks(String text, List<LessonPattern> patterns) {
  final tokens = storyTokens(text);
  final words = [for (final t in tokens) _fold(t.text)];
  final chunks = <StoryChunk>[];
  for (final p in patterns) {
    final target = _words(p.italian);
    if (target.isEmpty) continue;
    for (var i = 0; i + target.length <= words.length; i++) {
      var match = true;
      for (var j = 0; j < target.length && match; j++) {
        match = words[i + j] == target[j];
      }
      if (match) {
        chunks.add((
          start: tokens[i].start,
          end: tokens[i + target.length - 1].end,
          pattern: p,
        ));
      }
    }
  }
  return chunks;
}

/// The chunk that holds the character at [offset]; the longest when
/// several do.
StoryChunk? chunkAt(List<StoryChunk> chunks, int offset) {
  StoryChunk? best;
  for (final c in chunks) {
    if (c.start <= offset && offset < c.end) {
      if (best == null || c.end - c.start > best.end - best.start) best = c;
    }
  }
  return best;
}

/// The first day pattern that uses [word] (case ignored).
LessonPattern? patternWithWord(List<LessonPattern> patterns, String word) {
  final w = _fold(word);
  for (final p in patterns) {
    if (_words(p.italian).contains(w)) return p;
  }
  return null;
}

/// The day pattern that is exactly [sentence], word for word: its English is
/// a translation of that one sentence.
LessonPattern? sentencePattern(String sentence, List<LessonPattern> patterns) {
  final words = _words(sentence);
  if (words.isEmpty) return null;
  for (final p in patterns) {
    final target = _words(p.italian);
    if (target.length != words.length) continue;
    var same = true;
    for (var i = 0; i < words.length && same; i++) {
      same = words[i] == target[i];
    }
    if (same) return p;
  }
  return null;
}

/// The day word whose Italian is exactly [surface] (case ignored). Only a
/// whole match counts: "per" is not "per favore".
Word? wordBySurface(List<Word> words, String surface) {
  final s = _fold(surface);
  for (final w in words) {
    if (_fold(w.italian.trim()) == s) return w;
  }
  return null;
}
