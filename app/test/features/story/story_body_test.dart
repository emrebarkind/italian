import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:viaggio/app/region_palette.dart';
import 'package:viaggio/app/theme.dart';
import 'package:viaggio/domain/content/models.dart';
import 'package:viaggio/domain/content/story_markup.dart';
import 'package:viaggio/features/story/story_body.dart';

const _grazie = Word(
  id: 'w_grazie',
  italian: 'grazie',
  english: 'thank you',
  partOfSpeech: 'interjection',
  ipa: '',
  exampleIt: '',
  exampleEn: '',
);

void main() {
  Future<void> pump(
    WidgetTester t,
    List<StorySegment> segments, {
    double width = 400,
    void Function(Word)? onTap,
  }) async {
    await t.pumpWidget(
      MaterialApp(
        theme: buildTheme(RegionPalette.rome),
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: width,
              child: StoryBody(
                segments: segments,
                words: const {'w_grazie': _grazie},
                palette: RegionPalette.rome,
                onWordTap: onTap ?? (_) {},
              ),
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('quotes and punctuation stay on the line of their word', (
    t,
  ) async {
    Word? tapped;
    await pump(t, const [
      TextSegment('She smiles and says "'),
      WordSegment('w_grazie', 'Grazie'),
      TextSegment('!" and leaves.'),
    ], onTap: (w) => tapped = w);
    final glued = find.byKey(const ValueKey('glued-w_grazie'));
    expect(glued, findsOneWidget);
    expect(
      find.descendant(of: glued, matching: find.text('"')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: glued, matching: find.text('!"')),
      findsOneWidget,
    );
    final word = find.byKey(const ValueKey('word-w_grazie'));
    expect(find.descendant(of: glued, matching: word), findsOneWidget);
    // Glued text is not repeated in the surrounding prose.
    expect(find.textContaining('says "', findRichText: true), findsNothing);
    expect(
      find.textContaining(' and leaves.', findRichText: true),
      findsOneWidget,
    );
    await t.tap(word);
    expect(tapped, _grazie);
  });

  testWidgets('a word followed by a space glues nothing', (t) async {
    await pump(t, const [
      TextSegment('Say '),
      WordSegment('w_grazie', 'grazie'),
      TextSegment(' now.'),
    ]);
    final glued = find.byKey(const ValueKey('glued-w_grazie'));
    expect(
      find.descendant(of: glued, matching: find.byType(Text)),
      findsOneWidget,
    );
    expect(find.textContaining('Say ', findRichText: true), findsOneWidget);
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

  testWidgets('story words are buttons for VoiceOver', (t) async {
    final handle = t.ensureSemantics();
    var tapped = 0;
    await pump(t, const [
      WordSegment('w_grazie', 'Grazie'),
    ], onTap: (_) => tapped++);
    final node = t.getSemantics(find.byKey(const ValueKey('word-w_grazie')));
    expect(node.flagsCollection.isButton, isTrue);
    t.semantics.tap(find.semantics.byLabel('Grazie'));
    expect(tapped, 1);
    handle.dispose();
  });
}
