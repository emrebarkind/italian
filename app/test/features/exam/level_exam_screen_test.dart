import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:viaggio/app/providers.dart';
import 'package:viaggio/app/region_palette.dart';
import 'package:viaggio/app/theme.dart';
import 'package:viaggio/data/user_repository.dart';
import 'package:viaggio/features/exam/level_exam_screen.dart';
import 'package:viaggio/features/writing/writing_api.dart';

import '../../support/exam_fixture.dart';
import '../../support/fakes.dart';

class _GoodWriting implements WritingApi {
  @override
  Future<WritingFeedback> submit({
    required String text,
    required String prompt,
    required String cefr,
  }) async => WritingFeedback(
    corrections: const [],
    rewrite: text,
    scores: (task: 4, grammar: 4, vocabulary: 4),
  );
}

void main() {
  late FakeFirebaseFirestore db;
  late UserRepository repo;

  setUp(() async {
    db = FakeFirebaseFirestore();
    repo = UserRepository(firestore: db, uid: 'u1');
    await db.doc('users/u1').set({
      'name': 'Emre',
      'interests': <String>[],
      'measuredLevel': 'A0',
      'dailyMinutes': 10,
      'reminderTime': '08:00',
      'timezone': 'UTC',
      'streak': {'current': 1, 'longest': 1, 'freezes': 1},
    });
  });

  Future<void> pump(WidgetTester t) async {
    await t.binding.setSurfaceSize(const Size(430, 2000));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          userRepositoryProvider.overrideWithValue(repo),
          contentRepositoryProvider.overrideWithValue(
            FakeContentRepository(exam: exam),
          ),
          writingApiProvider.overrideWithValue(_GoodWriting()),
          audioPlayerFactoryProvider.overrideWithValue(
            () => FakeNarrationPlayer(),
          ),
          nowProvider.overrideWithValue(() => DateTime(2026, 12, 24, 9)),
        ],
        child: MaterialApp(
          theme: buildTheme(RegionPalette.rome),
          home: const LevelExamScreen(level: 'a0'),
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

  testWidgets('locked until every unit exam of the level is passed', (t) async {
    await pump(t);
    expect(find.byKey(const ValueKey('level-exam-locked')), findsOneWidget);
  });

  testWidgets('passing the level exam shows the certificate and saves it', (
    t,
  ) async {
    await db.doc('users/u1/exams/rome').set({
      'scores': {'listening': .8, 'reading': .8, 'speaking': .8, 'writing': .8},
      'passed': true,
    });
    await pump(t);
    await tapKey(t, 'exam-start');
    for (final (i, q) in exam.listeningQuestions.indexed) {
      await tapKey(t, 'exam-q-$i-${q.answer}');
    }
    await tapKey(t, 'exam-next');
    for (final (i, q) in exam.readingQuestions.indexed) {
      await tapKey(t, 'exam-q-$i-${q.answer}');
    }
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
    expect(find.text('Emre completed A0'), findsOneWidget);
    expect(find.text('24 December 2026'), findsOneWidget);
    final saved = (await db.doc('users/u1/exams/level-a0').get()).data()!;
    expect(saved['passed'], isTrue);
  });
}
