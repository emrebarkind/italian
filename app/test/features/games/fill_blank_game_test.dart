import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:viaggio/domain/content/models.dart';
import 'package:viaggio/features/games/fill_blank_game.dart';

void main() {
  const pattern = LessonPattern(
    italian: 'Vorrei un caffè, per favore.',
    english: "I'd like a coffee, please.",
  );

  Future<List<bool>> pump(WidgetTester t) async {
    final answers = <bool>[];
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: FillBlankGame(
            pattern: pattern,
            blankIndex: 2,
            distractors: const ['conto', 'acqua'],
            onAnswer: answers.add,
          ),
        ),
      ),
    );
    return answers;
  }

  testWidgets('blanks the word at blankIndex, keeping its punctuation', (
    t,
  ) async {
    await pump(t);
    expect(find.text('Vorrei un ____, per favore.'), findsOneWidget);
    for (final o in ['caffè', 'conto', 'acqua']) {
      expect(find.widgetWithText(OutlinedButton, o), findsOneWidget);
    }
  });

  testWidgets('the right word answers true, a wrong one false', (t) async {
    final answers = await pump(t);
    await t.tap(find.widgetWithText(OutlinedButton, 'conto'));
    await t.tap(find.widgetWithText(OutlinedButton, 'caffè'));
    expect(answers, [false, true]);
  });
}
