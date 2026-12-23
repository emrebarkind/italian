import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:viaggio/data/user_repository.dart';
import 'package:viaggio/domain/cards/sm2.dart';
import 'package:viaggio/domain/progress/daily_flow.dart';
import 'package:viaggio/domain/progress/streak.dart';
import 'package:viaggio/domain/user/memory.dart';
import 'package:viaggio/domain/user/user_profile.dart';

void main() {
  late FakeFirebaseFirestore db;
  late UserRepository repo;

  setUp(() {
    db = FakeFirebaseFirestore();
    repo = UserRepository(firestore: db, uid: 'u1');
  });

  final profile = UserProfile(
    name: 'Emre',
    reason: 'travel',
    interests: const ['food', 'art'],
    measuredLevel: 'A1',
    dailyMinutes: 10,
    reminderTime: '19:30',
    timezone: 'Europe/Istanbul',
    streak: StreakState(
      current: 3,
      longest: 5,
      freezes: 1,
      lastActiveDate: DateTime(2026, 12, 21),
    ),
  );

  test('watchProfile emits null then the saved profile', () async {
    expect(await repo.watchProfile().first, isNull);
    await repo.saveProfile(profile);
    expect(await repo.watchProfile().first, profile);
  });

  test('saveProfile merges: fields it does not write survive', () async {
    await db.doc('users/u1').set({'createdBy': 'server', 'name': 'Old'});
    await repo.saveProfile(profile);
    final d = (await db.doc('users/u1').get()).data()!;
    expect(d['createdBy'], 'server');
    expect(d['name'], 'Emre');
  });

  test('saveOnboarding never overwrites a returning user\'s streak', () async {
    await repo.saveProfile(profile);
    await repo.saveOnboarding(
      profile.copyWith(streak: const StreakState.initial()),
    );
    expect((await repo.watchProfile().first)!.streak, profile.streak);
  });

  test('saveOnboarding for a new user reads back the initial streak', () async {
    await repo.saveOnboarding(profile);
    final read = (await repo.watchProfile().first)!;
    expect(read.streak, const StreakState.initial());
    expect(read.name, 'Emre');
  });

  final tripProfile = UserProfile(
    name: 'Ada',
    reason: 'travel',
    interests: const [],
    measuredLevel: 'a0',
    dailyMinutes: 5,
    reminderTime: '08:00',
    timezone: 'Europe/Rome',
    streak: const StreakState.initial(),
    path: LearningPath.trip,
    tripCities: const ['rome', 'naples'],
    tripDate: DateTime(2027, 5, 14),
    biggestFear: 'fast_replies',
    onboardingRoleplayDone: true,
  );

  test('trip fields round-trip', () async {
    await repo.saveOnboarding(tripProfile);
    final d = (await db.doc('users/u1').get()).data()!;
    expect(d['path'], 'trip');
    expect(d['tripCities'], ['rome', 'naples']);
    expect(d['tripDate'], '2027-05-14');
    expect(d['biggestFear'], 'fast_replies');
    expect(d['onboardingRoleplayDone'], isTrue);
    expect(await repo.watchProfile().first, tripProfile);
  });

  test('a trip that is not booked stores a null date', () async {
    await repo.saveOnboarding(tripProfile.copyWith(clearTripDate: true));
    final d = (await db.doc('users/u1').get()).data()!;
    expect(d.containsKey('tripDate'), isTrue);
    expect(d['tripDate'], isNull);
    expect((await repo.watchProfile().first)!.tripDate, isNull);
  });

  test('a legacy profile without trip fields reads as general', () async {
    await db.doc('users/u1').set({
      'name': 'Old',
      'reason': 'food',
      'interests': ['food'],
      'measuredLevel': 'a0',
      'dailyMinutes': 10,
      'reminderTime': '19:00',
      'timezone': 'UTC',
    });
    final p = (await repo.watchProfile().first)!;
    expect(p.path, LearningPath.general);
    expect(p.tripCities, isEmpty);
    expect(p.tripDate, isNull);
    expect(p.biggestFear, isNull);
    expect(p.onboardingRoleplayDone, isFalse);
  });

  test('an unknown path value reads as general', () async {
    await repo.saveOnboarding(tripProfile);
    await db.doc('users/u1').update({'path': 'cruise'});
    expect((await repo.watchProfile().first)!.path, LearningPath.general);
  });

  test('saveOnboarding with trip fields keeps the streak', () async {
    await repo.saveProfile(profile);
    await repo.saveOnboarding(tripProfile);
    final read = (await repo.watchProfile().first)!;
    expect(read.streak, profile.streak);
    expect(read.path, LearningPath.trip);
  });

  test('profiles differing only in trip fields are not equal', () {
    expect(tripProfile, isNot(tripProfile.copyWith(clearTripDate: true)));
    expect(
      tripProfile.copyWith(onboardingRoleplayDone: false).hashCode,
      isNot(tripProfile.hashCode),
    );
  });

  test('conversion fields round-trip and default to null', () async {
    final p = tripProfile.copyWith(
      selfLevel: 'few_words',
      reviewPromptAnswer: 'yes',
      highlightedPlan: 'trip_pass',
      onboardingCompletedAt: DateTime.utc(2026, 12, 23, 9, 30),
    );
    await repo.saveOnboarding(p);
    final d = (await db.doc('users/u1').get()).data()!;
    expect(d['selfLevel'], 'few_words');
    expect(d['reviewPromptAnswer'], 'yes');
    expect(d['highlightedPlan'], 'trip_pass');
    expect(d['onboardingCompletedAt'], isA<Timestamp>());
    final read = (await repo.watchProfile().first)!;
    expect(read, p);
    expect(read.onboardingCompletedAt, DateTime.utc(2026, 12, 23, 9, 30));

    await db.doc('users/u2').set({
      'name': 'Old',
      'reason': 'food',
      'interests': <String>[],
      'measuredLevel': 'a0',
      'dailyMinutes': 10,
      'reminderTime': '19:00',
      'timezone': 'UTC',
    });
    final legacy = (await UserRepository(
      firestore: db,
      uid: 'u2',
    ).watchProfile().first)!;
    expect(legacy.selfLevel, isNull);
    expect(legacy.reviewPromptAnswer, isNull);
    expect(legacy.highlightedPlan, isNull);
    expect(legacy.onboardingCompletedAt, isNull);
  });

  test('markStepDone twice does not duplicate doneSteps', () async {
    await repo.markStepDone('day-1', FlowStep.game);
    await repo.markStepDone('day-1', FlowStep.game);
    await repo.markStepDone('day-1', FlowStep.story);
    final doc = await db.doc('users/u1/days/day-1').get();
    expect(doc.data()!['doneSteps'], ['game', 'story']);
  });

  test(
    'markStepDone works without a prior document and is write-only',
    () async {
      expect((await db.doc('users/u1/days/new').get()).exists, isFalse);
      await repo.markStepDone('new', FlowStep.review);
      final data = (await db.doc('users/u1/days/new').get()).data()!;
      expect(data['doneSteps'], ['review']);
      expect(data.containsKey('startedAt'), isFalse);
    },
  );

  test('startDay sets startedAt and markStepDone preserves it', () async {
    await repo.startDay('day-1');
    final first = (await db.doc('users/u1/days/day-1').get())
        .data()!['startedAt'];
    expect(first, isA<Timestamp>());
    await repo.markStepDone('day-1', FlowStep.story);
    final data = (await db.doc('users/u1/days/day-1').get()).data()!;
    expect(data['startedAt'], first);
    expect(data['doneSteps'], ['story']);
  });

  test('completeDay rejects UTC DateTime', () {
    expect(
      () => repo.completeDay('d', DateTime.utc(2026, 12, 22)),
      throwsA(isA<AssertionError>()),
    );
  });

  test('completeDay stores local ISO-8601 string without timezone', () async {
    await repo.completeDay('day-1', DateTime(2026, 12, 22, 21, 5, 7));
    final doc = await db.doc('users/u1/days/day-1').get();
    expect(doc.data()!['completedAtLocal'], '2026-12-22T21:05:07.000');
  });

  test(
    'upsertCard stores schedule and source; watchCards reads it back',
    () async {
      final card = CardSchedule(
        cardId: 'w1',
        ease: 2.4,
        intervalDays: 6,
        repetitions: 2,
        due: DateTime.utc(2026, 12, 28),
      );
      await repo.upsertCard(card, CardSource.story);
      final cards = await repo.watchCards().first;
      expect(cards, hasLength(1));
      expect(cards.single.schedule, card);
      expect(cards.single.source, CardSource.story);
      await repo.upsertCard(card, CardSource.story);
      expect(await repo.watchCards().first, hasLength(1));
    },
  );

  test('deleteMemory removes it from watchMemories', () async {
    await db.collection('users/u1/memories').doc('m1').set({
      'fact': 'Has a dog',
      'createdAt': Timestamp.fromDate(DateTime.utc(2026, 12, 1)),
      'sourceSessionId': 's1',
    });
    await db.collection('users/u1/memories').doc('m2').set({
      'fact': 'Likes coffee',
      'createdAt': Timestamp.fromDate(DateTime.utc(2026, 12, 2)),
      'sourceSessionId': 's1',
    });
    expect(
      (await repo.watchMemories().first).map((m) => m.id),
      containsAll(['m1', 'm2']),
    );
    await repo.deleteMemory('m1');
    final after = await repo.watchMemories().first;
    expect(after.map((Memory m) => m.id), ['m2']);
  });

  group('watchDays', () {
    test('empty before anything happened', () async {
      expect(await repo.watchDays().first, isEmpty);
    });

    test('reads started, doneSteps and completedAtLocal per day', () async {
      await repo.startDay('rome-1');
      await repo.markStepDone('rome-1', FlowStep.game);
      await repo.markStepDone('rome-1', FlowStep.story);
      await repo.markStepDone('rome-2', FlowStep.game);
      await repo.completeDay('rome-1', DateTime(2026, 12, 22, 21, 5, 7));

      final days = await repo.watchDays().first;
      expect(days['rome-1']!.started, isTrue);
      expect(days['rome-1']!.doneSteps, {FlowStep.game, FlowStep.story});
      expect(
        days['rome-1']!.completedAtLocal,
        DateTime(2026, 12, 22, 21, 5, 7),
      );
      expect(days['rome-2']!.started, isFalse);
      expect(days['rome-2']!.doneSteps, {FlowStep.game});
      expect(days['rome-2']!.completedAtLocal, isNull);
    });
  });
}
