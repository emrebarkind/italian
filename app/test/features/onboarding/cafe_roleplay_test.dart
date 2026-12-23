import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:viaggio/features/onboarding/cafe_roleplay.dart';

void main() {
  late List<CafeResult> results;
  setUp(() => results = []);

  Future<void> pump(WidgetTester t, {required bool voice}) async {
    await t.binding.setSurfaceSize(const Size(430, 1000));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CafeRoleplay(voice: voice, onFinished: results.add),
        ),
      ),
    );
  }

  test('three turns from Rome day 2 "Al bar"', () {
    expect(cafeTurns, hasLength(3));
    expect(cafeTurns.first.phrase, 'Vorrei un caffè, per favore.');
    expect(cafeTurns.last.phrase, 'Il conto, per favore.');
    for (final turn in cafeTurns) {
      expect(turn.options, hasLength(3));
      expect(turn.options, contains(turn.phrase));
    }
  });

  testWidgets('tap mode completes on the correct phrases', (t) async {
    await pump(t, voice: false);
    expect(find.text(cafeTurns.first.barista), findsOneWidget);
    expect(find.text('1 / 3'), findsOneWidget);
    for (final turn in cafeTurns) {
      await t.tap(find.widgetWithText(OutlinedButton, turn.phrase));
      await t.pump();
    }
    expect(results, hasLength(1));
    expect(results.single.timedOut, isFalse);
    expect(results.single.phrases, [for (final c in cafeTurns) c.phrase]);
  });

  testWidgets('a wrong phrase does not advance and offers a nudge', (t) async {
    await pump(t, voice: false);
    final wrong = cafeTurns.first.options.firstWhere(
      (o) => o != cafeTurns.first.phrase,
    );
    await t.tap(find.widgetWithText(OutlinedButton, wrong));
    await t.pump();
    expect(find.byKey(const ValueKey('cafe-wrong')), findsOneWidget);
    expect(find.text('1 / 3'), findsOneWidget);
    expect(results, isEmpty);
  });

  testWidgets('tap mode hint gives the English, not the answer', (t) async {
    await pump(t, voice: false);
    final hint = find.byKey(const ValueKey('cafe-hint'));
    expect(
      find.descendant(of: hint, matching: find.text(cafeTurns.first.phraseEn)),
      findsOneWidget,
    );
  });

  testWidgets('voice mode: release the Say it button to finish a turn', (
    t,
  ) async {
    await pump(t, voice: true);
    final hint = find.byKey(const ValueKey('cafe-hint'));
    expect(
      find.descendant(of: hint, matching: find.text(cafeTurns.first.phrase)),
      findsOneWidget,
    );
    final say = find.byKey(const ValueKey('cafe-say'));
    final gesture = await t.startGesture(t.getCenter(say));
    await t.pump();
    expect(find.text('Listening… let go when you are done'), findsOneWidget);
    expect(find.text('1 / 3'), findsOneWidget);
    await gesture.up();
    await t.pump();
    expect(find.text('2 / 3'), findsOneWidget);
    await t.tap(say);
    await t.pump();
    await t.tap(say);
    await t.pump();
    expect(results.single.timedOut, isFalse);
    expect(results.single.phrases, hasLength(3));
  });

  testWidgets('the timer counts down and ends the scene at 60 s', (t) async {
    await pump(t, voice: false);
    expect(find.text('1:00'), findsOneWidget);
    await t.pump(const Duration(seconds: 1));
    expect(find.text('0:59'), findsOneWidget);
    await t.tap(find.widgetWithText(OutlinedButton, cafeTurns.first.phrase));
    await t.pump(const Duration(seconds: 59));
    expect(results, hasLength(1));
    expect(results.single.timedOut, isTrue);
    expect(results.single.phrases, [cafeTurns.first.phrase]);
    await t.pump(const Duration(seconds: 10));
    expect(results, hasLength(1));
  });

  testWidgets('VoiceOver can complete a voice turn with a single tap action', (
    t,
  ) async {
    final handle = t.ensureSemantics();
    await pump(t, voice: true);
    final say = find.semantics.byLabel('Hold to say it');
    t.semantics.tap(say);
    await t.pump();
    expect(find.text('2 / 3'), findsOneWidget);
    handle.dispose();
  });
}
