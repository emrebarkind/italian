import 'package:cloud_firestore/cloud_firestore.dart';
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
import 'package:viaggio/features/today/step_card.dart';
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
        GoRoute(path: '/writing', builder: (_, _) => const Text('at /writing')),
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

  testWidgets('a day without notice: three cards, only Listen is open', (
    t,
  ) async {
    await saveProfile();
    await pump(t);
    expect(find.text('Ciao, Roma!'), findsWidgets);
    for (final k in ['listen', 'say', 'keep']) {
      expect(find.byKey(ValueKey('step-$k')), findsOneWidget);
    }
    expect(find.byKey(const ValueKey('step-notice')), findsNothing);
    expect(find.byKey(const ValueKey('step-use')), findsNothing);
    await t.tap(find.byKey(const ValueKey('step-say')));
    await t.pumpAndSettle();
    expect(location(), '/');
    await t.tap(find.byKey(const ValueKey('step-listen')));
    await t.pumpAndSettle();
    expect(location(), '/day/rome-1/story');
  });

  testWidgets('a day with notice: Listen, Notice, Say, Keep', (t) async {
    await saveProfile();
    await repo.markStepDone('rome-1', FlowStep.listen);
    await pump(t, content: FakeContentRepository(withNotice: true));
    final keys = t
        .widgetList<StepCard>(find.byType(StepCard))
        .map((c) => (c.key! as ValueKey<String>).value)
        .toList();
    expect(keys, ['step-listen', 'step-notice', 'step-say', 'step-keep']);
    expect(find.text('Listen'), findsOneWidget);
    expect(find.text('Notice'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('step-say')));
    await t.pumpAndSettle();
    expect(location(), '/');
    await t.tap(find.byKey(const ValueKey('step-notice')));
    await t.pumpAndSettle();
    expect(location(), '/day/rome-1/notice');
  });

  testWidgets('word match step copy does not promise pictures', (t) async {
    await saveProfile();
    await pump(t);
    final say = t.widget<StepCard>(find.byKey(const ValueKey('step-say')));
    expect(say.description, "Meet today's words");
    // Rome is Signor Paolo's unit.
    expect(find.text('with Signor Paolo'), findsOneWidget);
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
    final say = t.widget<StepCard>(find.byKey(const ValueKey('step-say')));
    expect(say.description, 'Find the words in the painting');
  });

  testWidgets('with Listen done only Say is tappable', (t) async {
    await saveProfile();
    await repo.startDay('rome-1');
    await repo.markStepDone('rome-1', FlowStep.listen);
    await pump(t);
    for (final k in ['listen', 'keep']) {
      await t.tap(find.byKey(ValueKey('step-$k')));
      await t.pumpAndSettle();
      expect(location(), '/', reason: k);
    }
    await t.tap(find.byKey(const ValueKey('step-say')));
    await t.pumpAndSettle();
    expect(location(), '/day/rome-1/game');
  });

  testWidgets('startDay runs once, on the first open only', (t) async {
    await saveProfile();
    await pump(t);
    await t.tap(find.byKey(const ValueKey('step-listen')));
    await t.pumpAndSettle();
    var data = (await db.doc('users/u1/days/rome-1').get()).data()!;
    expect(data['startedAt'], isNotNull);

    // Day already has progress: opening a step must not rewrite startedAt.
    await db.doc('users/u1/days/rome-1').set({'startedAt': 'sentinel'});
    await repo.markStepDone('rome-1', FlowStep.listen);
    router.go('/');
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('step-say')));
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
    await repo.markStepDone('rome-1', FlowStep.say);
    await repo.markStepDone('rome-1', FlowStep.listen);
    await pump(t);
    await t.tap(find.byKey(const ValueKey('step-keep')));
    await t.pumpAndSettle();
    expect(router.state.uri.toString(), '/review?dayId=rome-1');
  });

  testWidgets('after Say the button goes to Keep, scene played or not', (
    t,
  ) async {
    await saveProfile();
    for (final s in [FlowStep.listen, FlowStep.say, FlowStep.use]) {
      await repo.markStepDone('rome-1', s);
    }
    await pump(t);
    await t.tap(find.byKey(const ValueKey('today-cta')));
    await t.pumpAndSettle();
    expect(router.state.uri.toString(), '/review?dayId=rome-1');
  });

  testWidgets('next calendar day shows day 2', (t) async {
    await saveProfile();
    await repo.completeDay('rome-1', DateTime(2026, 12, 21, 20));
    await pump(t);
    expect(find.text('Day 2'), findsOneWidget);
    expect(find.text('Come back tomorrow'), findsNothing);
    await t.tap(find.byKey(const ValueKey('step-listen')));
    await t.pumpAndSettle();
    expect(location(), '/day/rome-2/story');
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
    expect(find.byKey(const ValueKey('step-say')), findsNothing);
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
    expect(find.byKey(const ValueKey('step-say')), findsNothing);
    expect(find.byKey(const ValueKey('review-entry')), findsOneWidget);
    final before = content.dayCalls;
    content.failDay = false;
    await t.tap(find.byKey(const ValueKey('day-retry')));
    await t.pumpAndSettle();
    expect(content.dayCalls, greaterThan(before));
    expect(find.byKey(const ValueKey('step-say')), findsOneWidget);
  });

  testWidgets('opening a step logs flow_step_start', (t) async {
    await saveProfile();
    await pump(t);
    await t.tap(find.byKey(const ValueKey('step-listen')));
    await t.pumpAndSettle();
    expect(analytics.named('flow_step_start'), [
      {'day': 'rome-1', 'step': 'listen'},
    ]);
  });

  testWidgets('reopening a finished step logs no new flow_step_start', (
    t,
  ) async {
    await saveProfile();
    await repo.markStepDone('rome-1', FlowStep.say);
    await pump(t);
    await t.tap(find.byKey(const ValueKey('step-say')));
    await t.pumpAndSettle();
    expect(analytics.named('flow_step_start'), isEmpty);
  });

  testWidgets('Today has no In Italy Now entry', (t) async {
    await saveProfile();
    await pump(t);
    expect(find.byKey(const ValueKey('italy-now-entry')), findsNothing);
    expect(find.text('In Italy Now'), findsNothing);
  });

  testWidgets('Today opens with Gatto: a recent mistake, else a hello', (
    t,
  ) async {
    await saveProfile();
    await pump(t);
    expect(find.text('Ciao Emre! Pronto?'), findsOneWidget);
  });

  testWidgets('Today opens with the latest correction', (t) async {
    await saveProfile();
    await db.doc('users/u1/chatSessions/s1').set({
      'status': 'ended',
      'startedAt': Timestamp.fromDate(DateTime.utc(2026, 12, 21)),
      'summary': {
        'corrections': [
          {'said': 'la conta', 'better': 'il conto'},
        ],
      },
    });
    await pump(t);
    expect(
      find.text(
        'Ciao Emre! Last time you said "la conta". '
        'Let\'s try "il conto" again today.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('weekly writing card shows when due and opens /writing', (
    t,
  ) async {
    await saveProfile();
    await pump(t);
    // The redesigned Today has no scrolling list: the card is on screen.
    await t.ensureVisible(find.byKey(const ValueKey('weekly-writing-entry')));
    await t.tap(find.byKey(const ValueKey('weekly-writing-entry')));
    await t.pumpAndSettle();
    expect(location(), '/writing');
  });

  testWidgets('no weekly writing card within a week of the last one', (
    t,
  ) async {
    await saveProfile();
    await repo.recordWriting(DateTime(2026, 12, 18, 20));
    await pump(t);
    expect(find.byKey(const ValueKey('weekly-writing-entry')), findsNothing);
  });

  testWidgets('weekly writing also shows when the days are all done', (
    t,
  ) async {
    await saveProfile();
    await repo.completeDay('rome-1', DateTime(2026, 12, 22, 8));
    await pump(t);
    expect(find.byKey(const ValueKey('weekly-writing-entry')), findsOneWidget);
  });
}
