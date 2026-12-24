import 'package:meta/meta.dart';

import 'fsrs.dart';

/// The learner's self-assessed recall on a flipped card (the four grade
/// buttons), as an FSRS [Rating].
enum ReviewGrade {
  again(Rating.again),
  hard(Rating.hard),
  good(Rating.good),
  easy(Rating.easy);

  const ReviewGrade(this.rating);
  final Rating rating;
}

const double _sm2InitialEase = 2.5;
const double _sm2MinEase = 1.3;

/// One card's review schedule: its id and FSRS memory state. `due` is the
/// review queue field.
@immutable
class CardSchedule {
  const CardSchedule({required this.cardId, required this.memory});

  /// A card never reviewed, due immediately.
  factory CardSchedule.newCard(String cardId, DateTime now) =>
      CardSchedule(cardId: cardId, memory: FsrsCard.fresh(now));

  /// Lazy migration of a card scheduled by SM-2 (before FSRS). A card
  /// never reviewed (no repetitions, no interval) is new; any other keeps
  /// what it learned and is never reset to new:
  /// - stability = the SM-2 interval (at 90% retention FSRS's interval
  ///   equals stability), at least 1 day;
  /// - difficulty from ease: 2.5 (the SM-2 start) is 5, each 0.25 of ease
  ///   is one point (lower ease is harder), within 1..10;
  /// - reps = repetitions; last review = due minus the interval;
  /// - repetitions 0 with an interval means the last answer was "again":
  ///   relearning, one lapse.
  factory CardSchedule.fromSm2({
    required String cardId,
    required double ease,
    required int intervalDays,
    required int repetitions,
    required DateTime due,
  }) {
    if (repetitions == 0 && intervalDays == 0) {
      return CardSchedule.newCard(cardId, due);
    }
    final failed = repetitions == 0;
    return CardSchedule(
      cardId: cardId,
      memory: FsrsCard(
        due: due,
        stability: (intervalDays < 1 ? 1 : intervalDays).toDouble(),
        difficulty: (5 + (_sm2InitialEase - ease) * 4).clamp(1, 10).toDouble(),
        reps: repetitions,
        lapses: failed ? 1 : 0,
        state: failed ? CardState.relearning : CardState.review,
        scheduledDays: intervalDays,
        lastReview: addCalendarDays(due, -intervalDays),
      ),
    );
  }

  final String cardId;
  final FsrsCard memory;

  DateTime get due => memory.due;

  /// SM-2 fields still written so that older app builds can read the card.
  double get legacyEase => memory.state == CardState.newCard
      ? _sm2InitialEase
      : (_sm2InitialEase + (5 - memory.difficulty) / 4).clamp(
          _sm2MinEase,
          double.infinity,
        );
  int get legacyIntervalDays => memory.scheduledDays;
  int get legacyRepetitions => memory.reps;

  @override
  bool operator ==(Object other) =>
      other is CardSchedule && other.cardId == cardId && other.memory == memory;

  @override
  int get hashCode => Object.hash(cardId, memory);

  @override
  String toString() => 'CardSchedule($cardId, $memory)';
}

/// Schedules [s] with FSRS after the learner answered [g] at [now].
CardSchedule review(CardSchedule s, ReviewGrade g, DateTime now) =>
    CardSchedule(cardId: s.cardId, memory: schedule(s.memory, g.rating, now));

/// Cards due by the end of [now]'s calendar day, most overdue first.
List<CardSchedule> dueToday(
  List<CardSchedule> all,
  DateTime now, {
  int limit = 20,
}) {
  final endOfDay = DateTime(now.year, now.month, now.day + 1);
  final due = all.where((c) => c.due.isBefore(endOfDay)).toList()
    ..sort((a, b) => a.due.compareTo(b.due));
  return due.take(limit).toList();
}
