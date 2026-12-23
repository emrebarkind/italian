import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:viaggio/app/providers.dart';
import 'package:viaggio/app/region_palette.dart';
import 'package:viaggio/app/theme.dart';
import 'package:viaggio/data/analytics.dart';
import 'package:viaggio/data/user_repository.dart';
import 'package:viaggio/domain/content/models.dart';
import 'package:viaggio/domain/progress/daily_flow.dart';
import 'package:viaggio/features/today/today_screen.dart';

import '../../support/fakes.dart';
import '../../support/recording_analytics.dart';

void main() {
  late FakeFirebaseFirestore db;
  late UserRepository repo;
  late RecordingAnalytics analytics;
  late GoRouter router;
  late FakeReminderScheduler scheduler;
  final now = DateTime(2026, 12, 22, 9);

  setUp(() {
    db = FakeFirebaseFirestore();
    scheduler = FakeReminderScheduler();
    repo = UserRepository(firestore: db, uid: 'u1');
    analytics = RecordingAnalytics();
  });

  Future<void> saveProfile({int streak = 0}) =>
      db.collection('users').doc('u1').set({
        'name': 'Emre',
        'reason': 'travel',
        'interests': <String>[],
        'measuredLevel': 'a0',
        'dailyMinutes': 10,
        'reminderTime': '08:00',
        'timezone': 'UTC',
        'streak': {'current': streak, 'longest': streak, 'freezes': 1},
      });

  Future<void> pump(
    WidgetTester t, {
    FakeContentRepository? content,
    DateTime Function()? clock,
  }) async {
    await t.binding.setSurfaceSize(const Size(430, 1600));
    addTearDown(() => t.binding.setSurfaceSize(null));
    router = GoRouter(
      routes: [
        GoRoute(path: '/', builder: (_, _) => const TodayScreen()),
        GoRoute(
          path: '/day/:dayId/:step',
          builder: (_, s) => Text('at ${s.uri.path}'),
        ),
        GoRoute(path: '/review', builder: (_, _) => const Text('at /review')),
        GoRoute(path: '/journey', builder: (_, _) => const Text('at /journey')),
        GoRoute(path: '/chat', builder: (_, _) => const Text('at /chat')),
        GoRoute(
          path: '/italy-now',
          builder: (_, _) => const Text('at /italy-now'),
        ),
      ],
    );
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          userRepositoryProvider.overrideWithValue(repo),
          analyticsProvider.overrideWithValue(analytics),
          contentRepositoryProvider.overrideWithValue(
            content ?? FakeContentRepository(),
          ),
          nowProvider.overrideWithValue(clock ?? () => now),
          reminderSchedulerProvider.overrideWithValue(scheduler),
        ],
        child: MaterialApp.router(
          theme: buildTheme(RegionPalette.rome),
          routerConfig: router,
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  String location() => router.state.uri.path;

  testWidgets('shows day 1 with four step cards; only Game is open', (t) async {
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

  testWidgets('word match step copy does not promise pictures', (t) async {
    await saveProfile();
    await pump(t);
    expect(find.text("Meet today's words"), findsOneWidget);
    expect(find.text('Match the words to pictures'), findsNothing);
  });

  testWidgets('painting step copy names the painting', (t) async {
    await saveProfile();
    await pump(
      t,
      content: FakeContentRepository(
        gameOverride: const PaintingWordGame(
          imageUrl: 'https://example.com/p.png',
          artworkTitle: 'Art',
          artist: 'Someone',
          year: '1500',
          hotspots: [],
        ),
      ),
    );
    expect(find.text('Find the words in the painting'), findsOneWidget);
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

  testWidgets('day completed today: come back tomorrow, streak, review', (
    t,
  ) async {
    await saveProfile(streak: 3);
    await repo.completeDay('rome-1', DateTime(2026, 12, 22, 8));
    await pump(t);
    expect(find.text('Come back tomorrow'), findsOneWidget);
    expect(find.text('3-day streak'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('review-entry')));
    await t.pumpAndSettle();
    expect(location(), '/review');
  });

  testWidgets('reconciles a missed day once on load (freeze consumed)', (
    t,
  ) async {
    await db.collection('users').doc('u1').set({
      'name': 'Emre',
      'reason': 'travel',
      'interests': <String>[],
      'measuredLevel': 'a0',
      'dailyMinutes': 10,
      'reminderTime': '08:00',
      'timezone': 'UTC',
      'streak': {
        'current': 3,
        'longest': 3,
        'freezes': 1,
        'lastActiveDate': '2026-12-20',
      },
    });
    await pump(t);
    final s = (await db.doc('users/u1').get()).data()!['streak'] as Map;
    expect(s['freezes'], 0);
    expect(s['current'], 3);
    expect(s['lastActiveDate'], '2026-12-21');
  });

  testWidgets('re-applies the reminder once on load and stores IANA tz', (
    t,
  ) async {
    await saveProfile();
    await pump(t);
    await settle(t);
    expect(scheduler.scheduled, ['08:00']);
    expect((await db.doc('users/u1').get()).data()!['timezone'], 'Europe/Rome');
  });

  testWidgets('review step opens the review session for its day', (t) async {
    await saveProfile();
    await repo.markStepDone('rome-1', FlowStep.game);
    await repo.markStepDone('rome-1', FlowStep.story);
    await repo.markStepDone('rome-1', FlowStep.chat);
    await pump(t);
    await t.tap(find.byKey(const ValueKey('step-review')));
    await t.pumpAndSettle();
    expect(router.state.uri.toString(), '/review?dayId=rome-1');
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

  testWidgets('left open past midnight: the next day unlocks by itself', (
    t,
  ) async {
    await saveProfile();
    await repo.completeDay('rome-1', DateTime(2026, 12, 22, 8));
    var clock = DateTime(2026, 12, 22, 23, 59, 50);
    await pump(t, clock: () => clock);
    expect(find.text('Come back tomorrow'), findsOneWidget);

    clock = DateTime(2026, 12, 23, 0, 0, 5);
    await t.pump(const Duration(seconds: 15));
    await t.pumpAndSettle();
    expect(find.text('Come back tomorrow'), findsNothing);
    expect(find.text('Day 2'), findsOneWidget);
  });

  testWidgets('resuming the app on a new day unlocks the next day', (t) async {
    await saveProfile();
    await repo.completeDay('rome-1', DateTime(2026, 12, 22, 8));
    var clock = DateTime(2026, 12, 22, 21);
    await pump(t, clock: () => clock);
    expect(find.text('Come back tomorrow'), findsOneWidget);

    // Backgrounded overnight: the midnight timer may not have fired.
    for (final s in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      t.binding.handleAppLifecycleStateChanged(s);
    }
    clock = DateTime(2026, 12, 23, 7);
    for (final s in [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      t.binding.handleAppLifecycleStateChanged(s);
    }
    await t.pumpAndSettle();
    expect(find.text('Day 2'), findsOneWidget);
  });

  testWidgets('come back tomorrow offers free chat with Gatto', (t) async {
    await saveProfile();
    await repo.completeDay('rome-1', DateTime(2026, 12, 22, 8));
    await pump(t);
    await t.tap(find.byKey(const ValueKey('free-chat-entry')));
    await t.pumpAndSettle();
    expect(location(), '/chat');
  });

  testWidgets('all days done also offers free chat with Gatto', (t) async {
    await saveProfile();
    for (var n = 1; n <= 7; n++) {
      await repo.completeDay('rome-$n', DateTime(2026, 12, n));
    }
    await pump(t);
    expect(find.text('Chat with Gatto'), findsOneWidget);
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

  testWidgets('day with a missing game is not ready: no cards, no startDay', (
    t,
  ) async {
    await saveProfile();
    await pump(t, content: FakeContentRepository(dropGame: true));
    expect(
      find.text("Today's chapter isn't ready yet \u2014 check back soon."),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('step-game')), findsNothing);
    expect(find.byKey(const ValueKey('review-entry')), findsOneWidget);
    expect((await db.collection('users/u1/days').get()).docs, isEmpty);
  });

  testWidgets('content error shows Retry, which refetches', (t) async {
    await saveProfile();
    final content = FakeContentRepository(failDay: true);
    await pump(t, content: content);
    expect(
      find.text("Can't load today's chapter. Check your connection."),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('step-game')), findsNothing);
    expect(find.byKey(const ValueKey('review-entry')), findsOneWidget);
    final before = content.dayCalls;
    content.failDay = false;
    await t.tap(find.byKey(const ValueKey('day-retry')));
    await t.pumpAndSettle();
    expect(content.dayCalls, greaterThan(before));
    expect(find.byKey(const ValueKey('step-game')), findsOneWidget);
  });

  testWidgets('opening a step logs flow_step_start', (t) async {
    await saveProfile();
    await pump(t);
    await t.tap(find.byKey(const ValueKey('step-game')));
    await t.pumpAndSettle();
    expect(analytics.named('flow_step_start'), [
      {'day': 'rome-1', 'step': 'game'},
    ]);
  });

  testWidgets('reopening a finished step logs no new flow_step_start', (
    t,
  ) async {
    await saveProfile();
    await repo.markStepDone('rome-1', FlowStep.game);
    await pump(t);
    await t.tap(find.byKey(const ValueKey('step-game')));
    await t.pumpAndSettle();
    expect(analytics.named('flow_step_start'), isEmpty);
  });

  Future<void> openItalyNow(WidgetTester t) async {
    expect(find.byKey(const ValueKey('italy-now-entry')), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('italy-now-entry')));
    await t.pumpAndSettle();
    expect(find.text('at /italy-now'), findsOneWidget);
  }

  testWidgets('In Italy Now entry on an active day', (t) async {
    await saveProfile();
    await pump(t);
    expect(find.text('Survival phrases and tips, offline.'), findsOneWidget);
    await openItalyNow(t);
  });

  testWidgets('In Italy Now entry when all days are done', (t) async {
    await saveProfile();
    for (var n = 1; n <= 7; n++) {
      await repo.completeDay('rome-$n', DateTime(2026, 12, 10 + n));
    }
    await pump(t);
    expect(find.text('Tuscany is coming soon'), findsOneWidget);
    await openItalyNow(t);
  });

  testWidgets('In Italy Now is highlighted when the trip is a week away', (
    t,
  ) async {
    await saveProfile();
    await db.doc('users/u1').update({'tripDate': '2026-12-27'});
    await pump(t);
    expect(
      find.text('Your trip is close: survival phrases, offline.'),
      findsOneWidget,
    );
  });
}
