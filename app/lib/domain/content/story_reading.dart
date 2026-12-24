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
