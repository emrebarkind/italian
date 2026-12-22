import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:viaggio/app/providers.dart';
import 'package:viaggio/app/region_palette.dart';
import 'package:viaggio/app/theme.dart';
import 'package:viaggio/data/user_repository.dart';
import 'package:viaggio/domain/cards/sm2.dart';
import 'package:viaggio/domain/progress/daily_flow.dart';
import 'package:viaggio/domain/user/user_profile.dart';
import 'package:viaggio/features/cards/review_session.dart';

import '../../support/fakes.dart';

void main() {
  late FakeFirebaseFirestore db;
  late UserRepository repo;
  late FakeNarrationPlayer player;
  late GoRouter router;
  final now = DateTime(2026, 12, 22, 9);

  setUp(() {
    db = FakeFirebaseFirestore();
    repo = UserRepository(firestore: db, uid: 'u1');
    player = FakeNarrationPlayer();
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

  Future<void> pump(WidgetTester t, {String? dayId}) async {
    await t.binding.setSurfaceSize(const Size(430, 1600));
    addTearDown(() => t.binding.setSurfaceSize(null));
    router = GoRouter(
      initialLocation: dayId == null ? '/review' : '/review?dayId=$dayId',
      routes: [
        GoRoute(
          path: '/review',
          builder: (_, s) =>
              ReviewSession(dayId: s.uri.queryParameters['dayId']),
        ),
        GoRoute(path: '/today', builder: (_, _) => const Text('at /today')),
        GoRoute(path: '/cards', builder: (_, _) => const Text('at /cards')),
      ],
    );
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          userRepositoryProvider.overrideWithValue(repo),
          contentRepositoryProvider.overrideWithValue(FakeContentRepository()),
          nowProvider.overrideWithValue(() => now),
          audioPlayerFactoryProvider.overrideWithValue(() => player),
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

  testWidgets('card not yet due is not shown', (t) async {
    await saveProfile();
    await repo.upsertCard(
      CardSchedule.newCard('w_ciao', DateTime.utc(2026, 12, 30)),
      CardSource.game,
    );
    await pump(t);
    expect(find.text('All caught up'), findsOneWidget);
  });

  testWidgets('cards whose word cannot be found are skipped', (t) async {
    await saveProfile();
    await addCard('w_missing');
    await addCard('w_ciao');
    await pump(t);
    expect(find.text('ciao'), findsOneWidget);
    expect(find.text('1 / 1'), findsOneWidget);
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
      expect(d['repetitions'], 1);
      expect(d['intervalDays'], 1);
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
    expect(day['doneSteps'], contains('review'));
    expect(day['completedAtLocal'], now.toIso8601String());
    final s = (await profileData())['streak'] as Map<String, dynamic>;
    expect(s['current'], 1);
    expect(find.byKey(const ValueKey('celebration')), findsOneWidget);
    expect(find.text('1-day streak'), findsOneWidget);
    expect(find.byKey(const ValueKey('rome-stamp')), findsNothing);
    await t.tap(find.byKey(const ValueKey('celebration-continue')));
    await settle(t);
    expect(router.state.uri.path, '/today');
  });

  testWidgets('daily flow with nothing due completes straight away', (t) async {
    await saveProfile();
    await pump(t, dayId: 'rome-2');
    final day = (await db.doc('users/u1/days/rome-2').get()).data()!;
    expect(day['doneSteps'], contains('review'));
    expect(day['completedAtLocal'], isNotNull);
    expect((await profileData())['streak']['current'], 1);
    expect(find.byKey(const ValueKey('celebration')), findsOneWidget);
  });

  testWidgets('day 7 shows the Rome stamp and Giulia congratulates', (t) async {
    await saveProfile();
    for (var n = 1; n <= 6; n++) {
      await repo.completeDay('rome-$n', DateTime(2026, 12, 10 + n));
    }
    await pump(t, dayId: 'rome-7');
    expect(find.byKey(const ValueKey('rome-stamp')), findsOneWidget);
    expect(find.textContaining('Complimenti'), findsOneWidget);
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

  test('FlowStep.review exists', () => expect(FlowStep.review.name, 'review'));
}
