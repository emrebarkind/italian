import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:viaggio/app/gatto_colors.dart';
import 'package:viaggio/app/region_palette.dart';
import 'package:viaggio/app/theme.dart';
import 'package:viaggio/domain/content/models.dart';
import 'package:viaggio/domain/content/story_markup.dart';
import 'package:viaggio/features/story/story_body.dart';

import '../../support/story_text.dart';

const _grazie = Word(
  id: 'w_grazie',
  italian: 'grazie',
  english: 'thank you',
  partOfSpeech: 'interjection',
  ipa: '',
  exampleIt: '',
  exampleEn: '',
);

/// She smiles. She says "Grazie" and leaves. The end.
const _segments = [
  TextSegment('She smiles. She says "'),
  WordSegment('w_grazie', 'Grazie'),
  TextSegment('" and leaves. The end.'),
];

void main() {
  final c = GattoColors.light;

  Future<void> pump(
    WidgetTester t, {
    List<StorySegment> segments = _segments,
    void Function(StoryWordTap)? onWord,
    void Function(int)? onSentence,
    int? currentSentence,
    int? currentWord,
    int? selectedSentence,
    int? selectedWord,
    Widget? bar,
  }) async {
    await t.pumpWidget(
      MaterialApp(
        theme: buildTheme(RegionPalette.rome),
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 400,
              child: StoryBody(
                segments: segments,
                words: const {'w_grazie': _grazie},
                onWordTap: onWord ?? (_) {},
                onSentenceTap: onSentence,
                currentSentence: currentSentence,
                currentWord: currentWord,
                selectedSentence: selectedSentence,
                selectedWord: selectedWord,
                sentenceBar: bar,
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Background colour of the span that holds exactly [text].
  Color? backgroundOf(WidgetTester t, String text) {
    final rich = t.widget<RichText>(
      find
          .descendant(
            of: find.byKey(const ValueKey('story-text')),
            matching: find.byType(RichText),
          )
          .first,
    );
    Color? found;
    rich.text.visitChildren((span) {
      if (span is TextSpan && span.text == text) {
        found = span.style?.backgroundColor;
        return false;
      }
      return true;
    });
    return found;
  }

  testWidgets('every word is tappable; a marked word comes with its Word', (
    t,
  ) async {
    final taps = <StoryWordTap>[];
    await pump(t, onWord: taps.add);
    await t.tapOnText(find.textRange.ofSubstring('leaves'));
    await t.tapOnText(find.textRange.ofSubstring('Grazie'));
    expect(taps.map((x) => x.token.text), ['leaves', 'Grazie']);
    expect(taps.first.word, isNull);
    expect(taps.first.index, 6);
    expect(taps.last.word, _grazie);
  });

  testWidgets('a long press selects the sentence instead of the word', (
    t,
  ) async {
    final words = <StoryWordTap>[];
    final sentences = <int>[];
    await pump(t, onWord: words.add, onSentence: sentences.add);
    final box = storyTextRect(t, 'leaves').center;
    await t.longPressAt(box);
    expect(sentences, [1]);
    expect(words, isEmpty);
  });

  testWidgets('the word being read is giallo; its sentence a softer tint', (
    t,
  ) async {
    // Words: She(0) smiles(1) She(2) says(3) Grazie(4) and(5) leaves(6).
    await pump(t, currentSentence: 1, currentWord: 3);
    expect(backgroundOf(t, 'says'), c.accent);
    final soft = backgroundOf(t, 'leaves');
    expect(soft, isNotNull);
    expect(soft, isNot(c.accent));
    expect(soft!.a, lessThan(0.5));
    expect(backgroundOf(t, 'smiles'), isNull);
  });

  testWidgets('the sentence bar sits under the selected sentence', (t) async {
    final taps = <StoryWordTap>[];
    await pump(
      t,
      onWord: taps.add,
      selectedSentence: 1,
      bar: const SizedBox(height: 44, child: Text('BAR')),
    );
    expect(backgroundOf(t, 'leaves'), c.surfaceMuted);
    final bar = t.getRect(find.text('BAR'));
    expect(bar.top, greaterThanOrEqualTo(storyTextRect(t, 'leaves').bottom));
    expect(bar.bottom, lessThanOrEqualTo(storyTextRect(t, 'end').top));
    // Words after the bar still map to the right word.
    await t.tapOnText(find.textRange.ofSubstring('end'));
    expect(taps.single.token.text, 'end');
  });

  testWidgets('a selected word without a gloss is highlighted', (t) async {
    await pump(t, selectedSentence: 1, selectedWord: 6);
    expect(backgroundOf(t, 'leaves'), c.accent);
  });

  test('surface text is unchanged', () {
    expect(
      storySurfaceText(const [
        TextSegment('"'),
        WordSegment('w_grazie', 'Grazie'),
        TextSegment('!"'),
      ]),
      '"Grazie!"',
    );
  });
}
