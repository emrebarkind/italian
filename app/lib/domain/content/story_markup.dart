import 'package:meta/meta.dart';

/// A piece of story text: either plain prose or a tappable vocabulary word.
@immutable
sealed class StorySegment {
  const StorySegment();
}

@immutable
final class TextSegment extends StorySegment {
  const TextSegment(this.text);
  final String text;

  @override
  bool operator ==(Object other) => other is TextSegment && other.text == text;

  @override
  int get hashCode => text.hashCode;

  @override
  String toString() => 'TextSegment($text)';
}

@immutable
final class WordSegment extends StorySegment {
  const WordSegment(this.wordId, this.surface);
  final String wordId;
  final String surface;

  @override
  bool operator ==(Object other) =>
      other is WordSegment &&
      other.wordId == wordId &&
      other.surface == surface;

  @override
  int get hashCode => Object.hash(wordId, surface);

  @override
  String toString() => 'WordSegment($wordId, $surface)';
}

final RegExp _marker = RegExp(r'\[\[([^\[\]|]+)\|([^\[\]|]+)\]\]');

/// Parses `[[wordId|surface]]` markers. Anything that is not a well-formed
/// marker (unterminated, no separator) is kept as plain text.
List<StorySegment> parseStoryMarkup(String body) {
  final segments = <StorySegment>[];
  var cursor = 0;
  for (final m in _marker.allMatches(body)) {
    if (m.start > cursor) {
      segments.add(TextSegment(body.substring(cursor, m.start)));
    }
    segments.add(WordSegment(m.group(1)!, m.group(2)!));
    cursor = m.end;
  }
  if (cursor < body.length) segments.add(TextSegment(body.substring(cursor)));
  return segments;
}
