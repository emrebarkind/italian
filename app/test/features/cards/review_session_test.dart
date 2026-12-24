import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/rendering.dart';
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
import 'package:viaggio/features/cards/review_session.dart';
import 'package:viaggio/features/games/pattern_voice.dart';

import '../../support/fake_pattern_voice.dart';
import '../../support/fakes.dart';
import '../chat/chat_fakes.dart';
import '../../support/recording_analytics.dart';

/// Throws from [watchDays] for the first [failures] calls.
class _FlakyRepo extends UserRepository {
  _FlakyRepo(FakeFirebaseFirestore db, {required this.failures})
    : super(firestore: db, uid: 'u1');

  int failures;

  @override
  Stream<Map<String, DayProgress>> watchDays() {
    if (failures > 0) {
      failures--;
      return Stream.error(Exception('offline'));
    }
    return super.watchDays();
  }
}

void main() {
  late FakeFirebaseFirestore db;
  late UserRepository repo;
  late RecordingAnalytics analytics;
  late FakeNarrationPlayer player;
  late FakeContentRepository content;
  late GoRouter router;
  final now = DateTime(2026, 12, 22, 9);

  setUp(() {
    db = FakeFirebaseFirestore();
    repo = UserRepository(firestore: db, uid: 'u1');
    analytics = RecordingAnalytics();
    player = FakeNarrationPlayer();
    content = FakeContentRepository();
  });

  Future<void> saveProfile({Map<String, dynamic>? streak}) =>
      db.doc('users/u1').set({
        'name': 'Emre',
        'reason': 'travel',
        'interests': <String>[],
        'measuredLevel': 'a0',
        'dailyMinutes': 10,
        'reminderTime': '08:00',
        'timezone': 'UTC',
        'streak': streak ?? {'current': 0, 'longest': 0, 'freezes': 1},
      });

  Future<void> addCard(String id, {CardSource source = CardSource.story}) =>
      repo.upsertCard(
        CardSchedule.newCard(id, DateTime.utc(2026, 12, 21)),
        source,
      );

  Future<void> pump(
    WidgetTester t, {
    String? dayId,
    FakeContentRepository? content,
    Size size = const Size(430, 1600),
    FakePatternVoice? voice,
    bool mic = true,
  }) async {
    await t.binding.setSurfaceSize(size);
    addTearDown(() => t.binding.setSurfaceSize(null));
    router = GoRouter(
      initialLocation: dayId == null ? '/review' : '/review?dayId=$dayId',
      routes: [
        GoRoute(
          path: '/review',
          builder: (_, s) =>
              ReviewSession(dayId: s.uri.queryParameters['dayId']),
        ),
        GoRoute(path: '/course', builder: (_, _) => const Text('at /course')),
        GoRoute(path: '/keep', builder: (_, _) => const Text('at /keep')),
        GoRoute(path: '/speak', builder: (_, _) => const Text('at /speak')),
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
          nowProvider.overrideWithValue(() => now),
          audioPlayerFactoryProvider.overrideWithValue(() => player),
          patternVoiceFactoryProvider.overrideWithValue(() => voice),
          micPermissionProvider.overrideWithValue(
            FakeMicPermission(granted: mic),
          ),
        ],
        child: MaterialApp.router(
          theme: buildTheme(RegionPalette.rome),
          routerConfig: router,
        ),
      ),
    );
    await settle(t);
  }

  Future<Map<String, dynamic>> profileData() async =>
      (await db.doc('users/u1').get()).data()!;

  Future<void> gradeGood(WidgetTester t) async {
    await t.tap(find.byKey(const ValueKey('card-front')));
    await settle(t);
    await t.tap(find.byKey(const ValueKey('grade-good')));
    await settle(t);
  }

  testWidgets('nothing due shows All caught up', (t) async {
    await saveProfile();
    await pump(t);
    expect(find.text('All caught up'), findsOneWidget);
  });

  testWidgets('Keep already stored but the day not closed: closes the day, '
      'logs no second Keep', (t) async {
    await saveProfile();
    await repo.markStepDone('rome-1', FlowStep.keep);
    await pump(t, dayId: 'rome-1');
    final day = (await repo.watchDays().first)['rome-1']!;
    expect(day.completedAtLocal, now);
    expect(analytics.named('flow_step_complete'), isEmpty);
    expect(analytics.named('day_complete'), hasLength(1));
  });

  testWidgets('a pattern card shows the mistake, then the better version', (
    t,
  ) async {
    await saveProfile();
    await db.doc('users/u1/cards/p_abc').set({
      'cardId': 'p_abc',
      'kind': 'pattern',
      'front': 'Vorrei un caffè',
      'back': 'io voglio un caffè',
      'ease': 2.5,
      'intervalDays': 0,
      'repetitions': 0,
      'due': Timestamp.fromDate(DateTime.utc(2026, 12, 21)),
      'source': 'chat',
    });
    await pump(t);
    expect(find.text('1 / 1'), findsOneWidget);
    expect(find.text('You said: io voglio un caffè'), findsOneWidget);
    expect(find.text('Say it better'), findsOneWidget);
    expect(find.text('Vorrei un caffè'), findsNothing);
    await t.tap(find.byKey(const ValueKey('card-front')));
    await settle(t);
    expect(find.text('Vorrei un caffè'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('grade-good')));
    await settle(t);
    final doc = (await db.doc('users/u1/cards/p_abc').get()).data()!;
    expect(doc['repetitions'], 1);
    expect(doc['kind'], 'pattern');
  });

  Future<void> addSm2Card() => db.doc('users/u1/cards/w_ciao').set({
    'cardId': 'w_ciao',
    'ease': 2.5,
    'intervalDays': 6,
    'repetitions': 2,
    'due': Timestamp.fromDate(DateTime.utc(2026, 12, 22)),
    'source': 'story',
    'errors': 2,
  });

  testWidgets('a learned SM-2 card migrates to FSRS on its first review', (
    t,
  ) async {
    await saveProfile();
    await addSm2Card();
    await pump(t);
    await gradeGood(t);
    final d = (await db.doc('users/u1/cards/w_ciao').get()).data()!;
    // Not reset to new: 6 days of stability, reviewed on time, grow.
    expect(d['fsrsState'], 'review');
    expect(d['reps'], 3);
    expect(d['lapses'], 0);
    expect(d['stability'], greaterThan(6));
    expect(d['scheduledDays'], greaterThan(6));
    expect(d['errors'], 2);
    expect(d['source'], 'story');
  });

  testWidgets('Again on a learned card is a lapse with a shorter interval', (
    t,
  ) async {
    await saveProfile();
    await addSm2Card();
    await pump(t);
    await t.tap(find.byKey(const ValueKey('card-front')));
    await settle(t);
    await t.tap(find.byKey(const ValueKey('grade-again')));
    await settle(t);
    final d = (await db.doc('users/u1/cards/w_ciao').get()).data()!;
    expect(d['fsrsState'], 'relearning');
    expect(d['lapses'], 1);
    expect(d['stability'], lessThan(6));
    expect(d['scheduledDays'], lessThan(6));
  });

  testWidgets('a saved lesson chunk asks for the Italian, never "You said"', (
    t,
  ) async {
    await saveProfile();
    await db.doc('users/u1/cards/p_2d7e4a90bf47').set({
      'cardId': 'p_2d7e4a90bf47',
      'kind': 'pattern',
      'lessonChunk': true,
      'front': 'Un caffè, per favore.',
      'back': 'A coffee, please.',
      'ease': 2.5,
      'intervalDays': 0,
      'repetitions': 0,
      'due': Timestamp.fromDate(DateTime.utc(2026, 12, 21)),
      'source': 'story',
    });
    await pump(t);
    expect(find.textContaining('You said'), findsNothing);
    expect(find.text('A coffee, please.'), findsOneWidget);
    expect(find.text('Say it in Italian'), findsOneWidget);
    expect(find.text('Un caffè, per favore.'), findsNothing);
    await t.tap(find.byKey(const ValueKey('card-front')));
    await settle(t);
    expect(find.text('Un caffè, per favore.'), findsOneWidget);
  });

  Future<void> addChunk() => db.doc('users/u1/cards/p_2d7e4a90bf47').set({
    'cardId': 'p_2d7e4a90bf47',
    'kind': 'pattern',
    'lessonChunk': true,
    'front': 'Un caffè, per favore.',
    'back': 'A coffee, please.',
    'ease': 2.5,
    'intervalDays': 0,
    'repetitions': 0,
    'due': Timestamp.fromDate(DateTime.utc(2026, 12, 21)),
    'source': 'game',
  });

  Finder key(String k) => find.byKey(ValueKey(k));

  testWidgets('a chunk card asks to say it first: countdown, speak, then the '
      'reveal with the model and the grades', (t) async {
    await saveProfile();
    await addChunk();
    final voice = FakePatternVoice(heard: ['un caffè per favore']);
    await pump(t, voice: voice);
    expect(find.text('A coffee, please.'), findsOneWidget);
    expect(key('review-countdown'), findsOneWidget);
    expect(key('review-hold'), findsNothing);
    expect(key('grade-good'), findsNothing);
    await t.pump(anticipateCountdown);
    await settle(t);
    expect(key('review-hold'), findsOneWidget);
    await t.tap(key('review-hold'));
    await settle(t);
    expect(find.text('Got it'), findsOneWidget);
    expect(find.text('Un caffè, per favore.'), findsOneWidget);
    expect(voice.calls, ['listen', 'heard', 'play:Un caffè, per favore.']);
    await t.tap(key('grade-good'));
    await settle(t);
    final doc = (await db.doc('users/u1/cards/p_2d7e4a90bf47').get()).data()!;
    expect(doc['repetitions'], 1);
    expect(doc['lessonChunk'], isTrue);
    // The scored answer is speaking evidence.
    final ev = (await db.collection('users/u1/skills').get()).docs.single;
    expect(ev.data(), containsPair('skill', 'speaking'));
    expect(ev.data(), containsPair('score', 1.0));
  });

  testWidgets('a chunk said wrong: "Close! Listen once more." and the reveal', (
    t,
  ) async {
    await saveProfile();
    await addChunk();
    await pump(t, voice: FakePatternVoice(heard: ['una caffè per favore']));
    await t.pump(anticipateCountdown);
    await settle(t);
    await t.tap(key('review-hold'));
    await settle(t);
    expect(find.text('I heard: “una caffè per favore”'), findsOneWidget);
    expect(find.text('Close! Listen once more.'), findsOneWidget);
    expect(find.text('Un caffè, per favore.'), findsOneWidget);
    expect(key('grade-again'), findsOneWidget);
  });

  testWidgets('a chunk without a voice or mic is self-graded after Show me', (
    t,
  ) async {
    await saveProfile();
    await addChunk();
    await pump(t, voice: FakePatternVoice(), mic: false);
    await t.pump(anticipateCountdown);
    await settle(t);
    expect(key('review-hold'), findsNothing);
    await t.tap(key('review-show'));
    await settle(t);
    expect(find.text('Un caffè, per favore.'), findsOneWidget);
    expect(find.text('Got it'), findsNothing);
    expect(key('grade-good'), findsOneWidget);
  });

  testWidgets('a failed transcription reveals the chunk for self-grading', (
    t,
  ) async {
    await saveProfile();
    await addChunk();
    await pump(t, voice: FakePatternVoice(heard: [null]));
    await t.pump(anticipateCountdown);
    await settle(t);
    await t.tap(key('review-hold'));
    await settle(t);
    expect(find.text('Un caffè, per favore.'), findsOneWidget);
    expect(find.text('Got it'), findsNothing);
    expect(key('grade-good'), findsOneWidget);
    await t.tap(key('grade-good'));
    await settle(t);
    expect((await db.collection('users/u1/skills').get()).docs, isEmpty);
  });

  testWidgets('a mistake card keeps "You said" with no countdown', (t) async {
    await saveProfile();
    await db.doc('users/u1/cards/p_abc').set({
      'cardId': 'p_abc',
      'kind': 'pattern',
      'front': 'Vorrei un caffè',
      'back': 'io voglio un caffè',
      'ease': 2.5,
      'intervalDays': 0,
      'repetitions': 0,
      'due': Timestamp.fromDate(DateTime.utc(2026, 12, 21)),
      'source': 'chat',
    });
    await pump(t, voice: FakePatternVoice());
    expect(find.text('You said: io voglio un caffè'), findsOneWidget);
    expect(key('review-countdown'), findsNothing);
  });

  testWidgets("the day win lists what you can say today, with a play button", (
    t,
  ) async {
    await saveProfile();
    await addCard('w_ciao');
    final voice = FakePatternVoice();
    await pump(
      t,
      dayId: 'rome-1',
      voice: voice,
      content: FakeContentRepository(withNotice: true),
    );
    await gradeGood(t);
    expect(find.byKey(const ValueKey('celebration')), findsOneWidget);
    expect(find.text('Today you can say:'), findsOneWidget);
    expect(find.text('Ciao, mi chiamo Sam.'), findsOneWidget);
    expect(find.text('Hi, my name is Sam.'), findsOneWidget);
    expect(find.text('Piacere!'), findsOneWidget);
    await t.tap(key('win-play-0'));
    await settle(t);
    // No word says it exactly: the server voices the approved pattern.
    expect(voice.calls.last, 'play:Ciao, mi chiamo Sam.');
    await t.tap(key('win-play-1'));
    await settle(t);
    // "Piacere!" is exactly a day word: its recording is reused.
    expect(
      voice.calls.last,
      'play:Piacere!@https://cdn.sanity.io/files/test/production/w_piacere.mp3',
    );
  });

  testWidgets('a day without patterns shows no "Today you can say"', (t) async {
    await saveProfile();
    await addCard('w_ciao');
    await pump(t, dayId: 'rome-1');
    await gradeGood(t);
    expect(find.byKey(const ValueKey('celebration')), findsOneWidget);
    expect(find.text('Today you can say:'), findsNothing);
  });

  testWidgets('a frequent mistake is reviewed first', (t) async {
    await saveProfile();
    Future<void> pattern(
      String id,
      String front,
      String back,
      int errors,
    ) => db.doc('users/u1/cards/$id').set({
      'cardId': id,
      'kind': 'pattern',
      'front': front,
      'back': back,
      'ease': 2.5,
      'intervalDays': 0,
      'repetitions': 0,
      // The rarer mistake is more overdue: errors still win.
      'due': Timestamp.fromDate(DateTime.utc(2026, 12, errors == 0 ? 19 : 21)),
      'source': 'chat',
      'errors': errors,
    });
    await pattern('p_rare', 'Il conto', 'la conta', 0);
    await pattern('p_often', 'Vorrei un caffè', 'io voglio un caffè', 3);
    await pump(t);
    expect(find.text('You said: io voglio un caffè'), findsOneWidget);
  });

  testWidgets('card not yet due is not shown', (t) async {
    await saveProfile();
    await repo.upsertCard(
      CardSchedule.newCard('w_ciao', DateTime.utc(2026, 12, 30)),
      CardSource.game,
    );
    await pump(t);
    expect(find.text('All caught up'), findsOneWidget);
  });

  testWidgets(
    'a due card whose word is unavailable errors instead of completing the '
    'day; Retry reloads',
    (t) async {
      await saveProfile();
      await addCard('w_ciao');
      await pump(t, dayId: 'rome-1', content: content..failDay = true);
      expect(find.text("Can't load your cards."), findsOneWidget);
      expect(find.text('All caught up'), findsNothing);
      expect((await db.doc('users/u1/days/rome-1').get()).exists, isFalse);
      expect((await profileData())['streak']['current'], 0);

      content.failDay = false;
      await t.tap(find.byKey(const ValueKey('review-retry')));
      await settle(t);
      expect(find.text('ciao'), findsOneWidget);
      expect((await db.doc('users/u1/days/rome-1').get()).exists, isFalse);
    },
  );

  testWidgets(
    'an orphan card (word no longer exists) is skipped once every day loaded',
    (t) async {
      await saveProfile();
      await addCard('w_missing');
      await addCard('w_ciao');
      await pump(t, dayId: 'rome-1');
      expect(find.text("Can't load your cards."), findsNothing);
      expect(find.text('1 / 1'), findsOneWidget);
      await gradeGood(t);
      expect(find.byKey(const ValueKey('celebration')), findsOneWidget);
      final day = (await db.doc('users/u1/days/rome-1').get()).data()!;
      expect(day['completedAtLocal'], isNotNull);
    },
  );

  testWidgets('only an orphan card due: caught up, the day completes', (
    t,
  ) async {
    await saveProfile();
    await addCard('w_missing');
    // Days 2..7 are not approved yet: an authoritative answer, not a failure.
    await pump(
      t,
      dayId: 'rome-1',
      content: FakeContentRepository(notApprovedDays: {2, 3, 4, 5, 6, 7}),
    );
    expect(find.text("Can't load your cards."), findsNothing);
    expect(find.byKey(const ValueKey('celebration')), findsOneWidget);
  });

  testWidgets('a missing word with a day that failed to load still errors', (
    t,
  ) async {
    await saveProfile();
    await addCard('w_missing');
    await pump(
      t,
      dayId: 'rome-1',
      content: FakeContentRepository(failDays: {4}),
    );
    expect(find.text("Can't load your cards."), findsOneWidget);
    expect((await db.doc('users/u1/days/rome-1').get()).exists, isFalse);
  });

  testWidgets('a failing save shows an error with Retry, never a spinner', (
    t,
  ) async {
    await saveProfile();
    await addCard('w_ciao');
    repo = _FlakyRepo(db, failures: 1);
    await pump(t, dayId: 'rome-1');
    await gradeGood(t);
    expect(
      find.text("Couldn't save your progress. Check your connection."),
      findsOneWidget,
    );
    expect(find.byType(CircularProgressIndicator), findsNothing);
    await t.tap(find.byKey(const ValueKey('review-save-retry')));
    await settle(t);
    expect(find.byKey(const ValueKey('celebration')), findsOneWidget);
    final day = (await db.doc('users/u1/days/rome-1').get()).data()!;
    expect(day['doneSteps'], contains('keep'));
  });

  testWidgets('revisiting a completed day shows no celebration or stamp', (
    t,
  ) async {
    await saveProfile();
    for (var n = 1; n <= 7; n++) {
      await repo.completeDay('rome-$n', DateTime(2026, 12, 10 + n));
    }
    await pump(t, dayId: 'rome-7');
    expect(find.byKey(const ValueKey('celebration')), findsNothing);
    expect(find.byKey(const ValueKey('rome-stamp')), findsNothing);
    expect(find.text('All caught up'), findsOneWidget);
  });

  testWidgets(
    'flip shows English and example; grade reschedules, keeps source',
    (t) async {
      await saveProfile();
      await addCard('w_ciao', source: CardSource.chat);
      await pump(t);
      expect(find.text('ciao'), findsOneWidget);
      expect(find.text('hello / bye (informal)'), findsNothing);
      await t.tap(find.byKey(const ValueKey('card-front')));
      await settle(t);
      expect(find.text('hello / bye (informal)'), findsOneWidget);
      expect(find.text('Ciao, come stai?'), findsOneWidget);
      expect(find.text('Hi, how are you?'), findsOneWidget);
      for (final g in ['again', 'hard', 'good', 'easy']) {
        expect(find.byKey(ValueKey('grade-$g')), findsOneWidget);
      }
      await t.tap(find.byKey(const ValueKey('grade-good')));
      await settle(t);
      final d = (await db.doc('users/u1/cards/w_ciao').get()).data()!;
      // FSRS: a new card answered Good is due in round(S0(Good)) = 3 days.
      expect(d['fsrsState'], 'review');
      expect(d['reps'], 1);
      expect(d['stability'], closeTo(3.173, 1e-9));
      expect(d['scheduledDays'], 3);
      expect(d['repetitions'], 1);
      expect(d['intervalDays'], 3);
      expect(d['source'], 'chat');
      expect((d['due'] as Timestamp).toDate().isAfter(now), isTrue);
      expect(find.text('Session complete'), findsOneWidget);
    },
  );

  testWidgets('play button plays the word audio; failure shows a snackbar', (
    t,
  ) async {
    await saveProfile();
    await addCard('w_ciao');
    await pump(t);
    await t.tap(find.byKey(const ValueKey('card-audio')));
    await settle(t);
    expect(player.calls, contains('play'));
    player.throwOnLoad = true;
    await t.tap(find.byKey(const ValueKey('card-audio')));
    await settle(t);
    expect(find.text('Audio unavailable right now.'), findsOneWidget);
  });

  testWidgets('grade buttons fit a 375 pt phone on one line each', (t) async {
    await saveProfile();
    await addCard('w_ciao');
    await pump(t, size: const Size(375, 812));
    await t.tap(find.byKey(const ValueKey('card-front')));
    await settle(t);
    expect(t.takeException(), isNull);
    for (final label in ['Again', 'Hard', 'Good', 'Easy']) {
      final p = t.renderObject<RenderParagraph>(find.text(label));
      final lineHeight = p.getFullHeightForCaret(const TextPosition(offset: 0));
      expect(p.size.height, lessThanOrEqualTo(lineHeight * 1.2), reason: label);
    }
  });

  testWidgets('a word with picture and audio shows both on the card', (
    t,
  ) async {
    await saveProfile();
    await addCard('w_ciao');
    await pump(t);
    expect(find.byKey(const ValueKey('card-image')), findsOneWidget);
    expect(find.byKey(const ValueKey('card-audio')), findsOneWidget);
  });

  testWidgets('a word without picture or audio shows a text-only card', (
    t,
  ) async {
    await saveProfile();
    await addCard('w_ciao');
    await pump(t, content: FakeContentRepository(wordsWithoutMedia: true));
    expect(find.text('ciao'), findsOneWidget);
    expect(find.byKey(const ValueKey('card-image')), findsNothing);
    expect(find.byKey(const ValueKey('card-audio')), findsNothing);
    expect(find.byIcon(Icons.image_outlined), findsNothing);
  });

  testWidgets('without dayId and a day still to play, no streak is recorded', (
    t,
  ) async {
    await saveProfile();
    await addCard('w_ciao');
    await pump(t);
    await gradeGood(t);
    expect((await profileData())['streak']['current'], 0);
    expect((await db.collection('users/u1/days').get()).docs, isEmpty);
  });

  testWidgets('no new Rome day left: a finished session records activity', (
    t,
  ) async {
    await saveProfile();
    for (var n = 1; n <= 7; n++) {
      await repo.completeDay('rome-$n', DateTime(2026, 12, 10 + n));
    }
    await addCard('w_ciao');
    await pump(t);
    await gradeGood(t);
    final s = (await profileData())['streak'] as Map<String, dynamic>;
    expect(s['current'], 1);
    expect(s['lastActiveDate'], '2026-12-22');
  });

  testWidgets('no new Rome day left and nothing reviewed records nothing', (
    t,
  ) async {
    await saveProfile();
    for (var n = 1; n <= 7; n++) {
      await repo.completeDay('rome-$n', DateTime(2026, 12, 10 + n));
    }
    await pump(t);
    expect((await profileData())['streak']['current'], 0);
  });

  testWidgets('daily flow: finishing completes the step, the day and streak', (
    t,
  ) async {
    await saveProfile();
    await addCard('w_ciao');
    await pump(t, dayId: 'rome-1');
    await gradeGood(t);
    final day = (await db.doc('users/u1/days/rome-1').get()).data()!;
    expect(day['doneSteps'], contains('keep'));
    expect(day['completedAtLocal'], now.toIso8601String());
    final s = (await profileData())['streak'] as Map<String, dynamic>;
    expect(s['current'], 1);
    expect(find.byKey(const ValueKey('celebration')), findsOneWidget);
    expect(find.text('1-day streak'), findsOneWidget);
    expect(find.byKey(const ValueKey('rome-stamp')), findsNothing);
  });

  /// Rome's stop 1 alone, with or without a scene.
  FakeContentRepository stopOne({required bool hasScene}) =>
      FakeContentRepository(
        stops: [
          CourseStop(
            number: 1,
            theme: 'Ciao, Roma!',
            hasNotice: false,
            lessonReady: true,
            hasScene: hasScene,
          ),
        ],
      );

  for (final repeated in [false, true]) {
    final which = repeated ? 'a repeated lesson' : 'the lesson';

    Future<void> end(WidgetTester t, FakeContentRepository content) async {
      await saveProfile();
      if (repeated) await repo.completeDay('rome-1', DateTime(2026, 12, 21));
      await pump(t, dayId: 'rome-1', content: content);
    }

    testWidgets('the end of $which leads to its scene in Speak', (t) async {
      await end(t, stopOne(hasScene: true));
      final button = find.widgetWithText(FilledButton, 'Go to Speak');
      expect(find.byType(FilledButton), findsOneWidget);
      await t.tap(button);
      await settle(t);
      expect(router.state.uri.path, '/speak');
    });

    testWidgets('the scene after $which can wait: Later opens Course', (
      t,
    ) async {
      await end(t, stopOne(hasScene: true));
      await t.tap(find.widgetWithText(OutlinedButton, 'Later'));
      await settle(t);
      expect(router.state.uri.path, '/course');
    });

    for (final (why, content) in [
      ('without a scene', stopOne(hasScene: false)),
      ('with the course unknown', FakeContentRepository(stops: [])),
    ]) {
      testWidgets('the end of $which $why leads to Course', (t) async {
        await end(t, content);
        expect(find.text('Go to Speak'), findsNothing);
        expect(find.text('Later'), findsNothing);
        await t.tap(find.byType(FilledButton));
        await settle(t);
        expect(router.state.uri.path, '/course');
      });
    }
  }

  testWidgets('a review without a dayId never offers Speak', (t) async {
    await saveProfile();
    await repo.completeDay('rome-1', DateTime(2026, 12, 21));
    await pump(t, content: stopOne(hasScene: true));
    expect(find.text('Go to Speak'), findsNothing);
    await t.tap(find.byKey(const ValueKey('review-done')));
    await settle(t);
    expect(router.state.uri.path, '/keep');
  });

  testWidgets('daily flow with nothing due completes straight away', (t) async {
    await saveProfile();
    await pump(t, dayId: 'rome-2');
    final day = (await db.doc('users/u1/days/rome-2').get()).data()!;
    expect(day['doneSteps'], contains('keep'));
    expect(day['completedAtLocal'], isNotNull);
    expect((await profileData())['streak']['current'], 1);
    expect(find.byKey(const ValueKey('celebration')), findsOneWidget);
  });

  testWidgets('day 7 opens the Rome exam; the stamp comes from passing it', (
    t,
  ) async {
    await saveProfile();
    for (var n = 1; n <= 6; n++) {
      await repo.completeDay('rome-$n', DateTime(2026, 12, 10 + n));
    }
    await pump(t, dayId: 'rome-7');
    expect(find.byKey(const ValueKey('rome-stamp')), findsNothing);
    expect(find.textContaining('Complimenti'), findsOneWidget);
    expect(
      find.textContaining('Pass the Rome exam to earn its stamp.'),
      findsOneWidget,
    );
    expect(find.textContaining('assport'), findsNothing);
  });

  testWidgets('re-entering a completed day does not rewrite its completion', (
    t,
  ) async {
    await saveProfile();
    await repo.completeDay('rome-1', DateTime(2026, 12, 22, 7));
    await pump(t, dayId: 'rome-1');
    final day = (await db.doc('users/u1/days/rome-1').get()).data()!;
    expect(
      day['completedAtLocal'],
      DateTime(2026, 12, 22, 7).toIso8601String(),
    );
  });

  Future<void> expectNoNewCompletion(DateTime completedAt) async {
    final day = (await db.doc('users/u1/days/rome-1').get()).data()!;
    expect(day['completedAtLocal'], completedAt.toIso8601String());
    expect(analytics.named('day_complete'), isEmpty);
    expect(analytics.named('flow_step_complete'), isEmpty);
  }

  testWidgets('repeating Keep while a new lesson waits leaves the streak', (
    t,
  ) async {
    await saveProfile();
    final completedAt = DateTime(2026, 12, 21, 20);
    await repo.completeDay('rome-1', completedAt);
    await addCard('w_ciao');
    await pump(t, dayId: 'rome-1');
    await gradeGood(t);
    expect((await profileData())['streak']['current'], 0);
    await expectNoNewCompletion(completedAt);
  });

  testWidgets('repeating Keep with no new lesson keeps the streak', (t) async {
    await saveProfile();
    final completedAt = DateTime(2026, 12, 22, 7);
    await repo.completeDay('rome-1', completedAt);
    await addCard('w_ciao');
    await pump(t, dayId: 'rome-1');
    await gradeGood(t);
    expect((await profileData())['streak']['current'], 1);
    await expectNoNewCompletion(completedAt);
  });

  testWidgets('without dayId, next day tomorrow: a session keeps the streak', (
    t,
  ) async {
    await saveProfile();
    await repo.completeDay('rome-1', DateTime(2026, 12, 22, 7));
    await addCard('w_ciao');
    await pump(t);
    await gradeGood(t);
    expect((await profileData())['streak']['current'], 1);
  });

  test('FlowStep.keep exists', () => expect(FlowStep.keep.name, 'keep'));

  testWidgets('completing the day logs flow_step_complete and day_complete', (
    t,
  ) async {
    await saveProfile();
    await addCard('w_ciao');
    await pump(t, dayId: 'rome-1');
    await gradeGood(t);
    expect(analytics.named('flow_step_complete').single['step'], 'keep');
    final done = analytics.named('day_complete');
    expect(done, hasLength(1));
    expect(done.single['day'], 'rome-1');
    expect(done.single['total_seconds'], isA<int>());
  });

  testWidgets('leaving mid-finish still records the streak and day', (t) async {
    await saveProfile();
    await addCard('w_ciao');
    final slow = _SlowProfileRepo(db);
    repo = slow;
    await pump(t, dayId: 'rome-1');
    await t.tap(find.byKey(const ValueKey('card-front')));
    await settle(t);
    slow.armed = true;
    await t.tap(find.byKey(const ValueKey('grade-good')));
    for (var i = 0; i < 5; i++) {
      await t.pump(const Duration(milliseconds: 10)); // reach the profile wait
    }
    await t.pumpWidget(const SizedBox()); // user leaves: screen disposed
    slow.gate.complete();
    await settle(t);
    final s = (await profileData())['streak'] as Map<String, dynamic>;
    expect(s['current'], 1);
    expect(analytics.named('day_complete'), hasLength(1));
  });
}

class _SlowProfileRepo extends UserRepository {
  _SlowProfileRepo(FakeFirebaseFirestore db) : super(firestore: db, uid: 'u1');

  final gate = Completer<void>();

  /// Until armed, the profile is served immediately.
  bool armed = false;

  @override
  Stream<UserProfile?> watchProfile() => armed
      ? Stream.fromFuture(gate.future).asyncExpand((_) => super.watchProfile())
      : super.watchProfile();
}
