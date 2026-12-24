import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:viaggio/data/card_helpers.dart';
import 'package:viaggio/data/user_repository.dart';
import 'package:viaggio/domain/content/models.dart';
import 'package:viaggio/domain/user/user_profile.dart';

void main() {
  late FakeFirebaseFirestore db;
  late UserRepository repo;
  final now = DateTime.utc(2026, 12, 24, 9);

  setUp(() {
    db = FakeFirebaseFirestore();
    repo = UserRepository(firestore: db, uid: 'u1');
  });

  Future<bool> save() => addLessonChunkIfAbsent(
    repo,
    italian: ' Un caffè, per favore. ',
    english: 'A coffee, please.',
    now: now,
  );

  test('saving a lesson chunk makes a pattern card for review', () async {
    expect(await save(), isTrue);
    final doc = await db.doc('users/u1/cards/p_2d7e4a90bf47').get();
    expect(doc.data(), {
      'cardId': 'p_2d7e4a90bf47',
      'due': Timestamp.fromDate(now),
      'stability': 0.0,
      'difficulty': 0.0,
      'reps': 0,
      'lapses': 0,
      'fsrsState': 'new',
      'scheduledDays': 0,
      'lastReview': null,
      'ease': 2.5,
      'intervalDays': 0,
      'repetitions': 0,
      'source': 'story',
      'kind': 'pattern',
      'front': 'Un caffè, per favore.',
      'back': 'A coffee, please.',
      'lessonChunk': true,
    });
    final card = (await repo.watchCards().first).single;
    expect(card.kind, CardKind.pattern);
    expect(card.lessonChunk, isTrue);
    expect(card.front, 'Un caffè, per favore.');
    expect(card.back, 'A coffee, please.');
  });

  test('saving the same chunk twice keeps one card and its schedule', () async {
    expect(await save(), isTrue);
    await db.doc('users/u1/cards/p_2d7e4a90bf47').update({'repetitions': 3});
    expect(await save(), isFalse);
    final cards = await db.collection('users/u1/cards').get();
    expect(cards.docs, hasLength(1));
    expect(cards.docs.single.data()['repetitions'], 3);
  });

  test('a chat correction with the same sentence is not overwritten', () async {
    await db.doc('users/u1/cards/p_2d7e4a90bf47').set({
      'cardId': 'p_2d7e4a90bf47',
      'kind': 'pattern',
      'front': 'Un caffè, per favore.',
      'back': 'un caffè per piacere',
      'ease': 2.5,
      'intervalDays': 0,
      'repetitions': 0,
      'due': Timestamp.fromDate(now),
      'source': 'chat',
    });
    expect(await save(), isFalse);
    final card = (await repo.watchCards().first).single;
    expect(card.back, 'un caffè per piacere');
    expect(card.lessonChunk, isFalse);
  });

  group("the day's patterns as lesson chunk cards", () {
    const patterns = [
      LessonPattern(
        italian: 'Un caffè, per favore.',
        english: 'A coffee, please.',
      ),
      LessonPattern(italian: 'Piacere!', english: 'Nice to meet you!'),
      LessonPattern(italian: 'Piacere!', english: 'Nice to meet you!'),
    ];

    test('are added once, marked as lesson chunks from the Say step', () async {
      expect(
        await addLessonChunksIfAbsent(repo, patterns, now, CardSource.game),
        2,
      );
      expect(
        await addLessonChunksIfAbsent(repo, patterns, now, CardSource.game),
        0,
      );
      final cards = await repo.watchCards().first;
      expect(cards, hasLength(2));
      for (final c in cards) {
        expect(c.kind, CardKind.pattern);
        expect(c.lessonChunk, isTrue);
        expect(c.source, CardSource.game);
      }
      expect(cards.map((c) => c.schedule.cardId), contains('p_2d7e4a90bf47'));
    });

    test('a chunk saved before keeps its schedule', () async {
      await save();
      await db.doc('users/u1/cards/p_2d7e4a90bf47').update({'repetitions': 3});
      expect(
        await addLessonChunksIfAbsent(repo, patterns, now, CardSource.game),
        1,
      );
      final doc = await db.doc('users/u1/cards/p_2d7e4a90bf47').get();
      expect(doc.data()!['repetitions'], 3);
      expect(doc.data()!['source'], 'story');
    });
  });
}
