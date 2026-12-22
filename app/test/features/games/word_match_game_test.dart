import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:viaggio/app/providers.dart';
import 'package:viaggio/domain/content/models.dart';
import 'package:viaggio/features/games/game_result.dart';
import 'package:viaggio/features/games/word_match_game.dart';

import '../../support/fakes.dart';

Word w(String id, String it, {bool audio = true}) => Word(
  id: id,
  italian: it,
  english: it,
  partOfSpeech: 'noun',
  ipa: '',
  exampleIt: '',
  exampleEn: '',
  audioUrl: audio ? 'https://x/$id.mp3' : null,
);

void main() {
  final words = [
    w('a', 'ciao'),
    w('b', 'grazie'),
    w('c', 'prego', audio: false),
    w('d', 'caffè'),
  ];
  WordMatchGame game({bool listen = false}) => WordMatchGame(
    items: [
      for (final x in words) (wordId: x.id, imageUrl: 'https://x/${x.id}.png'),
    ],
    listenRound: listen,
  );

  late FakeNarrationPlayer player;
  GameResult? result;

  Future<void> pump(WidgetTester t, WordMatchGame g) async {
    player = FakeNarrationPlayer();
    result = null;
    await t.binding.setSurfaceSize(const Size(430, 1200));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          audioPlayerFactoryProvider.overrideWithValue(() => player),
          gameRandomProvider.overrideWithValue(Random(1)),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: WordMatchGameView(
              words: words,
              game: g,
              onFinished: (r) => result = r,
            ),
          ),
        ),
      ),
    );
    await t.pump();
  }

  Future<void> match(WidgetTester t, String id, {String? wrong}) async {
    await t.tap(find.byKey(ValueKey('match-image-$id')));
    await t.pump();
    if (wrong != null) {
      await t.tap(find.byKey(ValueKey('match-word-$wrong')));
      await t.pump();
      await t.pump(const Duration(seconds: 1));
    }
    await t.tap(find.byKey(ValueKey('match-word-$id')));
    await t.pump();
  }

  testWidgets('items without an image show a text-only card and still play', (
    t,
  ) async {
    await pump(
      t,
      WordMatchGame(
        items: [for (final x in words) (wordId: x.id, imageUrl: null)],
        listenRound: false,
      ),
    );
    expect(find.byType(Image), findsNothing);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('match-image-a')),
        matching: find.text('ciao'),
      ),
      findsOneWidget,
    );
    for (final x in words) {
      await match(t, x.id);
    }
    expect(result, isNotNull);
  });

  testWidgets('a game with no usable items finishes immediately', (t) async {
    await pump(
      t,
      const WordMatchGame(
        items: [(wordId: 'missing', imageUrl: null)],
        listenRound: true,
      ),
    );
    await t.pump();
    expect(result, isNotNull);
    expect(result!.introducedWordIds, [for (final x in words) x.id]);
  });

  testWidgets('wrong pick counts a mistake and the round does not advance', (
    t,
  ) async {
    await pump(t, game());
    await match(t, 'a', wrong: 'b');
    // a matched; b still open
    await match(t, 'b');
    await match(t, 'c');
    await match(t, 'd');
    await t.pump(const Duration(seconds: 1));
    expect(result, isNotNull);
    expect(result!.mistakes['a'], 1);
    expect(result!.mistakes['b'] ?? 0, 0);
  });

  testWidgets('wrong pick leaves both cards unmatched', (t) async {
    await pump(t, game());
    await t.tap(find.byKey(const ValueKey('match-image-a')));
    await t.pump();
    await t.tap(find.byKey(const ValueKey('match-word-b')));
    await t.pump(const Duration(seconds: 1));
    expect(find.byKey(const ValueKey('match-word-b')), findsOneWidget);
    expect(result, isNull);
  });

  testWidgets('finishing all matches introduces every word of the day', (
    t,
  ) async {
    await pump(t, game());
    for (final x in words) {
      await match(t, x.id);
    }
    await t.pump(const Duration(seconds: 1));
    expect(result!.introducedWordIds, ['a', 'b', 'c', 'd']);
  });

  testWidgets('listen round skips words without audio and counts mistakes', (
    t,
  ) async {
    await pump(t, game(listen: true));
    for (final x in words) {
      await match(t, x.id);
    }
    await t.pump(const Duration(seconds: 1));
    expect(result, isNull);
    // a, b, d have audio; c is skipped.
    final heard = <String>[];
    for (var i = 0; i < 3; i++) {
      final url = player.calls.where((c) => c.startsWith('load:')).last;
      final id = url.split('/').last.replaceAll('.mp3', '');
      heard.add(id);
      expect(find.byType(OutlinedButton), findsNWidgets(3));
      if (i == 0) {
        final wrong = ['a', 'b', 'c', 'd'].firstWhere(
          (x) =>
              x != id &&
              find.byKey(ValueKey('listen-option-$x')).evaluate().isNotEmpty,
        );
        await t.tap(find.byKey(ValueKey('listen-option-$wrong')));
        await t.pump();
        await t.pump(const Duration(seconds: 1));
      }
      await t.tap(find.byKey(ValueKey('listen-option-$id')));
      await t.pump();
      await t.pump(const Duration(milliseconds: 600));
    }
    expect(heard.toSet(), {'a', 'b', 'd'});
    expect(result, isNotNull);
    expect(result!.mistakes[heard.first], 1);
    expect(result!.introducedWordIds, ['a', 'b', 'c', 'd']);
  });

  testWidgets('audio failure shows a snackbar', (t) async {
    await pump(t, game(listen: true));
    player.throwOnLoad = true;
    for (final x in words) {
      await match(t, x.id);
    }
    await t.pump(const Duration(seconds: 1));
    expect(find.text('Audio unavailable right now.'), findsOneWidget);
  });

  testWidgets('missing images show a placeholder, not an error', (t) async {
    await pump(t, game());
    expect(t.takeException(), isNull);
    expect(find.byKey(const ValueKey('match-image-a')), findsOneWidget);
  });
}
