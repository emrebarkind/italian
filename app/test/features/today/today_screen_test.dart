import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:viaggio/app/providers.dart';
import 'package:viaggio/app/region_palette.dart';
import 'package:viaggio/app/theme.dart';
import 'package:viaggio/data/user_repository.dart';
import 'package:viaggio/domain/progress/daily_flow.dart';
import 'package:viaggio/features/today/today_screen.dart';

import '../../support/fakes.dart';

void main() {
  late FakeFirebaseFirestore db;
  late UserRepository repo;
  late GoRouter router;
  final now = DateTime(2026, 12, 22, 9);

  setUp(() {
    db = FakeFirebaseFirestore();
    repo = UserRepository(firestore: db, uid: 'u1');
  });

  Future<void> saveProfile({int streak = 0}) =>
      db.collection('users').doc('u1').set({
        'name': 'Emre', 'reason': 'travel', 'interests': <String>[],
        'measuredLevel': 'a0', 'dailyMinutes': 10, 'reminderTime': '08:00',
        'timezone': 'UTC',
        'streak': {'current': streak, 'longest': streak, 'freezes': 1},
      });

  Future<void> pump(WidgetTester t) async {
    await t.binding.setSurfaceSize(const Size(430, 1600));
    addTearDown(() => t.binding.setSurfaceSize(null));
    router = GoRouter(routes: [
      GoRoute(path: '/', builder: (_, _) => const TodayScreen()),
      GoRoute(
          path: '/day/:dayId/:step',
          builder: (_, s) => Text('at ${s.uri.path}')),
      GoRoute(path: '/review', builder: (_, _) => const Text('at /review')),
      GoRoute(path: '/journey', builder: (_, _) => const Text('at /journey')),
    ]);
    await t.pumpWidget(ProviderScope(
      overrides: [
        userRepositoryProvider.overrideWithValue(repo),
        contentRepositoryProvider.overrideWithValue(FakeContentRepository()),
        nowProvider.overrideWithValue(() => now),
      ],
      child: MaterialApp.router(
        theme: buildTheme(RegionPalette.rome),
        routerConfig: router,
      ),
    ));
    await t.pumpAndSettle();
  }

  String location() => router.state.uri.path;

  testWidgets('shows day 1 with four step cards; only Game is open',
      (t) async {
    await saveProfile();
    await pump(t);
    expect(find.text('Ciao, Roma!'), findsWidgets);
    for (final k in ['game', 'story', 'chat', 'review']) {
      expect(find.byKey(ValueKey('step-$k')), findsOneWidget);
    }
    await t.tap(find.byKey(const ValueKey('step-story')));
    await t.pumpAndSettle();
    expect(location(), '/');
    await t.tap(find.byKey(const ValueKey('step-game')));
    await t.pumpAndSettle();
    expect(location(), '/day/rome-1/game');
  });

  testWidgets('with game done only Story is tappable', (t) async {
    await saveProfile();
    await repo.startDay('rome-1');
    await repo.markStepDone('rome-1', FlowStep.game);
    await pump(t);
    for (final k in ['game', 'chat', 'review']) {
      await t.tap(find.byKey(ValueKey('step-$k')));
      await t.pumpAndSettle();
      expect(location(), '/', reason: k);
    }
    await t.tap(find.byKey(const ValueKey('step-story')));
    await t.pumpAndSettle();
    expect(location(), '/day/rome-1/story');
  });

  testWidgets('startDay runs once, on the first open only', (t) async {
    await saveProfile();
    await pump(t);
    await t.tap(find.byKey(const ValueKey('step-game')));
    await t.pumpAndSettle();
    var data = (await db.doc('users/u1/days/rome-1').get()).data()!;
    expect(data['startedAt'], isNotNull);

    // Day already has progress: opening a step must not rewrite startedAt.
    await db.doc('users/u1/days/rome-1').set({'startedAt': 'sentinel'});
    await repo.markStepDone('rome-1', FlowStep.game);
    router.go('/');
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('step-story')));
    await t.pumpAndSettle();
    data = (await db.doc('users/u1/days/rome-1').get()).data()!;
    expect(data['startedAt'], 'sentinel');
  });

  testWidgets('day completed today: come back tomorrow, streak, review',
      (t) async {
    await saveProfile(streak: 3);
    await repo.completeDay('rome-1', DateTime(2026, 12, 22, 8));
    await pump(t);
    expect(find.text('Come back tomorrow'), findsOneWidget);
    expect(find.text('3-day streak'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('review-entry')));
    await t.pumpAndSettle();
    expect(location(), '/review');
  });

  testWidgets('next calendar day shows day 2', (t) async {
    await saveProfile();
    await repo.completeDay('rome-1', DateTime(2026, 12, 21, 20));
    await pump(t);
    expect(find.text('Day 2'), findsOneWidget);
    expect(find.text('Come back tomorrow'), findsNothing);
    await t.tap(find.byKey(const ValueKey('step-game')));
    await t.pumpAndSettle();
    expect(location(), '/day/rome-2/game');
  });

  testWidgets('all seven days done: Tuscany is coming soon', (t) async {
    await saveProfile();
    for (var n = 1; n <= 7; n++) {
      await repo.completeDay('rome-$n', DateTime(2026, 12, n));
    }
    await pump(t);
    expect(find.text('Tuscany is coming soon'), findsOneWidget);
    expect(find.byKey(const ValueKey('review-entry')), findsOneWidget);
  });
}
