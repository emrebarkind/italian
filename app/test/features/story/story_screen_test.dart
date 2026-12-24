import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:viaggio/app/providers.dart';
import 'package:viaggio/app/region_palette.dart';
import 'package:viaggio/app/theme.dart';
import 'package:viaggio/data/analytics.dart';
import 'package:viaggio/data/user_repository.dart';
import 'package:viaggio/domain/assessment/skill.dart';
import 'package:viaggio/domain/content/models.dart';
import 'package:viaggio/domain/progress/daily_flow.dart';
import 'package:viaggio/features/story/story_screen.dart';
import 'package:viaggio/features/story/gloss_sheet.dart';
import 'package:viaggio/features/story/word_sheet.dart';
import 'package:viaggio/ui/gatto_stage.dart';

import '../../support/fakes.dart';
import '../../support/recording_analytics.dart';
import '../../support/story_text.dart';

/// Skill evidence can be written but not read.
class _NoEvidenceCheck extends UserRepository {
  _NoEvidenceCheck(FakeFirebaseFirestore db) : super(firestore: db, uid: 'u1');

  @override
  Stream<List<SkillEvidence>> watchSkillEvidence() =>
      Stream.error(Exception('offline'));
}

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
    List<LessonPattern>? patterns,
    String dayId = 'rome-1',
  }) async {
    if (gameDone) await repo.markStepDone('rome-1', FlowStep.say);
    await t.binding.setSurfaceSize(const Size(430, 1600));
    addTearDown(() => t.binding.setSurfaceSize(null));
    router = GoRouter(
      initialLocation: '/day/$dayId/story',
      routes: [
        GoRoute(
          path: '/day/:dayId/story',
          builder: (_, s) => StoryScreen(dayId: s.pathParameters['dayId']!),
        ),
        GoRoute(path: '/course', builder: (_, _) => const Text('at /course')),
        GoRoute(path: '/chat', builder: (_, _) => const Text('chat')),
      ],
    );
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          userRepositoryProvider.overrideWithValue(userRepo ?? repo),
          analyticsProvider.overrideWithValue(analytics),
          contentRepositoryProvider.overrideWithValue(
            FakeContentRepository(storyOverride: story, patterns: patterns),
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
    expect(find.byKey(const ValueKey('story-text')), findsOneWidget);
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

  testWidgets('narration player shows when audio exists and plays', (t) async {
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
  });

  testWidgets('the speed control cycles 1 -> 0.75 -> 0.85 -> 1', (t) async {
    await pump(t);
    final speed = find.byKey(const ValueKey('narration-speed'));
    expect(find.descendant(of: speed, matching: find.text('1x')), findsOne);
    final seen = <double>[];
    for (final label in ['0.75x', '0.85x', '1x']) {
      await t.tap(speed);
      await t.pump();
      seen.add(player.speed);
      expect(find.descendant(of: speed, matching: find.text(label)), findsOne);
    }
    expect(seen, [0.75, 0.85, 1.0]);
    expect(t.getSize(speed).height, greaterThanOrEqualTo(44));
  });

  testWidgets('Replay sentence seeks to the start of the sentence', (t) async {
    await pump(
      t,
      story: (s) => Story(
        id: s.id,
        title: s.title,
        category: s.category,
        body: s.body,
        audioUrl: s.audioUrl,
        alignment: const [
          (charStart: 0, startSec: 0.0),
          (charStart: 83, startSec: 4.0),
          (charStart: 400, startSec: 20.0),
        ],
      ),
    );
    await t.tap(find.byKey(const ValueKey('narration-play')));
    await t.pump();
    player.positions.add(const Duration(seconds: 6));
    await t.pump();
    player.calls.clear();
    final replay = find.byKey(const ValueKey('narration-replay'));
    expect(t.getSize(replay).height, greaterThanOrEqualTo(44));
    await t.tap(replay);
    await t.pump();
    expect(player.calls, ['seek:4000', 'play']);
  });

  testWidgets('without alignment there is no Replay sentence', (t) async {
    await pump(
      t,
      story: (s) => Story(
        id: s.id,
        title: s.title,
        category: s.category,
        body: s.body,
        audioUrl: s.audioUrl,
      ),
    );
    expect(find.byKey(const ValueKey('narration-play')), findsOneWidget);
    expect(find.byKey(const ValueKey('narration-replay')), findsNothing);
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
      await tapStoryWord(t, 'Ciao');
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
    await tapStoryWord(t, 'Grazie');
    await t.tap(find.text('Ask Gatto'));
    await t.pumpAndSettle();
    expect(router.state.uri.toString(), '/chat?focusWordId=w_grazie');
  });

  testWidgets('Done marks the story step and returns to Course', (t) async {
    await pump(t);
    await t.ensureVisible(find.byKey(const ValueKey('story-done')));
    await t.tap(find.byKey(const ValueKey('story-done')));
    await t.pumpAndSettle();
    final day = await db.doc('users/u1/days/rome-1').get();
    expect(day.data()!['doneSteps'], ['say', 'listen']);
    expect(router.state.uri.path, '/course');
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

  for (final (name, dayId, story) in [
    ('a day that does not exist', 'nope', null),
    ('a story that is not ready', 'rome-1', (Story _) => null),
  ]) {
    testWidgets('$name leads back to Course', (t) async {
      await pump(t, dayId: dayId, story: story);
      await t.tap(find.text('Back to Course'));
      await t.pumpAndSettle();
      expect(router.state.uri.path, '/course');
    });
  }

  testWidgets('opened without history, the back arrow goes to Course', (
    t,
  ) async {
    await pump(t);
    await t.tap(find.byKey(const ValueKey('story-back')));
    await t.pumpAndSettle();
    expect(router.state.uri.path, '/course');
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

  testWidgets('replaying the story of a finished day logs and stores nothing', (
    t,
  ) async {
    await repo.completeDay('rome-1', DateTime(2026, 12, 20, 9));
    await repo.addSkillEvidence(
      SkillEvidence(
        skill: Skill.listening,
        score: 1,
        at: DateTime.utc(2026, 12, 20),
        source: 'story:rome-1',
      ),
    );
    Future<List<Object?>> stored() async => [
      (await db.doc('users/u1/days/rome-1').get()).data(),
      for (final d in (await db.collection('users/u1/skills').get()).docs)
        d.data(),
    ];
    final before = await stored();
    await pump(t, gameDone: false);
    await t.tap(find.byKey(const ValueKey('narration-play')));
    await t.pump();
    await t.ensureVisible(find.byKey(const ValueKey('story-done')));
    await t.tap(find.byKey(const ValueKey('story-done')));
    await t.pumpAndSettle();
    expect(router.state.uri.path, '/course');
    expect(analytics.named('flow_step_complete'), isEmpty);
    expect(await stored(), before);
  });

  testWidgets('replaying with sound after a silent first play is evidence', (
    t,
  ) async {
    await repo.completeDay('rome-1', DateTime(2026, 12, 20, 9));
    await pump(t, gameDone: false);
    await t.tap(find.byKey(const ValueKey('narration-play')));
    await t.pump();
    await t.ensureVisible(find.byKey(const ValueKey('story-done')));
    await t.tap(find.byKey(const ValueKey('story-done')));
    await t.pumpAndSettle();
    final e = (await repo.watchSkillEvidence().first).single;
    expect(e.skill, Skill.listening);
    expect(e.source, 'story:rome-1');
    expect(analytics.named('flow_step_complete'), isEmpty);
  });

  testWidgets('a replay whose evidence check fails still finishes quietly', (
    t,
  ) async {
    await repo.completeDay('rome-1', DateTime(2026, 12, 20, 9));
    await pump(t, gameDone: false, userRepo: _NoEvidenceCheck(db));
    await t.tap(find.byKey(const ValueKey('narration-play')));
    await t.pump();
    await t.ensureVisible(find.byKey(const ValueKey('story-done')));
    await t.tap(find.byKey(const ValueKey('story-done')));
    await t.pumpAndSettle();
    expect(router.state.uri.path, '/course');
    expect(t.takeException(), isNull);
    expect((await db.collection('users/u1/skills').get()).docs, isEmpty);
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
    await tapStoryWord(t, 'Ciao');
    await t.tap(find.byIcon(CupertinoIcons.speaker_2));
    await t.pumpAndSettle();
    expect(find.text('Audio unavailable right now.'), findsOneWidget);
  });

  group('reading help', () {
    const caffe = LessonPattern(
      italian: 'Un caffè, per favore.',
      english: 'A coffee, please.',
    );
    const piacere = LessonPattern(
      italian: 'Piacere!',
      english: 'Nice to meet you!',
    );
    const bar =
        'At the bar you say: un caffè, per favore. [[w_piacere|Piacere]]! '
        'The barista smiles and [[w_grazie|grazie]] is the last word.';

    Story barStory(Story s) => Story(
      id: s.id,
      title: s.title,
      category: s.category,
      body: bar,
      audioUrl: s.audioUrl,
      alignment: const [
        (charStart: 0, startSec: 0.0),
        (charStart: 42, startSec: 3.0),
        (charStart: 51, startSec: 4.0),
      ],
    );

    Future<void> pumpBar(WidgetTester t) =>
        pump(t, story: barStory, patterns: const [caffe, piacere]);

    testWidgets('an unmarked word with no gloss is selected with Ask Gatto', (
      t,
    ) async {
      await pump(t);
      await tapStoryWord(t, 'train');
      expect(find.byType(WordSheet), findsNothing);
      expect(find.byType(GlossSheet), findsNothing);
      final help = find.byKey(const ValueKey('story-sentence-bar'));
      expect(help, findsOneWidget);
      expect(
        find.descendant(of: help, matching: find.textContaining('train')),
        findsOneWidget,
      );
      await t.tap(find.descendant(of: help, matching: find.text('Ask Gatto')));
      await t.pumpAndSettle();
      expect(router.state.uri.toString(), '/chat');
    });

    testWidgets('an unmarked day word opens its gloss from the day words', (
      t,
    ) async {
      await pump(t);
      // The second "Ciao" is plain prose, not a marked word.
      await tapStoryWord(t, 'Ciao', after: 'It works. ');
      expect(find.byType(WordSheet), findsNothing);
      expect(find.byType(GlossSheet), findsOneWidget);
      expect(find.text('hello / bye (informal)'), findsOneWidget);
      await t.tap(find.text('Ask Gatto'));
      await t.pumpAndSettle();
      expect(router.state.uri.toString(), '/chat?focusWordId=w_ciao');
    });

    testWidgets('a word inside a lesson chunk shows the whole chunk', (
      t,
    ) async {
      await pumpBar(t);
      await tapStoryWord(t, 'caffè');
      final sheet = find.byType(GlossSheet);
      expect(sheet, findsOneWidget);
      expect(
        find.descendant(
          of: sheet,
          matching: find.text('Un caffè, per favore.'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(of: sheet, matching: find.text('A coffee, please.')),
        findsOneWidget,
      );
    });

    testWidgets('saving a chunk twice makes one review card', (t) async {
      await pumpBar(t);
      for (var i = 0; i < 2; i++) {
        await tapStoryWord(t, 'caffè');
        await t.tap(find.text('Save phrase'));
        await settle(t);
      }
      expect(find.text('Already in your review'), findsOneWidget);
      final cards = await db.collection('users/u1/cards').get();
      expect(cards.docs.map((d) => d.id), ['p_2d7e4a90bf47']);
      expect(cards.docs.single.data(), containsPair('lessonChunk', true));
      expect(
        cards.docs.single.data(),
        containsPair('back', 'A coffee, please.'),
      );
    });

    testWidgets('tapping a word pauses the story; closing keeps it paused', (
      t,
    ) async {
      await pumpBar(t);
      await t.tap(find.byKey(const ValueKey('narration-play')));
      await t.pump();
      player.playing.add(true);
      await t.pump();
      expect(find.byTooltip('Pause'), findsOneWidget);
      await tapStoryWord(t, 'caffè');
      expect(player.calls.last, 'pause');
      await t.tapAt(const Offset(200, 20));
      await t.pumpAndSettle();
      expect(find.byType(GlossSheet), findsNothing);
      expect(find.byTooltip('Listen'), findsOneWidget);
      expect(player.calls.last, 'pause');
    });

    testWidgets('a sentence gives a hint, then its translation', (t) async {
      await pumpBar(t);
      await pressStorySentence(t, 'Piacere');
      final help = find.byKey(const ValueKey('story-sentence-bar'));
      expect(help, findsOneWidget);
      expect(find.byKey(const ValueKey('sentence-translate')), findsNothing);
      await t.tap(find.byKey(const ValueKey('sentence-hint')));
      await t.pumpAndSettle();
      expect(
        find.descendant(of: help, matching: find.byType(GattoPortrait)),
        findsOneWidget,
      );
      expect(
        find.descendant(of: help, matching: find.text('Nice to meet you!')),
        findsNothing,
      );
      await t.tap(find.byKey(const ValueKey('sentence-translate')));
      await t.pumpAndSettle();
      expect(
        find.descendant(of: help, matching: find.text('Nice to meet you!')),
        findsOneWidget,
      );
    });

    testWidgets('a sentence with a chunk hints the chunk; no translation', (
      t,
    ) async {
      await pumpBar(t);
      await pressStorySentence(t, 'bar');
      final help = find.byKey(const ValueKey('story-sentence-bar'));
      await t.tap(find.byKey(const ValueKey('sentence-hint')));
      await t.pumpAndSettle();
      expect(
        find.descendant(
          of: help,
          matching: find.textContaining('A coffee, please.'),
        ),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('sentence-translate')), findsNothing);
      await t.tap(find.byKey(const ValueKey('sentence-save')));
      await settle(t);
      expect(
        (await db.doc('users/u1/cards/p_2d7e4a90bf47').get()).exists,
        isTrue,
      );
    });

    testWidgets('a sentence translates from the story sentence list', (
      t,
    ) async {
      await pump(
        t,
        story: (s) => Story(
          id: s.id,
          title: s.title,
          category: s.category,
          body: bar,
          sentences: const [
            (
              italian: 'At the bar you say: un caffè, per favore.',
              english: 'At the bar you say: a coffee, please.',
            ),
            (
              italian: 'The barista smiles and Grazie is the last word.',
              english: 'The barista smiles and "thank you" is the last word.',
            ),
          ],
        ),
        patterns: const [caffe, piacere],
      );
      await pressStorySentence(t, 'barista');
      final help = find.byKey(const ValueKey('story-sentence-bar'));
      await t.tap(find.byKey(const ValueKey('sentence-hint')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('sentence-translate')));
      await t.pumpAndSettle();
      expect(
        find.descendant(
          of: help,
          matching: find.text(
            'The barista smiles and "thank you" is the last word.',
          ),
        ),
        findsOneWidget,
      );

      // The chunk sentence keeps its chunk hint and now translates too.
      await pressStorySentence(t, 'bar');
      await t.tap(find.byKey(const ValueKey('sentence-hint')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('sentence-translate')));
      await t.pumpAndSettle();
      expect(
        find.text('At the bar you say: a coffee, please.'),
        findsOneWidget,
      );
    });

    testWidgets('no Translate when the English is the sentence itself', (
      t,
    ) async {
      await pump(
        t,
        story: (s) => Story(
          id: s.id,
          title: s.title,
          category: s.category,
          body: bar,
          sentences: const [
            (
              italian: 'The barista smiles and grazie is the last word.',
              english: 'The barista smiles and grazie is the last word.',
            ),
          ],
        ),
        patterns: const [caffe, piacere],
      );
      await pressStorySentence(t, 'barista');
      await t.tap(find.byKey(const ValueKey('sentence-hint')));
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('sentence-translate')), findsNothing);
    });

    testWidgets('the selected sentence plays from its start', (t) async {
      await pumpBar(t);
      await pressStorySentence(t, 'Piacere');
      final play = find.byKey(const ValueKey('sentence-play'));
      expect(t.getSize(play).height, greaterThanOrEqualTo(44));
      await t.tap(play);
      await t.pump();
      expect(
        player.calls,
        containsAllInOrder([startsWith('load:'), 'seek:3000', 'play']),
      );
    });

    testWidgets('long-pressing the selected sentence again closes the help', (
      t,
    ) async {
      await pumpBar(t);
      await pressStorySentence(t, 'Piacere');
      expect(find.byKey(const ValueKey('story-sentence-bar')), findsOneWidget);
      await pressStorySentence(t, 'Piacere');
      expect(find.byKey(const ValueKey('story-sentence-bar')), findsNothing);
    });

    testWidgets('a marked word in a chunk keeps its sheet and adds the chunk', (
      t,
    ) async {
      await pump(
        t,
        story: (s) => Story(
          id: s.id,
          title: s.title,
          category: s.category,
          body: 'You say: un caffè, [[w_per_favore|per favore]]. Done.',
        ),
        patterns: const [caffe],
      );
      await tapStoryWord(t, 'favore');
      final sheet = find.byType(WordSheet);
      expect(sheet, findsOneWidget);
      expect(
        find.descendant(of: sheet, matching: find.text('please')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('lesson-chunk')),
          matching: find.text('Un caffè, per favore.'),
        ),
        findsOneWidget,
      );
    });
  });
}
