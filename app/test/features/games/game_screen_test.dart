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
import 'package:viaggio/domain/cards/card_schedule.dart';
import 'package:viaggio/domain/content/models.dart';
import 'package:viaggio/domain/progress/daily_flow.dart';
import 'package:viaggio/domain/user/user_profile.dart';
import 'package:viaggio/domain/speech/speaking_ladder.dart';
import 'package:viaggio/features/games/game_screen.dart';
import 'package:viaggio/features/games/pattern_voice.dart';

import '../../support/fake_pattern_voice.dart';
import '../../support/fakes.dart';
import '../chat/chat_fakes.dart';
import '../../support/recording_analytics.dart';

void main() {
  late FakeFirebaseFirestore db;
  late UserRepository repo;
  late RecordingAnalytics analytics;

  setUp(() {
    db = FakeFirebaseFirestore();
    repo = UserRepository(firestore: db, uid: 'u1');
    analytics = RecordingAnalytics();
  });

  Future<void> pump(
    WidgetTester t, {
    FakeContentRepository? content,
    UserRepository? userRepo,
    GoRouter? routerOverride,
    FakePatternVoice? voice,
  }) async {
    await t.binding.setSurfaceSize(const Size(430, 1600));
    addTearDown(() => t.binding.setSurfaceSize(null));
    final router =
        routerOverride ??
        GoRouter(
          initialLocation: '/day/rome-1/game',
          routes: [
            GoRoute(
              path: '/day/:dayId/game',
              builder: (_, s) => GameScreen(dayId: s.pathParameters['dayId']!),
            ),
            GoRoute(path: '/review', builder: (_, s) => Text('at ${s.uri}')),
          ],
        );
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          userRepositoryProvider.overrideWithValue(userRepo ?? repo),
          analyticsProvider.overrideWithValue(analytics),
          contentRepositoryProvider.overrideWithValue(
            content ?? FakeContentRepository(),
          ),
          nowProvider.overrideWithValue(() => DateTime(2026, 12, 22, 9)),
          audioPlayerFactoryProvider.overrideWithValue(
            () => FakeNarrationPlayer(),
          ),
          patternVoiceFactoryProvider.overrideWithValue(() => voice),
          micPermissionProvider.overrideWithValue(
            FakeMicPermission(granted: true),
          ),
        ],
        child: MaterialApp.router(
          theme: buildTheme(RegionPalette.rome),
          routerConfig: router,
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  Future<void> next(WidgetTester t) async {
    await t.tap(find.byKey(const ValueKey('ladder-next')));
    await t.pumpAndSettle();
  }

  /// Without a voice: listen and shadow by reading, then self-report the
  /// two spoken rungs.
  Future<void> climbLadder(WidgetTester t, int patterns) async {
    for (var i = 0; i < patterns; i++) {
      await next(t);
      await next(t);
      for (var j = 0; j < 2; j++) {
        await t.pump(anticipateCountdown);
        await t.pumpAndSettle();
        await t.tap(find.byKey(const ValueKey('ladder-reveal')));
        await t.pumpAndSettle();
        await next(t);
      }
    }
  }

  /// Plays the word match to the end.
  Future<void> playWords(WidgetTester t, Day base) async {
    for (final w in base.words) {
      await t.tap(find.byKey(ValueKey('match-image-${w.id}')));
      await t.pump();
      await t.tap(find.byKey(ValueKey('match-word-${w.id}')));
      await t.pump();
    }
    await t.pumpAndSettle();
  }

  /// The two production games for the fixture's two patterns.
  Future<void> playProduction(WidgetTester t) async {
    await t.tap(find.widgetWithText(OutlinedButton, 'chiamo'));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('tile-Piacere!')));
    await t.pump();
    await t.tap(find.text('Check'));
    await t.pumpAndSettle();
  }

  testWidgets(
    'finishing adds every word as a game card, marks step, continues',
    (t) async {
      // An existing schedule must not be reset.
      final existing = CardSchedule.fromSm2(
        cardId: 'w_ciao',
        ease: 2.9,
        intervalDays: 12,
        repetitions: 4,
        due: DateTime.utc(2027, 1, 3),
      );
      await repo.upsertCard(existing, CardSource.story);
      final base = await FakeContentRepository().day('rome', 1);
      final g = base.game! as WordMatchGame;
      await pump(
        t,
        content: FakeContentRepository(
          gameOverride: WordMatchGame(items: g.items, listenRound: false),
        ),
      );
      expect(find.text('Word Match'), findsOneWidget);
      final ids = (await FakeContentRepository().day(
        'rome',
        1,
      )).words.map((w) => w.id).toList();
      for (final id in ids) {
        await t.tap(find.byKey(ValueKey('match-image-$id')));
        await t.pump();
        await t.tap(find.byKey(ValueKey('match-word-$id')));
        await t.pump();
      }
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('game-result')), findsOneWidget);
      final cards = await repo.watchCards().first;
      expect(cards.map((c) => c.schedule.cardId).toSet(), ids.toSet());
      expect(
        cards.firstWhere((c) => c.schedule.cardId == 'w_ciao').schedule,
        existing,
      );
      expect(
        cards.firstWhere((c) => c.schedule.cardId == 'w_grazie').source,
        CardSource.game,
      );
      final days = await repo.watchDays().first;
      expect(days['rome-1']!.doneSteps, contains(FlowStep.say));
      // A clean round is reading evidence of 1.0.
      final ev = (await db.collection('users/u1/skills').get()).docs.single;
      expect(ev.data(), containsPair('skill', 'reading'));
      expect(ev.data(), containsPair('score', 1.0));
      expect(ev.data(), containsPair('source', 'game:rome-1'));
      expect(find.text('Continue'), findsOneWidget);
      await t.tap(find.byKey(const ValueKey('game-continue')));
      await t.pumpAndSettle();
      expect(find.text('at /review?dayId=rome-1'), findsOneWidget);
      expect(
        analytics.named('flow_step_start'),
        contains(equals({'day': 'rome-1', 'step': 'keep'})),
      );
    },
  );

  testWidgets('the cards opened from the result can go back to Course', (
    t,
  ) async {
    final base = await FakeContentRepository().day('rome', 1);
    final g = base.game! as WordMatchGame;
    final router = GoRouter(
      initialLocation: '/course',
      routes: [
        GoRoute(
          path: '/course',
          builder: (context, _) => Scaffold(
            body: TextButton(
              onPressed: () => context.push('/day/rome-1/game'),
              child: const Text('at course'),
            ),
          ),
        ),
        GoRoute(
          path: '/day/:dayId/game',
          builder: (_, s) => GameScreen(dayId: s.pathParameters['dayId']!),
        ),
        GoRoute(
          path: '/review',
          builder: (_, _) =>
              Scaffold(appBar: AppBar(), body: const Text('at cards')),
        ),
      ],
    );
    await pump(
      t,
      routerOverride: router,
      content: FakeContentRepository(
        gameOverride: WordMatchGame(items: g.items, listenRound: false),
      ),
    );
    await t.tap(find.text('at course'));
    await t.pumpAndSettle();
    for (final w in base.words) {
      await t.tap(find.byKey(ValueKey('match-image-${w.id}')));
      await t.pump();
      await t.tap(find.byKey(ValueKey('match-word-${w.id}')));
      await t.pump();
    }
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('game-continue')));
    await t.pumpAndSettle();
    expect(find.text('at cards'), findsOneWidget);
    expect(find.byType(BackButton), findsOneWidget);
    await t.tap(find.byType(BackButton));
    await t.pumpAndSettle();
    // Back skips the finished game and lands on Course.
    expect(find.text('at course'), findsOneWidget);
    expect(find.byType(GameScreen), findsNothing);
  });

  testWidgets('the step is marked done even if adding cards fails', (t) async {
    final flaky = FlakyUserRepository(db, failCards: true);
    final base = await FakeContentRepository().day('rome', 1);
    final g = base.game! as WordMatchGame;
    await pump(
      t,
      userRepo: flaky,
      content: FakeContentRepository(
        gameOverride: WordMatchGame(items: g.items, listenRound: false),
      ),
    );
    for (final w in base.words) {
      await t.tap(find.byKey(ValueKey('match-image-${w.id}')));
      await t.pump();
      await t.tap(find.byKey(ValueKey('match-word-${w.id}')));
      await t.pump();
    }
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('game-result')), findsOneWidget);
    final days = await repo.watchDays().first;
    expect(days['rome-1']!.doneSteps, contains(FlowStep.say));
    expect(analytics.named('flow_step_complete'), hasLength(1));
  });

  testWidgets('progress error shows Retry instead of a spinner', (t) async {
    final flaky = FlakyUserRepository(db, dayFailures: 1 << 20);
    await pump(t, userRepo: flaky);
    expect(find.byKey(const ValueKey('progress-retry')), findsOneWidget);
    flaky.dayFailures = 0;
    await t.tap(find.byKey(const ValueKey('progress-retry')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('match-image-w_ciao')), findsOneWidget);
  });

  testWidgets('already played shows a link to the cards', (t) async {
    await repo.markStepDone('rome-1', FlowStep.say);
    await pump(t);
    expect(find.text('Already played — on to your cards!'), findsOneWidget);
    expect(find.text('Continue'), findsOneWidget);
    expect(find.byKey(const ValueKey('match-image-w_ciao')), findsNothing);
    await t.tap(find.byKey(const ValueKey('game-to-keep')));
    await t.pumpAndSettle();
    expect(find.text('at /review?dayId=rome-1'), findsOneWidget);
  });

  testWidgets('missing game shows not-ready message', (t) async {
    await pump(t, content: FakeContentRepository(dropGame: true));
    expect(find.text('This game is not ready yet.'), findsOneWidget);
  });

  testWidgets('finishing the game logs flow_step_complete for the game', (
    t,
  ) async {
    final base = await FakeContentRepository().day('rome', 1);
    final g = base.game! as WordMatchGame;
    await pump(
      t,
      content: FakeContentRepository(
        gameOverride: WordMatchGame(items: g.items, listenRound: false),
      ),
    );
    final ids = base.words.map((w) => w.id).toList();
    for (final id in ids) {
      await t.tap(find.byKey(ValueKey('match-image-$id')));
      await t.pump();
      await t.tap(find.byKey(ValueKey('match-word-$id')));
      await t.pump();
    }
    await t.pumpAndSettle();
    final done = analytics.named('flow_step_complete');
    expect(done, hasLength(1));
    expect(done.single['day'], 'rome-1');
    expect(done.single['step'], 'say');
    expect(done.single['seconds'], isA<int>());
  });

  testWidgets('with patterns: drill and production games come before the '
      'result; then the step is done', (t) async {
    final base = await FakeContentRepository(withNotice: true).day('rome', 1);
    final g = base.game! as WordMatchGame;
    await pump(
      t,
      content: FakeContentRepository(
        withNotice: true,
        gameOverride: WordMatchGame(items: g.items, listenRound: false),
      ),
    );
    for (final w in base.words) {
      await t.tap(find.byKey(ValueKey('match-image-${w.id}')));
      await t.pump();
      await t.tap(find.byKey(ValueKey('match-word-${w.id}')));
      await t.pump();
    }
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('game-result')), findsNothing);
    expect(analytics.named('flow_step_complete'), isEmpty);

    // The speaking ladder for each pattern (no voice: read, self-report).
    await climbLadder(t, base.patterns.length);
    // Production: fill the gap in the first pattern ("chiamo" is longest).
    expect(find.text('Fill the gap'), findsOneWidget);
    await t.tap(find.widgetWithText(OutlinedButton, 'chiamo'));
    await t.pumpAndSettle();
    // Then build the second one ("Piacere!").
    expect(find.text('Build the sentence'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('tile-Piacere!')));
    await t.pump();
    await t.tap(find.text('Check'));
    await t.pumpAndSettle();

    expect(find.byKey(const ValueKey('game-result')), findsOneWidget);
    expect(analytics.named('flow_step_complete').single['step'], 'say');
  });

  testWidgets('a wrong production answer nudges and lets you retry', (t) async {
    final base = await FakeContentRepository(withNotice: true).day('rome', 1);
    final g = base.game! as WordMatchGame;
    await pump(
      t,
      content: FakeContentRepository(
        withNotice: true,
        gameOverride: WordMatchGame(items: g.items, listenRound: false),
      ),
    );
    for (final w in base.words) {
      await t.tap(find.byKey(ValueKey('match-image-${w.id}')));
      await t.pump();
      await t.tap(find.byKey(ValueKey('match-word-${w.id}')));
      await t.pump();
    }
    await t.pumpAndSettle();
    await climbLadder(t, base.patterns.length);
    final wrong = t
        .widgetList<OutlinedButton>(find.byType(OutlinedButton))
        .map((b) => (b.child! as Text).data!)
        .firstWhere((o) => o != 'chiamo');
    await t.tap(find.widgetWithText(OutlinedButton, wrong));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('practice-wrong')), findsOneWidget);
    expect(find.text('Fill the gap'), findsOneWidget);
  });

  testWidgets('spoken answers in the ladder become speaking evidence; the '
      "day's patterns become lesson chunk cards once", (t) async {
    final base = await FakeContentRepository(withNotice: true).day('rome', 1);
    final g = base.game! as WordMatchGame;
    final voice = FakePatternVoice(
      heard: ['Ciao, mi chiamo Sam', 'ciao mi chiamo sam', 'piacere', 'ciao'],
    );
    await pump(
      t,
      voice: voice,
      content: FakeContentRepository(
        withNotice: true,
        gameOverride: WordMatchGame(items: g.items, listenRound: false),
      ),
    );
    await playWords(t, base);
    for (var i = 0; i < base.patterns.length; i++) {
      await next(t);
      await t.tap(find.byKey(const ValueKey('ladder-speak-along')));
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      await t.pumpAndSettle();
      await next(t);
      for (var j = 0; j < 2; j++) {
        await t.pump(anticipateCountdown);
        await t.pumpAndSettle();
        await t.tap(find.byKey(const ValueKey('ladder-hold')));
        await t.pumpAndSettle();
        await next(t);
      }
    }
    // Shadowing is never sent: four scored answers, four transcriptions.
    expect(voice.transcribed, 4);
    await playProduction(t);
    expect(find.byKey(const ValueKey('game-result')), findsOneWidget);

    final skills = (await db.collection('users/u1/skills').get()).docs
        .map((d) => d.data())
        .toList();
    final speaking = skills.singleWhere((e) => e['skill'] == 'speaking');
    expect(speaking['score'], 0.75);
    expect(speaking['source'], 'say:rome-1');

    final chunks = [
      for (final c in await repo.watchCards().first)
        if (c.lessonChunk) c,
    ];
    expect(chunks.map((c) => c.front).toSet(), {
      'Ciao, mi chiamo Sam.',
      'Piacere!',
    });
    expect(chunks.every((c) => c.source == CardSource.game), isTrue);
  });

  testWidgets('without a voice the ladder finishes and records no speaking', (
    t,
  ) async {
    final base = await FakeContentRepository(withNotice: true).day('rome', 1);
    final g = base.game! as WordMatchGame;
    await pump(
      t,
      content: FakeContentRepository(
        withNotice: true,
        gameOverride: WordMatchGame(items: g.items, listenRound: false),
      ),
    );
    await playWords(t, base);
    await climbLadder(t, base.patterns.length);
    await playProduction(t);
    expect(find.byKey(const ValueKey('game-result')), findsOneWidget);
    final skills = await db.collection('users/u1/skills').get();
    expect(skills.docs.where((d) => d['skill'] == 'speaking'), isEmpty);
    // The chunk cards are there all the same.
    final cards = await repo.watchCards().first;
    expect(cards.where((c) => c.lessonChunk), hasLength(2));
  });
}
