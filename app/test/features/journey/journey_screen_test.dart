import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:viaggio/app/providers.dart';
import 'package:viaggio/app/theme.dart';
import 'package:viaggio/app/region_palette.dart';
import 'package:viaggio/data/user_repository.dart';
import 'package:viaggio/domain/content/models.dart';
import 'package:viaggio/domain/progress/daily_flow.dart';
import 'package:viaggio/features/journey/journey_screen.dart';

import '../../support/fakes.dart';
import '../../support/exam_fixture.dart';

void main() {
  late FakeFirebaseFirestore db;
  late UserRepository repo;
  setUp(() {
    db = FakeFirebaseFirestore();
    repo = UserRepository(firestore: db, uid: 'u1');
  });

  Future<void> pump(
    WidgetTester t, {
    DateTime? now,
    FakeContentRepository? content,
  }) async {
    await t.binding.setSurfaceSize(const Size(430, 2400));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          userRepositoryProvider.overrideWithValue(repo),
          contentRepositoryProvider.overrideWithValue(
            content ?? FakeContentRepository(),
          ),
          nowProvider.overrideWithValue(() => now ?? DateTime(2026, 12, 22, 9)),
        ],
        child: MaterialApp(
          theme: buildTheme(RegionPalette.rome),
          home: const JourneyScreen(),
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  const ids = [
    'rome',
    'tuscany',
    'milan',
    'venice',
    'naples',
    'puglia',
    'sicily',
    'sardinia',
  ];

  testWidgets('shows all 8 regions; the 7 outside Rome carry a lock', (
    t,
  ) async {
    await pump(t);
    for (final id in ids) {
      expect(find.byKey(ValueKey('region-$id')), findsOneWidget, reason: id);
    }
    for (final id in ids.skip(1)) {
      expect(
        find.descendant(
          of: find.byKey(ValueKey('region-$id')),
          matching: find.byIcon(Icons.lock_outline),
        ),
        findsOneWidget,
        reason: id,
      );
    }
    expect(find.byKey(const ValueKey('region-lock-rome')), findsNothing);
    expect(find.byKey(const ValueKey('region-lock-sicily')), findsOneWidget);
  });

  testWidgets('a region name that already names its area is not repeated', (
    t,
  ) async {
    await pump(
      t,
      content: FakeContentRepository(
        regionList: const [
          Region(
            id: 'rome',
            name: 'Rome (Lazio)',
            order: 1,
            cefr: 'A0',
            isOpen: true,
          ),
        ],
      ),
    );
    expect(find.text('Rome (Lazio)'), findsOneWidget);
    expect(find.text('A0'), findsOneWidget);
    expect(find.text('Lazio · A0'), findsNothing);
  });

  testWidgets('regions are listed in order', (t) async {
    await pump(t);
    final ys = [
      for (final id in ids) t.getTopLeft(find.byKey(ValueKey('region-$id'))).dy,
    ];
    expect(ys, [...ys]..sort());
  });

  testWidgets('Rome shows seven day stops with their state', (t) async {
    await repo.markStepDone('rome-1', FlowStep.say);
    await repo.completeDay('rome-1', DateTime(2026, 12, 21, 20));
    await pump(t);
    for (var n = 1; n <= 7; n++) {
      expect(find.byKey(ValueKey('stop-rome-$n')), findsOneWidget);
    }
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('stop-rome-1')),
        matching: find.byIcon(Icons.check),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('stop-rome-3')),
        matching: find.byIcon(Icons.lock_outline),
      ),
      findsOneWidget,
    );
    expect(find.text('Tuscany is coming soon'), findsNothing);
  });

  testWidgets('all seven days done shows the coming soon card', (t) async {
    for (var n = 1; n <= 7; n++) {
      await repo.completeDay('rome-$n', DateTime(2026, 12, n));
    }
    await pump(t);
    expect(find.text('Tuscany is coming soon'), findsOneWidget);
  });

  testWidgets('falls back to the static region list when content has fewer', (
    t,
  ) async {
    await pump(t);
    expect(find.text('Sardinia'), findsOneWidget);
  });

  Future<void> finishRome() async {
    for (var n = 1; n <= 7; n++) {
      await repo.completeDay('rome-$n', DateTime(2026, 12, n));
    }
  }

  testWidgets('the Rome exam is locked until the seven days are done', (
    t,
  ) async {
    await pump(t, content: FakeContentRepository(exam: exam));
    expect(find.byKey(const ValueKey('exam-entry-locked')), findsOneWidget);
    expect(find.byKey(const ValueKey('exam-entry')), findsNothing);
  });

  testWidgets('days done but no approved exam: exam coming soon', (t) async {
    await finishRome();
    await pump(t);
    expect(find.byKey(const ValueKey('exam-entry-soon')), findsOneWidget);
  });

  testWidgets('days done and an approved exam: the exam opens', (t) async {
    await finishRome();
    await pump(t, content: FakeContentRepository(exam: exam));
    expect(find.byKey(const ValueKey('exam-entry')), findsOneWidget);
    expect(find.text('Take the Rome exam'), findsOneWidget);
  });

  testWidgets('a passed exam says so', (t) async {
    await finishRome();
    await db.doc('users/u1/exams/rome').set({
      'scores': {'listening': .8, 'reading': .8, 'speaking': .8, 'writing': .8},
      'passed': true,
    });
    await pump(t, content: FakeContentRepository(exam: exam));
    expect(find.text('Rome exam passed'), findsOneWidget);
  });

  testWidgets('the A0 level exam opens once the Rome exam is passed', (
    t,
  ) async {
    await pump(t, content: FakeContentRepository(exam: exam));
    expect(
      find.byKey(const ValueKey('level-exam-entry-locked')),
      findsOneWidget,
    );
    await db.doc('users/u1/exams/rome').set({
      'scores': {'listening': .8, 'reading': .8, 'speaking': .8, 'writing': .8},
      'passed': true,
    });
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('level-exam-entry')), findsOneWidget);
    expect(find.text('A0 level exam'), findsOneWidget);
  });
}
