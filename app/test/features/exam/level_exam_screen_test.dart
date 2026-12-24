import 'dart:async';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:viaggio/app/providers.dart';
import 'package:viaggio/app/region_palette.dart';
import 'package:viaggio/app/theme.dart';
import 'package:viaggio/data/user_repository.dart';
import 'package:viaggio/domain/assessment/unit_exam.dart';
import 'package:viaggio/domain/curriculum/cefr.dart';
import 'package:viaggio/domain/user/user_profile.dart';
import 'package:viaggio/features/exam/level_exam_screen.dart';
import 'package:viaggio/features/writing/writing_api.dart';

import '../../support/exam_fixture.dart';
import '../../support/fakes.dart';

/// Counts level raises; [saving] replaces the write itself. The whole
/// profile must never be saved here.
class _LevelRaises extends UserRepository {
  _LevelRaises({required super.firestore, required super.uid, this.saving});

  final Future<void> Function()? saving;
  int count = 0;

  @override
  Future<void> raiseLevel(Cefr passed) {
    count++;
    return saving?.call() ?? super.raiseLevel(passed);
  }

  @override
  Future<void> saveProfile(UserProfile p) =>
      throw StateError('the exam saved the whole profile');
}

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
  late _LevelRaises repo;

  setUp(() async {
    db = FakeFirebaseFirestore();
    repo = _LevelRaises(firestore: db, uid: 'u1');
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

  Future<void> passUnit() => db.doc('users/u1/exams/rome').set({
    'scores': {'listening': .8, 'reading': .8, 'speaking': .8, 'writing': .8},
    'passed': true,
  });

  Future<Object?> savedLevel() async =>
      (await db.doc('users/u1').get()).data()!['measuredLevel'];

  /// Takes the whole exam; [right] false answers every question wrong.
  Future<void> takeExam(WidgetTester t, {bool right = true}) async {
    await passUnit();
    await pump(t);
    await tapKey(t, 'exam-start');
    int pick(ExamQuestion q) =>
        right ? q.answer : (q.answer + 1) % q.options.length;
    for (final (i, q) in exam.listeningQuestions.indexed) {
      await tapKey(t, 'exam-q-$i-${pick(q)}');
    }
    await tapKey(t, 'exam-next');
    for (final (i, q) in exam.readingQuestions.indexed) {
      await tapKey(t, 'exam-q-$i-${pick(q)}');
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
  }

  testWidgets('passing the level exam shows the certificate and saves it', (
    t,
  ) async {
    await takeExam(t);
    expect(find.text('Emre completed A0'), findsOneWidget);
    expect(find.text('24 December 2026'), findsOneWidget);
    final saved = (await db.doc('users/u1/exams/level-a0').get()).data()!;
    expect(saved['passed'], isTrue);
  });

  testWidgets('passing raises the learner to the next level, once', (t) async {
    await takeExam(t);
    expect(await savedLevel(), 'a1');
    expect(repo.count, 1);
  });

  testWidgets('a failed level exam leaves the level alone', (t) async {
    await takeExam(t, right: false);
    expect(find.text('Review pack ready'), findsOneWidget);
    expect(await savedLevel(), 'A0');
    expect(repo.count, 0);
  });

  testWidgets('a learner already above the level is not saved again', (
    t,
  ) async {
    await db.doc('users/u1').update({'measuredLevel': 'a1'});
    var writes = -1; // The first snapshot is the current document.
    final sub = db.doc('users/u1').snapshots().listen((_) => writes++);
    addTearDown(sub.cancel);
    await takeExam(t);
    expect(await savedLevel(), 'a1');
    expect(writes, 0);
  });

  testWidgets('a failing level save does not break the result', (t) async {
    repo = _LevelRaises(
      firestore: db,
      uid: 'u1',
      saving: () => Future.error(StateError('offline')),
    );
    final printed = <String?>[];
    final print = debugPrint;
    debugPrint = (message, {wrapWidth}) => printed.add(message);
    try {
      await takeExam(t);
    } finally {
      // The framework checks this is restored before the test ends.
      debugPrint = print;
    }
    expect(repo.count, 1);
    expect(printed.single, contains('onPassed failed'));
    expect(find.text('Emre completed A0'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('the result does not wait for the level to be saved', (t) async {
    repo = _LevelRaises(
      firestore: db,
      uid: 'u1',
      saving: () => Completer<void>().future,
    );
    await takeExam(t);
    expect(repo.count, 1);
    expect(find.text('Emre completed A0'), findsOneWidget);
  });
}
