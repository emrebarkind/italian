import 'models.dart';

String _spoken(String s) => s
    .toLowerCase()
    .replaceAll(RegExp(r'^[^\p{L}\p{N}]+|[^\p{L}\p{N}]+$', unicode: true), '')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

/// The recording of a day word that says exactly [text] (case, spacing and
/// end punctuation aside; the article counts), or null. Patterns without
/// one are voiced by the server (`voicePattern`).
String? exactWordAudio(String text, List<Word> words) {
  final want = _spoken(text);
  for (final w in words) {
    final said = w.article == null ? w.italian : '${w.article} ${w.italian}';
    if (w.audioUrl != null && _spoken(said) == want) return w.audioUrl;
  }
  return null;
}
