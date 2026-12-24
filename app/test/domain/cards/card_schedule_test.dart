import 'package:flutter_test/flutter_test.dart';
import 'package:viaggio/domain/cards/card_schedule.dart';
import 'package:viaggio/domain/cards/fsrs.dart';

void main() {
  final now = DateTime(2026, 3, 10, 9, 30);

  test('the four grade buttons map to FSRS Again, Hard, Good, Easy', () {
    expect(
      {for (final g in ReviewGrade.values) g.name: g.rating},
      {
        'again': Rating.again,
        'hard': Rating.hard,
        'good': Rating.good,
        'easy': Rating.easy,
      },
    );
  });

  test('a new card is an FSRS new card due now', () {
    final c = CardSchedule.newCard('c1', now);
    expect(c.cardId, 'c1');
    expect(c.due, now);
    expect(c.memory, FsrsCard.fresh(now));
  });

  test('review schedules with FSRS and keeps the card id', () {
    final c = review(CardSchedule.newCard('c1', now), ReviewGrade.good, now);
    expect(c.cardId, 'c1');
    expect(c.memory, schedule(FsrsCard.fresh(now), Rating.good, now));
    expect(c.due, DateTime(2026, 3, 13, 9, 30));
  });

  group('lazy migration of an SM-2 card', () {
    test('never reviewed (0 reps, interval 0): a new card', () {
      final c = CardSchedule.fromSm2(
        cardId: 'w',
        ease: 2.5,
        intervalDays: 0,
        repetitions: 0,
        due: now,
      );
      expect(c.memory, FsrsCard.fresh(now));
    });

    test('a learned card keeps its interval as stability, never resets', () {
      final due = DateTime.utc(2026, 3, 16);
      final c = CardSchedule.fromSm2(
        cardId: 'w',
        ease: 2.5,
        intervalDays: 6,
        repetitions: 2,
        due: due,
      );
      expect(c.memory.state, CardState.review);
      expect(c.memory.stability, 6);
      expect(c.memory.difficulty, 5);
      expect(c.memory.reps, 2);
      expect(c.memory.lapses, 0);
      expect(c.memory.scheduledDays, 6);
      expect(c.memory.lastReview, DateTime.utc(2026, 3, 10));
      expect(c.due, due);
      // Reviewed on time with Good: retention is 0.9, the interval grows.
      final next = review(c, ReviewGrade.good, due);
      expect(next.memory.reps, 3);
      expect(next.memory.state, CardState.review);
      expect(next.memory.stability, closeTo(20.637233245556732, 1e-9));
      expect(next.memory.scheduledDays, 21);
    });

    test('ease maps to difficulty: lower ease is harder, within 1..10', () {
      double d(double ease) => CardSchedule.fromSm2(
        cardId: 'w',
        ease: ease,
        intervalDays: 6,
        repetitions: 2,
        due: now,
      ).memory.difficulty;
      expect(d(2.5), 5);
      expect(d(1.3), closeTo(9.8, 1e-9));
      expect(d(3.0), 3);
      expect(d(5.0), 1);
      expect(d(1.3), greaterThan(d(2.5)));
    });

    test('a card last failed in SM-2 (0 reps, interval 1) is relearning', () {
      final c = CardSchedule.fromSm2(
        cardId: 'w',
        ease: 2.3,
        intervalDays: 1,
        repetitions: 0,
        due: now,
      );
      expect(c.memory.state, CardState.relearning);
      expect(c.memory.stability, 1);
      expect(c.memory.lapses, 1);
    });

    test('legacy mirror: ease, intervalDays, repetitions for old builds', () {
      final c = review(CardSchedule.newCard('c', now), ReviewGrade.good, now);
      expect(c.legacyIntervalDays, 3);
      expect(c.legacyRepetitions, 1);
      expect(c.legacyEase, greaterThanOrEqualTo(1.3));
      expect(CardSchedule.newCard('c', now).legacyEase, 2.5);
      final m = CardSchedule.fromSm2(
        cardId: 'w',
        ease: 2.7,
        intervalDays: 6,
        repetitions: 2,
        due: now,
      );
      expect(m.legacyEase, closeTo(2.7, 1e-9));
    });
  });

  test('CardSchedule has value equality', () {
    expect(CardSchedule.newCard('c', now), CardSchedule.newCard('c', now));
    expect(
      CardSchedule.newCard('c', now).hashCode,
      CardSchedule.newCard('c', now).hashCode,
    );
    expect(
      CardSchedule.newCard('c', now),
      isNot(CardSchedule.newCard('d', now)),
    );
  });

  group('dueToday', () {
    CardSchedule card(String id, DateTime due) =>
        CardSchedule(cardId: id, memory: FsrsCard.fresh(due));

    test('includes cards due until end of today, excludes later ones', () {
      final all = [
        card('past', DateTime(2026, 3, 8)),
        card('lateToday', DateTime(2026, 3, 10, 23, 59)),
        card('tomorrow', DateTime(2026, 3, 11)),
      ];
      expect(dueToday(all, now).map((c) => c.cardId), ['past', 'lateToday']);
    });

    test('most overdue first', () {
      final all = [
        card('b', DateTime(2026, 3, 9)),
        card('a', DateTime(2026, 3, 1)),
        card('c', DateTime(2026, 3, 10)),
      ];
      expect(dueToday(all, now).map((c) => c.cardId), ['a', 'b', 'c']);
    });

    test('respects limit (default 20) and does not mutate input', () {
      final all = [
        for (var i = 0; i < 30; i++) card('c$i', DateTime(2026, 3, 1 + i % 9)),
      ];
      final copy = List.of(all);
      expect(dueToday(all, now), hasLength(20));
      expect(dueToday(all, now, limit: 5), hasLength(5));
      expect(all, copy);
    });

    test('migrated SM-2 and FSRS cards order by due together', () {
      final all = [
        card('fsrs', DateTime(2026, 3, 9)),
        CardSchedule.fromSm2(
          cardId: 'sm2',
          ease: 2.5,
          intervalDays: 6,
          repetitions: 2,
          due: DateTime(2026, 3, 5),
        ),
      ];
      expect(dueToday(all, now).map((c) => c.cardId), ['sm2', 'fsrs']);
    });
  });
}
