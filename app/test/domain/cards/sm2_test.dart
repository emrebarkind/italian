import 'package:flutter_test/flutter_test.dart';
import 'package:viaggio/domain/cards/sm2.dart';

void main() {
  final now = DateTime(2026, 3, 10, 9, 30);

  test('new card starts with ease 2.5, no repetitions, due now', () {
    final c = CardSchedule.newCard('c1', now);
    expect(c.cardId, 'c1');
    expect(c.ease, 2.5);
    expect(c.intervalDays, 0);
    expect(c.repetitions, 0);
    expect(c.due, now);
  });

  test('good: intervals go 1, 6, then round(6 * ease)', () {
    final s0 = CardSchedule.newCard('c1', now);
    final s1 = review(s0, ReviewGrade.good, now);
    expect(s1.intervalDays, 1);
    expect(s1.repetitions, 1);
    final s2 = review(s1, ReviewGrade.good, now);
    expect(s2.intervalDays, 6);
    expect(s2.repetitions, 2);
    final s3 = review(s2, ReviewGrade.good, now);
    expect(s3.intervalDays, (6 * s2.ease).round());
    expect(s3.repetitions, 3);
  });

  test('good leaves ease unchanged; easy raises it; hard lowers it', () {
    final s = CardSchedule.newCard('c', now);
    expect(review(s, ReviewGrade.good, now).ease, closeTo(2.5, 1e-9));
    expect(review(s, ReviewGrade.easy, now).ease, closeTo(2.6, 1e-9));
    expect(review(s, ReviewGrade.hard, now).ease, closeTo(2.36, 1e-9));
  });

  test('hard counts as successful recall and advances repetitions', () {
    final s = review(CardSchedule.newCard('c', now), ReviewGrade.hard, now);
    expect(s.repetitions, 1);
    expect(s.intervalDays, 1);
  });

  test('again resets repetitions, interval 1, ease drops 0.2', () {
    var s = CardSchedule.newCard('c', now);
    s = review(s, ReviewGrade.good, now);
    s = review(s, ReviewGrade.good, now);
    final failed = review(s, ReviewGrade.again, now);
    expect(failed.repetitions, 0);
    expect(failed.intervalDays, 1);
    expect(failed.ease, closeTo(s.ease - 0.2, 1e-9));
  });

  test('ease never goes below 1.3', () {
    var s = CardSchedule.newCard('c', now);
    for (var i = 0; i < 20; i++) {
      s = review(s, ReviewGrade.again, now);
      expect(s.ease, greaterThanOrEqualTo(1.3));
    }
    expect(s.ease, 1.3);
    s = review(s, ReviewGrade.hard, now);
    expect(s.ease, 1.3);
  });

  test(
    'due is now plus intervalDays by calendar date, keeping time of day',
    () {
      final s = review(CardSchedule.newCard('c', now), ReviewGrade.good, now);
      expect(s.due, DateTime(2026, 3, 11, 9, 30));
      final month = DateTime(2026, 3, 31, 8);
      final t = review(
        CardSchedule.newCard('c', month),
        ReviewGrade.good,
        month,
      );
      expect(t.due, DateTime(2026, 4, 1, 8));
    },
  );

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
    CardSchedule card(String id, DateTime due) => CardSchedule(
      cardId: id,
      ease: 2.5,
      intervalDays: 1,
      repetitions: 1,
      due: due,
    );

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
  });
}
