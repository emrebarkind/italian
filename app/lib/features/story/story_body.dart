import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/gatto_colors.dart';
import '../../domain/content/models.dart';
import '../../domain/content/story_markup.dart';
import '../../domain/content/story_reading.dart';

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

/// A tapped word: its index in [storyTokens], the word itself and, when it
/// is a marked vocabulary word of the day, that [Word].
typedef StoryWordTap = ({int index, StoryToken token, Word? word});

/// Story prose where every word can be tapped. The word being narrated is
/// giallo, its sentence a softer giallo; a selected sentence is shaded and
/// [sentenceBar] sits right under it.
class StoryBody extends StatefulWidget {
  const StoryBody({
    super.key,
    required this.segments,
    required this.words,
    required this.onWordTap,
    this.onSentenceTap,
    this.currentSentence,
    this.currentWord,
    this.selectedSentence,
    this.selectedWord,
    this.sentenceBar,
  });

  final List<StorySegment> segments;
  final Map<String, Word> words;
  final void Function(StoryWordTap tap) onWordTap;

  /// A long press on a sentence, or a tap between its words.
  final void Function(int sentence)? onSentenceTap;
  final int? currentSentence;

  /// Index in [storyTokens] of the word being narrated.
  final int? currentWord;
  final int? selectedSentence;

  /// Index in [storyTokens] of a selected word (one with no gloss).
  final int? selectedWord;

  /// Shown under [selectedSentence].
  final Widget? sentenceBar;

  @override
  State<StoryBody> createState() => _StoryBodyState();
}

typedef _Mark = ({int start, int end, Word word});

class _StoryBodyState extends State<StoryBody> {
  final _textKey = GlobalKey();
  late String _text;
  late List<StoryToken> _tokens;
  late List<int> _starts;
  late List<_Mark> _marks;

  /// Story offset where the sentence bar is laid in, while one is shown.
  /// The bar takes one character in the paragraph, so offsets after it
  /// move by one.
  int? _barAt;

  @override
  void initState() {
    super.initState();
    _index();
  }

  @override
  void didUpdateWidget(StoryBody old) {
    super.didUpdateWidget(old);
    if (!identical(old.segments, widget.segments) ||
        !identical(old.words, widget.words)) {
      _index();
    }
  }

  void _index() {
    _text = storySurfaceText(widget.segments);
    _tokens = storyTokens(_text);
    _starts = sentenceStarts(_text);
    final marks = <_Mark>[];
    var offset = 0;
    for (final s in widget.segments) {
      switch (s) {
        case TextSegment(:final text):
          offset += text.length;
        case WordSegment(:final wordId, :final surface):
          final word = widget.words[wordId];
          if (word != null) {
            marks.add((
              start: offset,
              end: offset + surface.length,
              word: word,
            ));
          }
          offset += surface.length;
      }
    }
    _marks = marks;
  }

  int _toParagraph(int offset) =>
      _barAt != null && offset >= _barAt! ? offset + 1 : offset;

  int _fromParagraph(int offset) =>
      _barAt != null && offset > _barAt! ? offset - 1 : offset;

  /// Where the bar goes for [sentence]: after its trailing spaces, but
  /// before a line break, so the next line never starts with a space.
  int _barOffset(int sentence) {
    final end = sentence + 1 < _starts.length
        ? _starts[sentence + 1]
        : _text.length;
    final newline = _text.indexOf('\n', _starts[sentence]);
    return newline != -1 && newline < end ? newline : end;
  }

  void _onTap(Offset global, {required bool longPress}) {
    final paragraph = _textKey.currentContext?.findRenderObject();
    if (paragraph is! RenderParagraph) return;
    final local = paragraph.globalToLocal(global);
    bool hits(int start, int end, {double slop = 0}) => paragraph
        .getBoxesForSelection(
          TextSelection(baseOffset: start, extentOffset: end),
        )
        .any((b) => b.toRect().inflate(slop).contains(local));
    final bar = _barAt;
    if (bar != null && hits(bar, bar + 1)) return;
    final at = _fromParagraph(paragraph.getPositionForOffset(local).offset);
    if (!longPress) {
      for (var i = 0; i < _tokens.length; i++) {
        final t = _tokens[i];
        if (t.start > at) break;
        if (at > t.end) continue;
        if (hits(_toParagraph(t.start), _toParagraph(t.end), slop: 2)) {
          widget.onWordTap((index: i, token: t, word: _markAt(t.start)?.word));
          return;
        }
      }
    }
    if (_starts.isEmpty) return;
    widget.onSentenceTap?.call(sentenceAt(_starts, at.clamp(0, _text.length)));
  }

  _Mark? _markAt(int offset) {
    for (final m in _marks) {
      if (m.start <= offset && offset < m.end) return m;
    }
    return null;
  }

  int? _tokenAt(int offset) {
    for (var i = 0; i < _tokens.length; i++) {
      if (_tokens[i].start > offset) return null;
      if (offset < _tokens[i].end) return i;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final c = GattoColors.of(context);
    final style = Theme.of(context).textTheme.bodyLarge
        ?.copyWith(fontSize: 18, height: 1.6);
    final selected = widget.selectedSentence;
    _barAt = selected != null && widget.sentenceBar != null && selected >= 0
        ? (selected < _starts.length ? _barOffset(selected) : null)
        : null;

    // Every place the style can change: words, marks, sentences, the bar.
    final cuts = <int>{
      0,
      _text.length,
      ..._starts,
      for (final t in _tokens) ...[t.start, t.end],
      for (final m in _marks) ...[m.start, m.end],
      ?_barAt,
    }.toList()..sort();

    TextStyle runStyle(int at) {
      final mark = _markAt(at);
      final token = _tokenAt(at);
      final sentence = sentenceAt(_starts, at);
      final strong =
          token != null &&
          (token == widget.currentWord || token == widget.selectedWord);
      final Color? background = strong
          ? c.accent
          : sentence == selected
          ? c.surfaceMuted
          : sentence == widget.currentSentence
          ? c.accent.withValues(alpha: 0.28)
          : null;
      return TextStyle(
        backgroundColor: background,
        color: strong ? c.onAccent : null,
        fontWeight: mark != null ? FontWeight.w600 : null,
        decoration: mark != null ? TextDecoration.underline : null,
        decorationColor: mark != null ? c.accent : null,
        decorationThickness: mark != null ? 2.5 : null,
      );
    }

    final spans = <InlineSpan>[];
    for (var i = 0; i + 1 < cuts.length; i++) {
      final from = cuts[i], to = cuts[i + 1];
      if (from == _barAt) spans.add(_bar());
      spans.add(
        TextSpan(text: _text.substring(from, to), style: runStyle(from)),
      );
    }
    if (_barAt == _text.length) spans.add(_bar());

    return GestureDetector(
      key: const ValueKey('story-text'),
      behavior: HitTestBehavior.opaque,
      onTapUp: (d) => _onTap(d.globalPosition, longPress: false),
      onLongPressStart: (d) => _onTap(d.globalPosition, longPress: true),
      child: Text.rich(
        key: _textKey,
        TextSpan(style: style, children: spans),
      ),
    );
  }

  InlineSpan _bar() => WidgetSpan(
    child: SizedBox(
      key: const ValueKey('story-sentence-bar'),
      width: double.infinity,
      child: widget.sentenceBar,
    ),
  );
}
