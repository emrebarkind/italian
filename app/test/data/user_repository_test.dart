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

  test('markStepDone twice does not duplicate doneSteps', () async {
    await repo.markStepDone('day-1', FlowStep.game);
    await repo.markStepDone('day-1', FlowStep.game);
    await repo.markStepDone('day-1', FlowStep.story);
    final doc = await db.doc('users/u1/days/day-1').get();
    expect(doc.data()!['doneSteps'], ['game', 'story']);
    expect(doc.data()!['startedAt'], isA<Timestamp>());
  });

  test('markStepDone keeps the first startedAt', () async {
    await repo.markStepDone('day-1', FlowStep.game);
    final first = (await db.doc('users/u1/days/day-1').get())
        .data()!['startedAt'];
    await repo.markStepDone('day-1', FlowStep.story);
    final second = (await db.doc('users/u1/days/day-1').get())
        .data()!['startedAt'];
    expect(second, first);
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
}
