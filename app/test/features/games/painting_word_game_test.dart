import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:viaggio/app/providers.dart';
import 'package:viaggio/domain/content/models.dart';
import 'package:viaggio/features/games/game_result.dart';
import 'package:viaggio/features/games/painting_word_game.dart';

Word w(String id, String it) => Word(
  id: id,
  italian: it,
  english: it,
  partOfSpeech: 'noun',
  ipa: '',
  exampleIt: '',
  exampleEn: '',
);

void main() {
  final words = [
    w('a', 'cielo'),
    w('b', 'mano'),
    w('c', 'dito'),
    w('d', 'sole'),
  ];
  PaintingWordGame game({String? story = 'Michelangelo painted it.'}) =>
      PaintingWordGame(
        imageUrl: 'https://x/p.png',
        artworkTitle: 'The Creation of Adam',
        artist: 'Michelangelo',
        year: '1512',
        storyAfter: story,
        hotspots: [
          (
            box: const HotspotBox(x: .1, y: .2, w: .3, h: .3),
            correctWordId: 'a',
            optionWordIds: ['b', 'c'],
          ),
          (
            box: const HotspotBox(x: .5, y: .5, w: .2, h: .2),
            correctWordId: 'd',
            optionWordIds: ['b', 'c'],
          ),
        ],
      );

  GameResult? result;
  Future<void> pump(WidgetTester t, PaintingWordGame g) async {
    result = null;
    await t.binding.setSurfaceSize(const Size(430, 1200));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(
      ProviderScope(
        overrides: [gameRandomProvider.overrideWithValue(Random(3))],
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: PaintingWordGameView(
                words: words,
                game: g,
                onFinished: (r) => result = r,
              ),
            ),
          ),
        ),
      ),
    );
    await t.pump();
  }

  testWidgets('shows 3 options and a highlighted hotspot', (t) async {
    await pump(t, game());
    expect(find.byKey(const ValueKey('hotspot-box')), findsOneWidget);
    expect(find.byType(OutlinedButton), findsNWidgets(3));
  });

  testWidgets('wrong answer counts a mistake and stays on the hotspot', (
    t,
  ) async {
    await pump(t, game());
    await t.tap(find.byKey(const ValueKey('painting-option-b')));
    await t.pump();
    expect(find.byKey(const ValueKey('painting-option-a')), findsOneWidget);
    await t.pump(const Duration(seconds: 1));
    await t.tap(find.byKey(const ValueKey('painting-option-a')));
    await t.pump(const Duration(milliseconds: 600));
    await t.tap(find.byKey(const ValueKey('painting-option-d')));
    await t.pump(const Duration(milliseconds: 600));
    await t.tap(find.byKey(const ValueKey('game-finish')));
    await t.pump();
    expect(result!.mistakes, {'a': 1});
    expect(result!.introducedWordIds, ['a', 'b', 'c', 'd']);
  });

  testWidgets('storyAfter appears after the last correct answer', (t) async {
    await pump(t, game());
    expect(find.text('Michelangelo painted it.'), findsNothing);
    await t.tap(find.byKey(const ValueKey('painting-option-a')));
    await t.pump(const Duration(milliseconds: 600));
    expect(find.text('Michelangelo painted it.'), findsNothing);
    await t.tap(find.byKey(const ValueKey('painting-option-d')));
    await t.pump(const Duration(milliseconds: 600));
    expect(find.text('Michelangelo painted it.'), findsOneWidget);
    expect(find.text('The Creation of Adam'), findsOneWidget);
    expect(find.textContaining('Michelangelo'), findsWidgets);
    expect(find.textContaining('1512'), findsOneWidget);
  });

  testWidgets('no storyAfter still shows the artwork credit', (t) async {
    await pump(t, game(story: null));
    await t.tap(find.byKey(const ValueKey('painting-option-a')));
    await t.pump(const Duration(milliseconds: 600));
    await t.tap(find.byKey(const ValueKey('painting-option-d')));
    await t.pump(const Duration(milliseconds: 600));
    expect(find.text('The Creation of Adam'), findsOneWidget);
  });
}
