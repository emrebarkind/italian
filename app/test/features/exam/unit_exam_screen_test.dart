import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:viaggio/app/providers.dart';
import 'package:viaggio/app/region_palette.dart';
import 'package:viaggio/app/theme.dart';
import 'package:viaggio/data/user_repository.dart';
import 'package:viaggio/domain/assessment/unit_exam.dart';
import 'package:viaggio/features/exam/unit_exam_screen.dart';
import 'package:viaggio/features/writing/writing_api.dart';

import '../../support/exam_fixture.dart';
import '../../support/fakes.dart';

class _FixedWritingApi implements WritingApi {
  _FixedWritingApi(this.score);
  final int score;

  @override
  Future<WritingFeedback> submit({
    required String text,
    required String prompt,
    required String cefr,
  }) async => WritingFeedback(
    corrections: const [],
    rewrite: text,
    scores: (task: score, grammar: score, vocabulary: score),
  );
}

void main() {
  late FakeFirebaseFirestore db;
  late UserRepository repo;
  late FakeNarrationPlayer player;

  setUp(() async {
    db = FakeFirebaseFirestore();
    repo = UserRepository(firestore: db, uid: 'u1');
    player = FakeNarrationPlayer();
  });

  Future<void> finishDays([int n = 7]) async {
    for (var d = 1; d <= n; d++) {
      await repo.completeDay('rome-$d', DateTime(2026, 12, d));
    }
  }

  Future<void> pump(
    WidgetTester t, {
    UnitExam? withExam = exam,
    int writingScore = 4,
  }) async {
    await t.binding.setSurfaceSize(const Size(430, 2000));
    addTearDown(() => t.binding.setSurfaceSize(null));
    final router = GoRouter(
      initialLocation: '/unit/rome/exam',
      routes: [
        GoRoute(
          path: '/unit/:unitId/exam',
          builder: (_, s) =>
              UnitExamScreen(unitId: s.pathParameters['unitId']!),
        ),
        GoRoute(path: '/review', builder: (_, _) => const Text('at /review')),
        GoRoute(path: '/course', builder: (_, _) => const Text('at /course')),
      ],
    );
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          userRepositoryProvider.overrideWithValue(repo),
          contentRepositoryProvider.overrideWithValue(
            FakeContentRepository(exam: withExam),
          ),
          writingApiProvider.overrideWithValue(_FixedWritingApi(writingScore)),
          audioPlayerFactoryProvider.overrideWithValue(() => player),
          nowProvider.overrideWithValue(() => DateTime(2026, 12, 24, 9)),
        ],
        child: MaterialApp.router(
          theme: buildTheme(RegionPalette.rome),
          routerConfig: router,
        ),
      ),
    );
    await settle(t);
  }

  Future<void> tapKey(WidgetTester t, String key) async {
    final f = find.byKey(ValueKey(key));
    await t.ensureVisible(f);
    await t.tap(f);
    await t.pump();
  }

  Future<void> answer(
    WidgetTester t,
    List<ExamQuestion> qs, {
    bool right = true,
  }) async {
    for (final (i, q) in qs.indexed) {
      final pick = right ? q.answer : (q.answer + 1) % q.options.length;
      await tapKey(t, 'exam-q-$i-$pick');
    }
  }

  testWidgets('locked until the seven days are done', (t) async {
    await finishDays(6);
    await pump(t);
    expect(find.byKey(const ValueKey('exam-locked')), findsOneWidget);
    expect(find.byKey(const ValueKey('exam-start')), findsNothing);
  });

  testWidgets('no approved exam: coming soon', (t) async {
    await finishDays();
    await pump(t, withExam: null);
    expect(find.byKey(const ValueKey('exam-coming-soon')), findsOneWidget);
  });

  testWidgets('four parts in order; passing shows the stamp and saves', (
    t,
  ) async {
    await finishDays();
    await db.doc('users/u1').set({
      'name': 'Emre',
      'interests': <String>[],
      'measuredLevel': 'a0',
      'dailyMinutes': 10,
      'reminderTime': '08:00',
      'timezone': 'UTC',
    });
    await pump(t);
    await tapKey(t, 'exam-start');

    expect(
      find.byKey(const ValueKey('exam-section-listening')),
      findsOneWidget,
    );
    await tapKey(t, 'exam-play');
    expect(player.calls, contains('load:https://cdn/exam.mp3'));
    await answer(t, exam.listeningQuestions);
    await tapKey(t, 'exam-next');

    expect(find.byKey(const ValueKey('exam-section-reading')), findsOneWidget);
    expect(find.text('Mi chiamo Luca. Sono di Napoli.'), findsOneWidget);
    await answer(t, exam.readingQuestions);
    await tapKey(t, 'exam-next');

    expect(find.byKey(const ValueKey('exam-section-speaking')), findsOneWidget);
    expect(find.text('Order a coffee and ask for the bill.'), findsOneWidget);
    await t.enterText(
      find.byKey(const ValueKey('exam-speaking-input')),
      'Vorrei un caffè. Il conto, per favore.',
    );
    await t.pump();
    await tapKey(t, 'exam-next');

    expect(find.byKey(const ValueKey('exam-section-writing')), findsOneWidget);
    await t.enterText(
      find.byKey(const ValueKey('exam-writing-input')),
      'Sono a Roma. Mangio la pizza. Bevo un caffè.',
    );
    await t.pump();
    await tapKey(t, 'exam-writing-submit');
    await settle(t);

    expect(find.byKey(const ValueKey('exam-result')), findsOneWidget);
    expect(find.text('You passed the Rome exam!'), findsOneWidget);
    expect(find.byKey(const ValueKey('rome-stamp')), findsOneWidget);
    final saved = (await db.doc('users/u1/exams/rome').get()).data()!;
    expect(saved['passed'], isTrue);
    final skills = await db.collection('users/u1/skills').get();
    expect(skills.docs, hasLength(4));
    expect(skills.docs.map((d) => d.data()['source']).toSet(), {'exam:rome'});
    // Only a level exam raises the level.
    final profile = (await db.doc('users/u1').get()).data()!;
    expect(profile['measuredLevel'], 'a0');
  });

  testWidgets('failing: review pack ready, weak topics, no stamp', (t) async {
    await finishDays();
    await db.doc('users/u1/cards/p_1').set({
      'cardId': 'p_1',
      'kind': 'pattern',
      'front': 'Mi chiamo Emre',
      'back': 'Io chiamo Emre',
      'ease': 2.5,
      'intervalDays': 3,
      'repetitions': 2,
      'due': Timestamp.fromDate(DateTime.utc(2027, 1, 5)),
      'source': 'chat',
    });
    await pump(t);
    await tapKey(t, 'exam-start');
    await answer(t, exam.listeningQuestions);
    await tapKey(t, 'exam-next');
    await answer(t, exam.readingQuestions, right: false);
    await tapKey(t, 'exam-next');
    await t.enterText(
      find.byKey(const ValueKey('exam-speaking-input')),
      'Vorrei un caffè. Il conto, per favore.',
    );
    await t.pump();
    await tapKey(t, 'exam-next');
    await t.enterText(
      find.byKey(const ValueKey('exam-writing-input')),
      'Sono a Roma. Mangio la pizza. Bevo un caffè.',
    );
    await t.pump();
    await tapKey(t, 'exam-writing-submit');
    await settle(t);

    expect(find.text('Review pack ready'), findsOneWidget);
    expect(find.text('mi chiamo'), findsOneWidget);
    expect(find.byKey(const ValueKey('rome-stamp')), findsNothing);
    final saved = (await db.doc('users/u1/exams/rome').get()).data()!;
    expect(saved['passed'], isFalse);
    final card = (await db.doc('users/u1/cards/p_1').get()).data()!;
    expect(
      (card['due'] as Timestamp).toDate().isBefore(
        DateTime.utc(2026, 12, 24, 9),
      ),
      isTrue,
    );
    await tapKey(t, 'exam-review');
    await t.pumpAndSettle();
    expect(find.text('at /review'), findsOneWidget);
  });

  testWidgets('the result leads back to Course', (t) async {
    await finishDays();
    await pump(t);
    await tapKey(t, 'exam-start');
    await answer(t, exam.listeningQuestions);
    await tapKey(t, 'exam-next');
    await answer(t, exam.readingQuestions);
    await tapKey(t, 'exam-next');
    await t.enterText(
      find.byKey(const ValueKey('exam-speaking-input')),
      'Vorrei un caffè. Il conto, per favore.',
    );
    await t.pump();
    await tapKey(t, 'exam-next');
    await t.enterText(
      find.byKey(const ValueKey('exam-writing-input')),
      'Sono a Roma. Mangio la pizza. Bevo un caffè.',
    );
    await t.pump();
    await tapKey(t, 'exam-writing-submit');
    await settle(t);
    final back = find.text('Back to Course');
    await t.ensureVisible(back);
    await t.tap(back);
    await t.pumpAndSettle();
    expect(find.text('at /course'), findsOneWidget);
  });

  test('speakingScore is the share of target phrases said', () {
    expect(speakingScore('Vorrei un caffè', exam.speakingPhrases), .5);
    expect(speakingScore('', exam.speakingPhrases), 0);
    expect(speakingScore('Ciao!', const []), 1);
    expect(speakingScore('  ', const []), 0);
  });
}
