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

    final spans = <InlineSpan>[];
    var offset = 0;
    for (final seg in segments) {
      switch (seg) {
        case TextSegment(:final text):
          // Split at sentence starts so the highlight follows the narrator.
          var from = 0;
          for (var i = 1; i <= text.length; i++) {
            final cut = i == text.length || starts.contains(offset + i);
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
          final highlighted = sentenceAt(offset) == currentSentence;
          spans.add(
            word == null
                ? TextSpan(text: surface)
                : WidgetSpan(
                    alignment: PlaceholderAlignment.baseline,
                    baseline: TextBaseline.alphabetic,
                    child: GestureDetector(
                      key: ValueKey('word-$wordId'),
                      behavior: HitTestBehavior.opaque,
                      onTap: () => onWordTap(word),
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
          );
          offset += surface.length;
      }
    }
    return Text.rich(TextSpan(style: style, children: spans));
  }
}
