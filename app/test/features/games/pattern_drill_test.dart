import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:viaggio/domain/content/models.dart';
import 'package:viaggio/features/games/pattern_drill.dart';

void main() {
  const patterns = [
    LessonPattern(italian: 'Piacere!', english: 'Nice to meet you!'),
    LessonPattern(italian: 'Mi chiamo Sam.', english: 'My name is Sam.'),
  ];

  Future<List<String>> pump(WidgetTester t, {required bool voice}) async {
    final events = <String>[];
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PatternDrill(
            patterns: patterns,
            voice: voice,
            onDone: () => events.add('done'),
          ),
        ),
      ),
    );
    return events;
  }

  testWidgets('without voice: type to repeat, then build it yourself', (
    t,
  ) async {
    final events = await pump(t, voice: false);
    expect(find.text('Say it'), findsNothing);
    // Repeat: the sentence is shown.
    expect(find.text('Piacere!'), findsOneWidget);
    await t.enterText(find.byKey(const ValueKey('drill-input')), 'piacere');
    await t.tap(find.text('Check'));
    await t.pump();
    // Your turn: only the English is shown.
    expect(find.text('Piacere!'), findsNothing);
    expect(find.text('Nice to meet you!'), findsOneWidget);
    await t.enterText(find.byKey(const ValueKey('drill-input')), 'Piacere!');
    await t.tap(find.text('Check'));
    await t.pump();
    expect(find.text('Mi chiamo Sam.'), findsOneWidget);
    expect(events, isEmpty);
  });

  testWidgets('a wrong answer shows the sentence and lets you go on', (
    t,
  ) async {
    await pump(t, voice: false);
    await t.enterText(find.byKey(const ValueKey('drill-input')), 'ciao');
    await t.tap(find.text('Check'));
    await t.pump();
    expect(find.byKey(const ValueKey('drill-wrong')), findsOneWidget);
    await t.tap(find.text('Next'));
    await t.pump();
    expect(find.text('Nice to meet you!'), findsOneWidget);
  });

  testWidgets('with voice: Say it on each phase, then done', (t) async {
    final events = await pump(t, voice: true);
    for (var i = 0; i < patterns.length * 2; i++) {
      await t.tap(find.text('Say it'));
      await t.pump();
    }
    expect(events, ['done']);
  });
}
