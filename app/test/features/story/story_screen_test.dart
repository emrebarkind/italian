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
import 'package:viaggio/features/story/story_screen.dart';
import 'package:viaggio/features/story/word_sheet.dart';

import '../../support/fakes.dart';
import '../../support/recording_analytics.dart';

void main() {
  late FakeFirebaseFirestore db;
  late UserRepository repo;
  late RecordingAnalytics analytics;
  late GoRouter router;
  late FakeNarrationPlayer player;

  setUp(() {
    db = FakeFirebaseFirestore();
    repo = UserRepository(firestore: db, uid: 'u1');
    analytics = RecordingAnalytics();
    player = FakeNarrationPlayer();
  });

  Future<void> pump(
    WidgetTester t, {
    Story? Function(Story)? story,
    bool gameDone = true,
    UserRepository? userRepo,
  }) async {
    if (gameDone) await repo.markStepDone('rome-1', FlowStep.say);
    await t.binding.setSurfaceSize(const Size(430, 1600));
    addTearDown(() => t.binding.setSurfaceSize(null));
    router = GoRouter(
      initialLocation: '/day/rome-1/story',
      routes: [
        GoRoute(
          path: '/day/:dayId/story',
          builder: (_, s) => StoryScreen(dayId: s.pathParameters['dayId']!),
        ),
        GoRoute(path: '/today', builder: (_, _) => const Text('at /today')),
        GoRoute(path: '/chat', builder: (_, _) => const Text('chat')),
      ],
    );
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          userRepositoryProvider.overrideWithValue(userRepo ?? repo),
          analyticsProvider.overrideWithValue(analytics),
          contentRepositoryProvider.overrideWithValue(
            FakeContentRepository(storyOverride: story),
          ),
          nowProvider.overrideWithValue(() => DateTime(2026, 12, 22, 9)),
          audioPlayerFactoryProvider.overrideWithValue(() => player),
        ],
        child: MaterialApp.router(
          theme: buildTheme(RegionPalette.rome),
          routerConfig: router,
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  Story withoutAudio(Story s) =>
      Story(id: s.id, title: s.title, category: s.category, body: s.body);

  testWidgets('renders category, title and body with word highlights', (
    t,
  ) async {
    await pump(t);
    expect(find.text('Arrival'), findsOneWidget);
    expect(find.text('Ciao, Roma!'), findsWidgets);
    expect(
      find.textContaining('You step off the train', findRichText: true),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('word-w_ciao')), findsOneWidget);
  });

  testWidgets('story renders without audio', (t) async {
    await pump(t, story: withoutAudio);
    expect(find.byKey(const ValueKey('narration-player')), findsNothing);
    expect(find.text('Ciao, Roma!'), findsWidgets);
    expect(
      find.textContaining('You step off the train', findRichText: true),
      findsOneWidget,
    );
  });

  testWidgets('narration player shows when audio exists and toggles speed', (
    t,
  ) async {
    await pump(t);
    expect(find.byKey(const ValueKey('narration-player')), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('narration-play')));
    await t.pump();
    expect(
      player.calls,
      containsAllInOrder([
        'load:https://cdn.sanity.io/files/test/production/story_rome_1.mp3',
        'play',
      ]),
    );
    await t.tap(find.byKey(const ValueKey('narration-speed')));
    await t.pump();
    expect(player.speed, 0.75);
  });

  testWidgets('a failing speed change shows a snackbar, no crash', (t) async {
    await pump(t);
    player.throwOnSpeed = true;
    await t.tap(find.byKey(const ValueKey('narration-speed')));
    await t.pumpAndSettle();
    expect(find.text('Audio unavailable right now.'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('progress error shows Retry instead of a spinner', (t) async {
    final flaky = FlakyUserRepository(db, dayFailures: 1 << 20);
    await pump(t, userRepo: flaky);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.byKey(const ValueKey('progress-retry')), findsOneWidget);
    flaky.dayFailures = 0;
    await t.tap(find.byKey(const ValueKey('progress-retry')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('story-done')), findsOneWidget);
  });

  testWidgets('no translation toggle at A0 (translationEn null)', (t) async {
    await pump(t);
    expect(find.text('Show translation'), findsNothing);
  });

  testWidgets('translation toggle appears when translationEn exists', (
    t,
  ) async {
    await pump(
      t,
      story: (s) => Story(
        id: s.id,
        title: s.title,
        category: s.category,
        body: s.body,
        translationEn: 'Italian full translation text',
      ),
    );
    expect(find.text('Italian full translation text'), findsNothing);
    await t.ensureVisible(find.text('Show translation'));
    await t.tap(find.text('Show translation'));
    await t.pumpAndSettle();
    expect(find.text('Italian full translation text'), findsOneWidget);
    expect(find.text('Hide translation'), findsOneWidget);
  });

  testWidgets(
    'tapping a word opens the sheet; Add to cards upserts a story card',
    (t) async {
      await pump(t);
      await t.ensureVisible(find.byKey(const ValueKey('word-w_ciao')));
      await t.tap(find.byKey(const ValueKey('word-w_ciao')));
      await t.pumpAndSettle();
      expect(find.byType(WordSheet), findsOneWidget);
      expect(find.text('Add to cards'), findsOneWidget);
      await t.tap(find.text('Add to cards'));
      await t.pumpAndSettle();
      final card = await db.doc('users/u1/cards/w_ciao').get();
      expect(card.exists, isTrue);
      expect(card.data()!['source'], 'story');
      expect(card.data()!['repetitions'], 0);
    },
  );

  testWidgets('Ask Gatto opens free chat with the focus word', (t) async {
    await pump(t);
    await t.ensureVisible(find.byKey(const ValueKey('word-w_grazie')));
    await t.tap(find.byKey(const ValueKey('word-w_grazie')));
    await t.pumpAndSettle();
    await t.tap(find.text('Ask Gatto'));
    await t.pumpAndSettle();
    expect(router.state.uri.toString(), '/chat?focusWordId=w_grazie');
  });

  testWidgets('Done marks the story step and returns to Today', (t) async {
    await pump(t);
    await t.ensureVisible(find.byKey(const ValueKey('story-done')));
    await t.tap(find.byKey(const ValueKey('story-done')));
    await t.pumpAndSettle();
    final day = await db.doc('users/u1/days/rome-1').get();
    expect(day.data()!['doneSteps'], ['say', 'listen']);
    expect(router.state.uri.path, '/today');
  });

  testWidgets('listening to the story, then Done, is listening evidence', (
    t,
  ) async {
    await pump(t);
    await t.tap(find.byKey(const ValueKey('narration-play')));
    await t.pump();
    await t.ensureVisible(find.byKey(const ValueKey('story-done')));
    await t.tap(find.byKey(const ValueKey('story-done')));
    await t.pumpAndSettle();
    final ev = (await db.collection('users/u1/skills').get()).docs;
    expect(ev, hasLength(1));
    expect(ev.single.data(), containsPair('skill', 'listening'));
    expect(ev.single.data(), containsPair('score', 1.0));
    expect(ev.single.data(), containsPair('source', 'story:rome-1'));
  });

  testWidgets('Done without listening records no evidence', (t) async {
    await pump(t);
    await t.ensureVisible(find.byKey(const ValueKey('story-done')));
    await t.tap(find.byKey(const ValueKey('story-done')));
    await t.pumpAndSettle();
    expect((await db.collection('users/u1/skills').get()).docs, isEmpty);
  });

  testWidgets('opened without history, the back arrow goes to Today', (
    t,
  ) async {
    await pump(t);
    await t.tap(find.byKey(const ValueKey('story-back')));
    await t.pumpAndSettle();
    expect(router.state.uri.path, '/today');
  });

  testWidgets('Done logs the story step once, not again on a revisit', (
    t,
  ) async {
    await pump(t);
    await t.ensureVisible(find.byKey(const ValueKey('story-done')));
    await t.tap(find.byKey(const ValueKey('story-done')));
    await t.pumpAndSettle();
    expect(analytics.named('flow_step_complete'), hasLength(1));

    analytics.events.clear();
    await pump(t); // story is now done: a revisit
    await t.ensureVisible(find.byKey(const ValueKey('story-done')));
    await t.tap(find.byKey(const ValueKey('story-done')));
    await t.pumpAndSettle();
    expect(analytics.named('flow_step_complete'), isEmpty);
  });

  testWidgets('the story is the first step: open with nothing done', (t) async {
    await pump(t, gameDone: false);
    expect(find.byKey(const ValueKey('story-locked')), findsNothing);
    expect(find.byKey(const ValueKey('story-done')), findsOneWidget);
  });

  testWidgets('audio failure shows a snackbar and keeps the story', (t) async {
    player.throwOnLoad = true;
    await pump(t);
    await t.tap(find.byKey(const ValueKey('narration-play')));
    await t.pump();
    expect(find.text('Audio unavailable right now.'), findsOneWidget);
    expect(find.byKey(const ValueKey('story-done')), findsOneWidget);
  });

  testWidgets('word pronunciation failure shows the snackbar', (t) async {
    player.throwOnLoad = true;
    await pump(t);
    await t.ensureVisible(find.byKey(const ValueKey('word-w_ciao')));
    await t.tap(find.byKey(const ValueKey('word-w_ciao')));
    await t.pumpAndSettle();
    await t.tap(find.byIcon(Icons.volume_up_outlined));
    await t.pumpAndSettle();
    expect(find.text('Audio unavailable right now.'), findsOneWidget);
  });
}
