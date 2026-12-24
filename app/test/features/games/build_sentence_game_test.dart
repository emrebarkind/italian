import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:viaggio/domain/content/models.dart';
import 'package:viaggio/features/games/build_sentence_game.dart';

void main() {
  const pattern = LessonPattern(
    italian: 'Mi chiamo Sam.',
    english: 'My name is Sam.',
  );

  Future<List<bool>> pump(WidgetTester t) async {
    final answers = <bool>[];
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BuildSentenceGame(
            pattern: pattern,
            onAnswer: answers.add,
            random: Random(1),
          ),
        ),
      ),
    );
    return answers;
  }

  Finder tile(String w) => find.byKey(ValueKey('tile-$w'));

  testWidgets('tiles keep punctuation and come shuffled', (t) async {
    await pump(t);
    for (final w in ['Mi', 'chiamo', 'Sam.']) {
      expect(tile(w), findsOneWidget);
    }
    expect(find.text('My name is Sam.'), findsOneWidget);
  });

  testWidgets('the right order answers true', (t) async {
    final answers = await pump(t);
    for (final w in ['Mi', 'chiamo', 'Sam.']) {
      await t.tap(tile(w));
      await t.pump();
    }
    await t.tap(find.text('Check'));
    expect(answers, [true]);
  });

  testWidgets('a wrong order answers false; a picked tile can go back', (
    t,
  ) async {
    final answers = await pump(t);
    await t.tap(tile('chiamo'));
    await t.pump();
    await t.tap(find.byKey(const ValueKey('answer-0')));
    await t.pump();
    expect(find.byKey(const ValueKey('answer-0')), findsNothing);
    for (final w in ['chiamo', 'Mi', 'Sam.']) {
      await t.tap(tile(w));
      await t.pump();
    }
    await t.tap(find.text('Check'));
    expect(answers, [false]);
  });
}
