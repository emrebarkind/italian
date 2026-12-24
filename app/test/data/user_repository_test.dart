import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:viaggio/data/user_repository.dart';
import 'package:viaggio/domain/assessment/skill.dart';
import 'package:viaggio/domain/assessment/unit_exam.dart';
import 'package:viaggio/domain/cards/card_schedule.dart';
import 'package:viaggio/domain/cards/fsrs.dart';
import 'package:viaggio/domain/curriculum/cefr.dart';
import 'package:viaggio/domain/progress/daily_flow.dart';
import 'package:viaggio/domain/progress/streak.dart';
import 'package:viaggio/domain/user/memory.dart';
import 'package:viaggio/domain/user/learning_goal.dart';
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

  group('raiseLevel', () {
    Future<Map<String, dynamic>> stored() async =>
        (await db.doc('users/u1').get()).data()!;

    test('writes the level and leaves the rest of the profile', () async {
      await repo.saveProfile(profile.copyWith(measuredLevel: 'A0'));
      final before = await stored();
      await repo.raiseLevel(Cefr.a0);
      expect((await stored())['measuredLevel'], 'a1');
      expect((await stored()).keys.toSet().difference(before.keys.toSet()), {
        'placementLevel',
      });
      for (final key in before.keys.where((k) => k != 'measuredLevel')) {
        expect((await stored())[key], before[key], reason: key);
      }
    });

    test('never lowers, and writes only a change', () async {
      await repo.saveProfile(profile.copyWith(measuredLevel: 'b1'));
      var writes = -1; // The first snapshot is the current document.
      final sub = db.doc('users/u1').snapshots().listen((_) => writes++);
      addTearDown(sub.cancel);
      await repo.raiseLevel(Cefr.a0);
      await repo.raiseLevel(Cefr.a2);
      await pumpEventQueue();
      expect((await stored())['measuredLevel'], 'b1');
      expect(writes, 0);
    });

    test('keeps the level the learner started at, once', () async {
      await repo.saveProfile(profile.copyWith(measuredLevel: 'A0'));
      expect((await stored()).containsKey('placementLevel'), isFalse);
      await repo.raiseLevel(Cefr.a0);
      expect((await stored())['placementLevel'], 'a0');
      await repo.raiseLevel(Cefr.a1);
      expect((await stored())['measuredLevel'], 'a2');
      expect((await stored())['placementLevel'], 'a0');
    });

    test('without a profile it creates nothing', () async {
      await repo.raiseLevel(Cefr.a0);
      expect((await db.doc('users/u1').get()).exists, isFalse);
    });
  });

  group('placementLevel', () {
    Future<Object?> placement() async =>
        (await db.doc('users/u1').get()).data()!['placementLevel'];

    test('is written at onboarding, in lowercase', () async {
      await repo.saveOnboarding(profile); // 'A1'
      expect(await placement(), 'a1');
    });

    test('is never changed by a later onboarding or profile save', () async {
      await repo.saveOnboarding(profile);
      await repo.saveOnboarding(profile.copyWith(measuredLevel: 'b1'));
      expect(await placement(), 'a1');
      final read = (await repo.watchProfile().first)!;
      expect(read.measuredLevel, 'b1');
      await repo.saveProfile(read.copyWith(reminderTime: '07:00'));
      expect(await placement(), 'a1');
    });

    test('a failed look-up does not stop onboarding', () async {
      // Writes work, reads fail.
      final offline = FakeFirebaseFirestore(
        securityRules: '''
service cloud.firestore {
  match /databases/{database}/documents {
    match /users/{uid} {
      allow write: if true;
    }
  }
}''',
      );
      await UserRepository(
        firestore: offline,
        uid: 'u1',
      ).saveOnboarding(profile);
      final stored =
          ((jsonDecode(offline.dump()) as Map)['users'] as Map)['u1'] as Map;
      expect(stored['measuredLevel'], 'A1');
      // Unknown whether one is stored, so none is written over it.
      expect(stored.containsKey('placementLevel'), isFalse);
    });
  });

  test('saveOnboarding writes no travel fields', () async {
    await repo.saveOnboarding(profile);
    final d = (await db.doc('users/u1').get()).data()!;
    for (final key in ['path', 'tripCities', 'tripDate', 'biggestFear']) {
      expect(d.containsKey(key), isFalse, reason: key);
    }
  });

  test('legacy trip profile still loads', () async {
    await db.doc('users/u1').set({
      'name': 'Ada',
      'reason': 'travel',
      'interests': <String>[],
      'measuredLevel': 'a0',
      'dailyMinutes': 5,
      'reminderTime': '08:00',
      'timezone': 'UTC',
      'path': 'trip',
      'tripCities': ['rome'],
      'tripDate': '2027-05-01',
      'biggestFear': 'emergencies',
    });
    final p = (await repo.watchProfile().first)!;
    expect(p.name, 'Ada');
    expect(p.goal, LearningGoal.personalGrowth);
  });

  test('goal is saved as its id; reason is no longer written', () async {
    await repo.saveOnboarding(profile.copyWith(goal: LearningGoal.familyRoots));
    final d = (await db.doc('users/u1').get()).data()!;
    expect(d['goal'], 'family_roots');
    expect(d.containsKey('reason'), isFalse);
    expect((await repo.watchProfile().first)!.goal, LearningGoal.familyRoots);
  });

  test('conversion fields round-trip and default to null', () async {
    final p = profile.copyWith(
      selfLevel: 'few_words',
      reviewPromptAnswer: 'yes',
      highlightedPlan: 'annual',
      onboardingCompletedAt: DateTime.utc(2026, 12, 23, 9, 30),
    );
    await repo.saveOnboarding(p);
    final d = (await db.doc('users/u1').get()).data()!;
    expect(d['selfLevel'], 'few_words');
    expect(d['reviewPromptAnswer'], 'yes');
    expect(d['highlightedPlan'], 'annual');
    expect(d['onboardingCompletedAt'], isA<Timestamp>());
    final read = (await repo.watchProfile().first)!;
    expect(read.copyWith(streak: profile.streak), p);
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
    expect(legacy.onboardingRoleplayDone, isFalse);
  });

  test('profiles differing only in the roleplay flag are not equal', () {
    expect(profile, isNot(profile.copyWith(onboardingRoleplayDone: true)));
  });

  test('old step names still count as done', () async {
    await db.doc('users/u1/days/rome-1').set({
      'doneSteps': ['game', 'story', 'chat', 'review'],
    });
    await db.doc('users/u1/days/rome-2').set({
      'doneSteps': ['unknown'],
    });
    final days = await repo.watchDays().first;
    expect(days['rome-1']!.doneSteps, {
      FlowStep.say,
      FlowStep.listen,
      FlowStep.use,
      FlowStep.keep,
    });
    expect(days['rome-2']!.doneSteps, isEmpty);
  });

  test('markStepDone twice does not duplicate doneSteps', () async {
    await repo.markStepDone('day-1', FlowStep.say);
    await repo.markStepDone('day-1', FlowStep.say);
    await repo.markStepDone('day-1', FlowStep.listen);
    final doc = await db.doc('users/u1/days/day-1').get();
    expect(doc.data()!['doneSteps'], ['say', 'listen']);
  });

  test(
    'markStepDone works without a prior document and is write-only',
    () async {
      expect((await db.doc('users/u1/days/new').get()).exists, isFalse);
      await repo.markStepDone('new', FlowStep.keep);
      final data = (await db.doc('users/u1/days/new').get()).data()!;
      expect(data['doneSteps'], ['keep']);
      expect(data.containsKey('startedAt'), isFalse);
    },
  );

  test('startDay sets startedAt and markStepDone preserves it', () async {
    await repo.startDay('day-1');
    final first = (await db.doc('users/u1/days/day-1').get())
        .data()!['startedAt'];
    expect(first, isA<Timestamp>());
    await repo.markStepDone('day-1', FlowStep.listen);
    final data = (await db.doc('users/u1/days/day-1').get()).data()!;
    expect(data['startedAt'], first);
    expect(data['doneSteps'], ['listen']);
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
        memory: FsrsCard(
          due: DateTime.utc(2026, 12, 28),
          stability: 6.5,
          difficulty: 4.2,
          reps: 3,
          lapses: 1,
          state: CardState.review,
          scheduledDays: 6,
          lastReview: DateTime.utc(2026, 12, 22),
        ),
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

  test('upsertCard writes FSRS fields plus the SM-2 mirror', () async {
    final card = review(
      CardSchedule.newCard('w1', DateTime.utc(2026, 12, 21)),
      ReviewGrade.good,
      DateTime.utc(2026, 12, 21, 9),
    );
    await repo.upsertCard(card, CardSource.game);
    final d = (await db.doc('users/u1/cards/w1').get()).data()!;
    expect(d['stability'], card.memory.stability);
    expect(d['difficulty'], card.memory.difficulty);
    expect(d['reps'], 1);
    expect(d['lapses'], 0);
    expect(d['fsrsState'], 'review');
    expect(d['scheduledDays'], 3);
    expect(
      (d['lastReview'] as Timestamp).toDate().toUtc(),
      DateTime.utc(2026, 12, 21, 9),
    );
    expect(
      (d['due'] as Timestamp).toDate().toUtc(),
      DateTime.utc(2026, 12, 24, 9),
    );
    // Older app builds still read these.
    expect(d['intervalDays'], 3);
    expect(d['repetitions'], 1);
    expect(d['ease'], isA<double>());
  });

  test('an SM-2 card is migrated on read and written only on review', () async {
    await db.doc('users/u1/cards/w_old').set({
      'cardId': 'w_old',
      'ease': 2.5,
      'intervalDays': 6,
      'repetitions': 2,
      'due': Timestamp.fromDate(DateTime.utc(2026, 12, 27)),
      'source': 'story',
    });
    final card = (await repo.watchCards().first).single;
    expect(
      card.schedule,
      CardSchedule.fromSm2(
        cardId: 'w_old',
        ease: 2.5,
        intervalDays: 6,
        repetitions: 2,
        due: DateTime.utc(2026, 12, 27),
      ),
    );
    expect(card.schedule.memory.state, CardState.review);
    expect(
      (await db.doc('users/u1/cards/w_old').get()).data()!,
      isNot(contains('stability')),
    );
    await repo.upsertCard(
      review(card.schedule, ReviewGrade.good, DateTime.utc(2026, 12, 27, 9)),
      card.source,
    );
    final d = (await db.doc('users/u1/cards/w_old').get()).data()!;
    expect(d['fsrsState'], 'review');
    expect(d['reps'], 3);
    expect(d['stability'], greaterThan(6));
  });

  test('a card written by the server (SM-2 shape) reads as new', () async {
    // The shape of functions/src/chat/postCallWebhook.ts and
    // writing/writingFeedback.ts.
    await db.doc('users/u1/cards/p_srv').set({
      'errors': 1,
      'cardId': 'p_srv',
      'kind': 'pattern',
      'front': 'Vorrei un caffè',
      'back': 'voglio caffè',
      'ease': 2.5,
      'intervalDays': 0,
      'repetitions': 0,
      'due': Timestamp.fromDate(DateTime.utc(2026, 12, 21)),
      'source': 'chat',
    });
    final card = (await repo.watchCards().first).single;
    expect(card.schedule.memory, FsrsCard.fresh(DateTime.utc(2026, 12, 21)));
  });

  test('old cards without kind load as word cards', () async {
    await db.doc('users/u1/cards/w_ciao').set({
      'cardId': 'w_ciao',
      'ease': 2.5,
      'intervalDays': 0,
      'repetitions': 0,
      'due': Timestamp.fromDate(DateTime.utc(2026, 12, 21)),
      'source': 'game',
    });
    final card = (await repo.watchCards().first).single;
    expect(card.kind, CardKind.word);
    expect(card.front, isNull);
  });

  test('skill evidence round-trips; one document per source', () async {
    expect(await repo.watchSkillEvidence().first, isEmpty);
    final e = SkillEvidence(
      skill: Skill.listening,
      score: 1,
      at: DateTime.utc(2026, 12, 24, 9),
      source: 'story:rome-1',
    );
    await repo.addSkillEvidence(e);
    await repo.addSkillEvidence(e);
    await repo.addSkillEvidence(
      SkillEvidence(
        skill: Skill.speaking,
        score: .8,
        at: DateTime.utc(2026, 12, 24, 10),
        source: 'chat:s/1',
      ),
    );
    final all = await repo.watchSkillEvidence().first;
    expect(all, hasLength(2));
    final listening = all.firstWhere((x) => x.skill == Skill.listening);
    expect(listening.score, 1.0);
    expect(listening.source, 'story:rome-1');
    expect(listening.at, DateTime.utc(2026, 12, 24, 9));
  });

  test('addSkillEvidenceIfAbsent keeps what is stored for the skill and '
      'source', () async {
    SkillEvidence e(Skill skill, String source, double score) => SkillEvidence(
      skill: skill,
      score: score,
      at: DateTime.utc(2026, 12, 22),
      source: source,
    );
    await repo.addSkillEvidence(e(Skill.reading, 'game:rome-1', .4));
    await repo.addSkillEvidenceIfAbsent(e(Skill.reading, 'game:rome-1', 1));
    await repo.addSkillEvidenceIfAbsent(e(Skill.reading, 'game:rome-2', .6));
    await repo.addSkillEvidenceIfAbsent(e(Skill.speaking, 'game:rome-1', .8));
    final all = await repo.watchSkillEvidence().first;
    expect(
      {for (final x in all) (x.skill, x.source, x.score)},
      {
        (Skill.reading, 'game:rome-1', .4),
        (Skill.reading, 'game:rome-2', .6),
        (Skill.speaking, 'game:rome-1', .8),
      },
    );
  });

  test('unknown skill documents are skipped', () async {
    await db.doc('users/u1/skills/x').set({
      'skill': 'dancing',
      'score': 1,
      'at': Timestamp.fromDate(DateTime.utc(2026)),
      'source': 'x',
    });
    expect(await repo.watchSkillEvidence().first, isEmpty);
  });

  test('exam results round-trip; a pass is never replaced by a fail', () async {
    expect(await repo.watchExamResults().first, isEmpty);
    final pass = gradeUnitExam({for (final s in Skill.values) s: .8});
    await repo.saveExamResult('rome', pass, DateTime.utc(2026, 12, 24));
    var read = (await repo.watchExamResults().first)['rome']!;
    expect(read.passed, isTrue);
    expect(read.scores[Skill.writing], .8);
    final fail = gradeUnitExam(
      {for (final s in Skill.values) s: .2},
      topicsBySkill: {
        Skill.reading: ['essere'],
      },
    );
    await repo.saveExamResult('rome', fail, DateTime.utc(2026, 12, 25));
    read = (await repo.watchExamResults().first)['rome']!;
    expect(read.passed, isTrue);
    await repo.saveExamResult('milan', fail, DateTime.utc(2026, 12, 25));
    read = (await repo.watchExamResults().first)['milan']!;
    expect(read.passed, isFalse);
    expect(read.weakTopics, ['essere']);
  });

  test('the review pack moves matching pattern cards to the head', () async {
    Future<void> card(String id, String front, String back, DateTime due) =>
        db.doc('users/u1/cards/$id').set({
          'cardId': id,
          'kind': 'pattern',
          'front': front,
          'back': back,
          'ease': 2.5,
          'intervalDays': 3,
          'repetitions': 2,
          'due': Timestamp.fromDate(due),
          'source': 'chat',
        });
    await card(
      'p_1',
      'Vorrei un caffè',
      'Voglio caffè',
      DateTime.utc(2026, 12, 30),
    );
    await card(
      'p_2',
      'Sono di Londra',
      'Io è di Londra',
      DateTime.utc(2026, 12, 29),
    );
    await db.doc('users/u1/cards/w_old').set({
      'cardId': 'w_old',
      'ease': 2.5,
      'intervalDays': 1,
      'repetitions': 1,
      'due': Timestamp.fromDate(DateTime.utc(2026, 12, 1)),
      'source': 'game',
    });
    final n = await repo.queueReviewPack([
      'Vorrei un caffè',
    ], DateTime.utc(2026, 12, 24));
    expect(n, 1);
    final cards = {
      for (final c in await repo.watchCards().first) c.schedule.cardId: c,
    };
    expect(
      cards['p_1']!.schedule.due.isBefore(cards['w_old']!.schedule.due),
      isTrue,
    );
    expect(cards['p_2']!.schedule.due, DateTime.utc(2026, 12, 29));
  });

  test(
    'a review pack with no matching card queues every pattern card',
    () async {
      await db.doc('users/u1/cards/p_1').set({
        'cardId': 'p_1',
        'kind': 'pattern',
        'front': 'Sono di Londra',
        'back': 'Io è di Londra',
        'ease': 2.5,
        'intervalDays': 3,
        'repetitions': 2,
        'due': Timestamp.fromDate(DateTime.utc(2026, 12, 30)),
        'source': 'chat',
      });
      expect(
        await repo.queueReviewPack(['numbers'], DateTime.utc(2026, 12, 24)),
        1,
      );
      final c = (await repo.watchCards().first).single;
      expect(c.schedule.due.isAfter(DateTime.utc(2026, 12, 24)), isFalse);
    },
  );

  test('cards read their error count; none stored is 0', () async {
    await db.doc('users/u1/cards/p_e').set({
      'cardId': 'p_e',
      'kind': 'pattern',
      'front': 'a',
      'back': 'b',
      'ease': 2.5,
      'intervalDays': 0,
      'repetitions': 0,
      'due': Timestamp.fromDate(DateTime.utc(2026, 12, 21)),
      'source': 'chat',
      'errors': 3,
    });
    await repo.upsertCard(
      CardSchedule.newCard('w_x', DateTime.utc(2026, 12, 21)),
      CardSource.game,
    );
    final cards = {
      for (final c in await repo.watchCards().first) c.schedule.cardId: c,
    };
    expect(cards['p_e']!.errors, 3);
    expect(cards['w_x']!.errors, 0);
  });

  test('writing pattern cards load with source writing', () async {
    await db.doc('users/u1/cards/p_w').set({
      'cardId': 'p_w',
      'kind': 'pattern',
      'front': 'Sono andato a Roma.',
      'back': 'Io ho andato a Roma.',
      'ease': 2.5,
      'intervalDays': 0,
      'repetitions': 0,
      'due': Timestamp.fromDate(DateTime.utc(2026, 12, 21)),
      'source': 'writing',
    });
    final card = (await repo.watchCards().first).single;
    expect(card.source, CardSource.writing);
    expect(card.kind, CardKind.pattern);
  });

  test('records the last weekly writing as a local date-time', () async {
    expect(await repo.watchLastWriting().first, isNull);
    await repo.recordWriting(DateTime(2026, 12, 24, 21, 5));
    expect(await repo.watchLastWriting().first, DateTime(2026, 12, 24, 21, 5));
  });

  test('pattern cards keep front and back through grading', () async {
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
    var card = (await repo.watchCards().first).single;
    expect(card.kind, CardKind.pattern);
    expect(card.front, 'Vorrei un caffè');
    expect(card.back, 'io voglio un caffè');
    await repo.upsertCard(
      review(card.schedule, ReviewGrade.good, DateTime.utc(2026, 12, 21)),
      CardSource.chat,
    );
    card = (await repo.watchCards().first).single;
    expect(card.kind, CardKind.pattern);
    expect(card.front, 'Vorrei un caffè');
    expect(card.schedule.memory.reps, 1);
  });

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
      await repo.markStepDone('rome-1', FlowStep.say);
      await repo.markStepDone('rome-1', FlowStep.listen);
      await repo.markStepDone('rome-2', FlowStep.say);
      await repo.completeDay('rome-1', DateTime(2026, 12, 22, 21, 5, 7));

      final days = await repo.watchDays().first;
      expect(days['rome-1']!.started, isTrue);
      expect(days['rome-1']!.doneSteps, {FlowStep.say, FlowStep.listen});
      expect(
        days['rome-1']!.completedAtLocal,
        DateTime(2026, 12, 22, 21, 5, 7),
      );
      expect(days['rome-2']!.started, isFalse);
      expect(days['rome-2']!.doneSteps, {FlowStep.say});
      expect(days['rome-2']!.completedAtLocal, isNull);
    });
  });

  test('dueConceptNames: due concepts, weakest first, named', () async {
    final db = FakeFirebaseFirestore();
    final repo = UserRepository(firestore: db, uid: 'u9');
    final col = db.collection('users').doc('u9').collection('concept_mastery');
    final now = DateTime(2026, 12, 24, 10);
    await col.doc('it.a').set({
      'name': 'Avere',
      'pKnown': 0.4,
      'due': Timestamp.fromDate(now.subtract(const Duration(days: 1))),
    });
    await col.doc('it.e').set({
      'name': 'Essere',
      'pKnown': 0.1,
      'due': Timestamp.fromDate(now.subtract(const Duration(hours: 1))),
    });
    await col.doc('it.f').set({
      'name': 'Future',
      'pKnown': 0.05,
      'due': Timestamp.fromDate(now.add(const Duration(days: 3))),
    });
    await col.doc('it.x').set({'pKnown': 0.2, 'due': Timestamp.fromDate(now)});
    expect(await repo.dueConceptNames(now), ['Essere', 'Avere']);
  });
}
