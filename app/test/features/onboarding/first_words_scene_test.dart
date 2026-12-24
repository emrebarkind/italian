import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:viaggio/features/onboarding/first_words_scene.dart';

void main() {
  late List<SceneResult> results;
  setUp(() => results = []);
  final turns = firstWordsTurns('Sam');

  Future<void> pump(
    WidgetTester t, {
    required bool voice,
    SceneVoice? sceneVoice,
  }) async {
    await t.binding.setSurfaceSize(const Size(430, 1000));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: FirstWordsScene(
            voice: voice,
            sceneVoice: sceneVoice,
            turns: turns,
            onFinished: results.add,
          ),
        ),
      ),
    );
  }

  test('three turns: meet Gatto, using the learner name', () {
    expect(turns, hasLength(3));
    expect(turns.first.phrase, 'Mi chiamo Sam.');
    expect(turns.first.gatto, 'Ciao! Come ti chiami?');
    for (final turn in turns) {
      expect(turn.options, hasLength(3));
      expect(turn.options.where((o) => o == turn.phrase), hasLength(1));
      expect(turn.phrase, isNot(matches(RegExp('caffè|cornetto|conto'))));
    }
  });

  testWidgets('tap mode completes on the correct phrases', (t) async {
    await pump(t, voice: false);
    expect(find.text(turns.first.gatto), findsOneWidget);
    expect(find.text('1 / 3'), findsOneWidget);
    for (final turn in turns) {
      await t.tap(find.widgetWithText(OutlinedButton, turn.phrase));
      await t.pump();
    }
    expect(results, hasLength(1));
    expect(results.single.timedOut, isFalse);
    expect(results.single.phrases, [for (final c in turns) c.phrase]);
  });

  testWidgets('a wrong phrase does not advance and offers a nudge', (t) async {
    await pump(t, voice: false);
    final wrong = turns.first.options.firstWhere(
      (o) => o != turns.first.phrase,
    );
    await t.tap(find.widgetWithText(OutlinedButton, wrong));
    await t.pump();
    expect(find.byKey(const ValueKey('scene-wrong')), findsOneWidget);
    expect(find.text('1 / 3'), findsOneWidget);
    expect(results, isEmpty);
  });

  testWidgets('tap mode hint gives the English, not the answer', (t) async {
    await pump(t, voice: false);
    final hint = find.byKey(const ValueKey('scene-hint'));
    expect(
      find.descendant(of: hint, matching: find.text(turns.first.phraseEn)),
      findsOneWidget,
    );
  });

  testWidgets('voice mode: release the Say it button to finish a turn', (
    t,
  ) async {
    await pump(t, voice: true);
    final hint = find.byKey(const ValueKey('scene-hint'));
    expect(
      find.descendant(of: hint, matching: find.text(turns.first.phrase)),
      findsOneWidget,
    );
    final say = find.byKey(const ValueKey('scene-say'));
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
    await t.tap(find.widgetWithText(OutlinedButton, turns.first.phrase));
    await t.pump(const Duration(seconds: 59));
    expect(results, hasLength(1));
    expect(results.single.timedOut, isTrue);
    expect(results.single.phrases, [turns.first.phrase]);
    await t.pump(const Duration(seconds: 10));
    expect(results, hasLength(1));
  });

  group('listening (with a SceneVoice)', () {
    late FakeSceneVoice v;
    setUp(() => v = FakeSceneVoice());

    Future<void> say(WidgetTester t) async {
      final g = await t.startGesture(
        t.getCenter(find.byKey(const ValueKey('scene-say'))),
      );
      await t.pump();
      await g.up();
      await t.pump();
      await t.pump();
    }

    testWidgets('plays Gatto, listens and moves on when the phrase matches', (
      t,
    ) async {
      await pump(t, voice: true, sceneVoice: v);
      await t.pump();
      expect(v.played, [0]);
      expect(find.text('Say it out loud. Nothing is recorded.'), findsNothing);
      v.heard.add('Mi chiamo Sem');
      await say(t);
      expect(v.listens, 1);
      expect(find.text('Mi chiamo Sem'), findsOneWidget);
      expect(find.text('2 / 3'), findsOneWidget);
      expect(v.played, [0, 1]);
    });

    testWidgets('a wrong answer shows what Gatto heard and stays', (t) async {
      await pump(t, voice: true, sceneVoice: v);
      v.heard.add('Il conto per favore');
      await say(t);
      expect(find.byKey(const ValueKey('scene-heard')), findsOneWidget);
      expect(find.textContaining('Il conto per favore'), findsOneWidget);
      expect(find.text('1 / 3'), findsOneWidget);
    });

    testWidgets('after two misses, or when listening fails, it moves on', (
      t,
    ) async {
      await pump(t, voice: true, sceneVoice: v);
      v.heard.addAll(['boh', 'boh']);
      await say(t);
      await say(t);
      expect(find.text('2 / 3'), findsOneWidget);
      v.heard.add(null);
      await say(t);
      expect(find.text('3 / 3'), findsOneWidget);
    });
  });
}

class FakeSceneVoice implements SceneVoice {
  final played = <int>[];
  final heard = <String?>[];
  int listens = 0;

  @override
  Future<void> playLine(int index) async => played.add(index);
  @override
  Future<void> startListening() async => listens++;
  @override
  Future<String?> stopListening() async => heard.removeAt(0);
  @override
  Future<void> dispose() async {}
}
