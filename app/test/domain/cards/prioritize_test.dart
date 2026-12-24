import 'package:flutter_test/flutter_test.dart';
import 'package:viaggio/data/user_repository.dart';
import 'package:viaggio/domain/assessment/skill.dart';
import 'package:viaggio/domain/cards/prioritize.dart';
import 'package:viaggio/domain/cards/card_schedule.dart';
import 'package:viaggio/domain/cards/fsrs.dart';
import 'package:viaggio/domain/user/user_profile.dart';

StoredCard card(String id, CardSource source, {int errors = 0}) => StoredCard(
  CardSchedule(cardId: id, memory: FsrsCard.fresh(DateTime.utc(2026, 12, 24))),
  source,
  errors: errors,
);

List<String> ids(List<StoredCard> cards) =>
    cards.map((c) => c.schedule.cardId).toList();

void main() {
  final due = [
    card('a', CardSource.game),
    card('b', CardSource.chat),
    card('c', CardSource.story),
    card('d', CardSource.writing),
  ];

  test('a card with 3 errors goes first', () {
    expect(
      ids(prioritizeDue(due, weakest: null, errorCounts: const {'c': 3})),
      ['c', 'a', 'b', 'd'],
    );
  });

  test('more errors first; equal errors put the weakest skill first', () {
    expect(
      ids(
        prioritizeDue(
          due,
          weakest: Skill.speaking,
          errorCounts: const {'a': 1, 'b': 1, 'd': 2},
        ),
      ),
      ['d', 'b', 'a', 'c'],
    );
  });

  test('weakest skill sources: writing, and reading/listening', () {
    expect(
      ids(prioritizeDue(due, weakest: Skill.writing, errorCounts: const {})),
      ['d', 'a', 'b', 'c'],
    );
    expect(
      ids(prioritizeDue(due, weakest: Skill.listening, errorCounts: const {})),
      ['a', 'c', 'b', 'd'],
    );
  });

  test('no weakest skill and no errors: the order stays', () {
    expect(ids(prioritizeDue(due, weakest: null, errorCounts: const {})), [
      'a',
      'b',
      'c',
      'd',
    ]);
  });

  test('errorCountsOf reads the stored error counts', () {
    expect(errorCountsOf([card('x', CardSource.chat, errors: 2), due[0]]), {
      'x': 2,
    });
  });
}
