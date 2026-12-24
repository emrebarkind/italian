import 'phrase_match.dart';

/// How much of a target phrase a chat hint gives away. Each tap of the hint
/// button shows a little more, so the learner does the remembering.
enum HintLevel { keyWord, start, full }

final _letter = RegExp(r'\p{L}', unicode: true);
final _edgePunctuation = RegExp(
  r'^[^\p{L}\p{N}]+|[^\p{L}\p{N}]+$',
  unicode: true,
);

/// The words of [phrase], without placeholders ("...") and edge punctuation.
List<String> _words(String phrase) => [
  for (final w in phrase.split(RegExp(r'\s+')))
    if (_letter.hasMatch(w)) w.replaceAll(_edgePunctuation, ''),
];

/// The hint line for [phrase] at [level]:
///
/// * key word: the longest word that is not in the start ("Key word:
///   caffè"); a one-word phrase shows its first letter.
/// * start: the first third of the words ("Start with: Vorrei…"); a
///   one-word phrase shows its first half.
/// * full: the phrase as written.
String hintFor(String phrase, HintLevel level) {
  final words = _words(phrase);
  if (level == HintLevel.full || words.isEmpty) return 'Try saying: $phrase';
  if (words.length == 1) {
    final w = words.single;
    final shown = level == HintLevel.keyWord ? 1 : (w.length + 1) ~/ 2;
    return 'Starts with: ${w.substring(0, shown)}…';
  }
  final startCount = (words.length ~/ 3).clamp(1, words.length - 1);
  if (level == HintLevel.start) {
    return 'Start with: ${words.take(startCount).join(' ')}…';
  }
  var key = words[startCount];
  for (final w in words.skip(startCount + 1)) {
    if (w.length > key.length) key = w;
  }
  return 'Key word: $key';
}

/// The chat hint button: each tap on the same phrase goes one level up
/// (key word, start, full) and stays at full. [reset] when the learner
/// speaks; a different phrase also starts again at the key word.
class HintLadder {
  String? _phrase;
  int _level = -1;

  String next(String phrase) {
    if (phrase != _phrase) {
      _phrase = phrase;
      _level = -1;
    }
    if (_level < HintLevel.values.length - 1) _level++;
    return hintFor(phrase, HintLevel.values[_level]);
  }

  void reset() {
    _phrase = null;
    _level = -1;
  }
}

/// Indexes of the [phrases] some transcript says (see [phraseMatches]).
Set<int> matchedTargets(Iterable<String> transcripts, List<String> phrases) => {
  for (var i = 0; i < phrases.length; i++)
    if (transcripts.any((t) => phraseMatches(t, phrases[i]))) i,
};

/// The first phrase not yet said, or null when every one was.
String? nextUnsaid(List<String> phrases, Set<int> said) {
  for (var i = 0; i < phrases.length; i++) {
    if (!said.contains(i)) return phrases[i];
  }
  return null;
}
