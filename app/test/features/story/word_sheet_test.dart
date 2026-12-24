import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:viaggio/domain/content/models.dart';
import 'package:viaggio/features/story/word_sheet.dart';

void main() {
  const word = Word(
    id: 'w_ciao',
    italian: 'ciao',
    english: 'hi / bye',
    partOfSpeech: 'interjection',
    ipa: '/ˈtʃa.o/',
    exampleIt: 'Ciao, come stai?',
    exampleEn: 'Hi, how are you?',
    audioUrl: 'https://x/ciao.mp3',
  );
  const noun = Word(
    id: 'w_caffe',
    italian: 'caffè',
    article: 'il',
    english: 'coffee',
    partOfSpeech: 'noun',
    ipa: '/kafˈfɛ/',
    exampleIt: 'Un caffè.',
    exampleEn: 'A coffee.',
  );

  Future<void> pump(
    WidgetTester t,
    Word w, {
    VoidCallback? onAdd,
    VoidCallback? onAsk,
    VoidCallback? onPlay,
  }) => t.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: WordSheet(
          word: w,
          onAddToCards: onAdd ?? () {},
          onAskGatto: onAsk ?? () {},
          onPlayAudio: onPlay,
        ),
      ),
    ),
  );

  testWidgets('shows meaning, type, IPA and article form', (t) async {
    await pump(t, noun);
    expect(find.text('il caffè'), findsOneWidget);
    expect(find.text('coffee'), findsOneWidget);
    expect(find.text('noun'), findsOneWidget);
    expect(find.text('/kafˈfɛ/'), findsOneWidget);
    expect(find.text('Un caffè.'), findsOneWidget);
  });

  testWidgets('no article: plain word; no audio: no play button', (t) async {
    await pump(t, noun.copyNoArticle());
    expect(find.text('caffè'), findsOneWidget);
    expect(find.byIcon(CupertinoIcons.speaker_2), findsNothing);
  });

  testWidgets('a chunk around the word is shown under it, with Save phrase', (
    t,
  ) async {
    var saved = 0;
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: WordSheet(
            word: noun,
            onAddToCards: () {},
            onAskGatto: () {},
            chunk: const LessonPattern(
              italian: 'Un caffè, per favore.',
              english: 'A coffee, please.',
            ),
            onSaveChunk: () => saved++,
          ),
        ),
      ),
    );
    expect(find.text('il caffè'), findsOneWidget);
    expect(find.text('Un caffè, per favore.'), findsOneWidget);
    expect(find.text('A coffee, please.'), findsOneWidget);
    await t.tap(find.text('Save phrase'));
    expect(saved, 1);
  });

  testWidgets('buttons fire their callbacks', (t) async {
    var add = 0, ask = 0, play = 0;
    await pump(
      t,
      word,
      onAdd: () => add++,
      onAsk: () => ask++,
      onPlay: () => play++,
    );
    await t.tap(find.text('Add to cards'));
    await t.tap(find.text('Ask Gatto'));
    await t.tap(find.byIcon(CupertinoIcons.speaker_2));
    expect([add, ask, play], [1, 1, 1]);
  });
}

extension on Word {
  Word copyNoArticle() => Word(
    id: id,
    italian: italian,
    english: english,
    partOfSpeech: partOfSpeech,
    ipa: ipa,
    exampleIt: exampleIt,
    exampleEn: exampleEn,
  );
}
