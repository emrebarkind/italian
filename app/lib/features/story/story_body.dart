import 'package:material_ui/material_ui.dart';

import '../../app/region_palette.dart';
import '../../domain/content/models.dart';
import '../../domain/content/story_markup.dart';
import 'narration_controller.dart';

/// The story's plain text as the narrator reads it (markers resolved to the
/// surface forms). Sentence offsets and alignment refer to this string.
String storySurfaceText(List<StorySegment> segments) => segments
    .map(
      (s) => switch (s) {
        TextSegment(:final text) => text,
        WordSegment(:final surface) => surface,
      },
    )
    .join();

final _leadingToken = RegExp(r'^\S*');
final _trailingToken = RegExp(r'\S*$');

/// Story prose with tappable vocabulary words and the sentence being
/// narrated highlighted.
class StoryBody extends StatelessWidget {
  const StoryBody({
    super.key,
    required this.segments,
    required this.words,
    required this.palette,
    required this.onWordTap,
    this.currentSentence,
  });

  final List<StorySegment> segments;
  final Map<String, Word> words;
  final RegionPalette palette;
  final void Function(Word word) onWordTap;
  final int? currentSentence;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodyLarge
        ?.copyWith(fontSize: 18, height: 1.6);
    final starts = sentenceStarts(storySurfaceText(segments));
    int sentenceAt(int offset) {
      var i = 0;
      for (var s = 0; s < starts.length; s++) {
        if (starts[s] <= offset) i = s;
      }
      return i;
    }

    TextStyle? lit(int offset) => sentenceAt(offset) == currentSentence
        ? TextStyle(backgroundColor: palette.accentSoft)
        : null;

    bool tappable(int i) =>
        i >= 0 &&
        i < segments.length &&
        segments[i] is WordSegment &&
        words.containsKey((segments[i] as WordSegment).wordId);

    // A tappable word is one unbreakable widget, so text touching it with no
    // space in between (an opening quote, "!", "l'") is drawn inside the
    // same widget; otherwise a line could break between them.
    final headGlue = List<int>.filled(segments.length, 0);
    final tailGlue = List<int>.filled(segments.length, 0);
    for (var i = 0; i < segments.length; i++) {
      final seg = segments[i];
      if (seg is! TextSegment) continue;
      final text = seg.text;
      if (tappable(i - 1)) {
        headGlue[i] = _leadingToken.firstMatch(text)!.end;
      }
      if (tappable(i + 1)) {
        final rest = text.substring(headGlue[i]);
        final m = _trailingToken.firstMatch(rest)!;
        tailGlue[i] = rest.length - m.start;
      }
    }

    final spans = <InlineSpan>[];
    var offset = 0;
    for (var index = 0; index < segments.length; index++) {
      switch (segments[index]) {
        case TextSegment(:final text):
          // Split at sentence starts so the highlight follows the narrator.
          final end = text.length - tailGlue[index];
          var from = headGlue[index];
          for (var i = from + 1; i <= end; i++) {
            final cut = i == end || starts.contains(offset + i);
            if (cut) {
              spans.add(
                TextSpan(
                  text: text.substring(from, i),
                  style: lit(offset + from),
                ),
              );
              from = i;
            }
          }
          offset += text.length;
        case WordSegment(:final wordId, :final surface):
          final word = words[wordId];
          if (word == null) {
            spans.add(TextSpan(text: surface));
            offset += surface.length;
            continue;
          }
          final highlighted = sentenceAt(offset) == currentSentence;
          final before = index > 0 && tailGlue[index - 1] > 0
              ? (segments[index - 1] as TextSegment).text
              : null;
          final lead = before?.substring(before.length - tailGlue[index - 1]);
          final after = index + 1 < segments.length && headGlue[index + 1] > 0
              ? (segments[index + 1] as TextSegment).text
              : null;
          final trail = after?.substring(0, headGlue[index + 1]);
          Widget plain(String t, int at) =>
              Text(t, style: style?.merge(lit(at)) ?? lit(at));
          spans.add(
            WidgetSpan(
              alignment: PlaceholderAlignment.baseline,
              baseline: TextBaseline.alphabetic,
              child: Row(
                key: ValueKey('glued-$wordId'),
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  if (lead != null) plain(lead, offset - lead.length),
                  GestureDetector(
                    key: ValueKey('word-$wordId'),
                    behavior: HitTestBehavior.opaque,
                    onTap: () => onWordTap(word),
                    // A tappable word reads as a button to VoiceOver.
                    child: Semantics(
                      button: true,
                      child: Container(
                        decoration: BoxDecoration(
                          color: highlighted
                              ? palette.accent.withValues(alpha: .25)
                              : palette.accentSoft,
                          border: Border(
                            bottom: BorderSide(color: palette.accent, width: 2),
                          ),
                        ),
                        child: Text(surface, style: style),
                      ),
                    ),
                  ),
                  if (trail != null) plain(trail, offset + surface.length),
                ],
              ),
            ),
          );
          offset += surface.length;
      }
    }
    return Text.rich(TextSpan(style: style, children: spans));
  }
}
