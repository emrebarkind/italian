import 'package:meta/meta.dart';

/// Self-assessed recall quality, mapped to SM-2 quality 1, 3, 4, 5.
enum ReviewGrade {
  again(1),
  hard(3),
  good(4),
  easy(5);

  const ReviewGrade(this.quality);
  final int quality;
}

const double _initialEase = 2.5;
const double _minEase = 1.3;

@immutable
class CardSchedule {
  const CardSchedule({
    required this.cardId,
    required this.ease,
    required this.intervalDays,
    required this.repetitions,
    required this.due,
  });

  /// A card never reviewed: default ease, due immediately.
  factory CardSchedule.newCard(String cardId, DateTime now) => CardSchedule(
    cardId: cardId,
    ease: _initialEase,
    intervalDays: 0,
    repetitions: 0,
    due: now,
  );

  final String cardId;
  final double ease;
  final int intervalDays;
  final int repetitions;
  final DateTime due;

  @override
  bool operator ==(Object other) =>
      other is CardSchedule &&
      other.cardId == cardId &&
      other.ease == ease &&
      other.intervalDays == intervalDays &&
      other.repetitions == repetitions &&
      other.due == due;

  @override
  int get hashCode => Object.hash(cardId, ease, intervalDays, repetitions, due);

  @override
  String toString() =>
      'CardSchedule($cardId, ease: $ease, interval: $intervalDays, '
      'reps: $repetitions, due: $due)';
}

/// Classic SM-2. `again` resets the card; other grades (quality >= 3) count
/// as successful recall.
CardSchedule review(CardSchedule s, ReviewGrade g, DateTime now) {
  final double ease;
  final int repetitions;
  final int interval;

  if (g == ReviewGrade.again) {
    ease = _clampEase(s.ease - 0.2);
    repetitions = 0;
    interval = 1;
  } else {
    final miss = 5 - g.quality;
    ease = _clampEase(s.ease + (0.1 - miss * (0.08 + miss * 0.02)));
    repetitions = s.repetitions + 1;
    interval = switch (repetitions) {
      1 => 1,
      2 => 6,
      _ => (s.intervalDays * ease).round(),
    };
  }

  return CardSchedule(
    cardId: s.cardId,
    ease: ease,
    intervalDays: interval,
    repetitions: repetitions,
    // Calendar-day arithmetic (DST-safe), keeping now's time of day.
    due: DateTime(
      now.year,
      now.month,
      now.day + interval,
      now.hour,
      now.minute,
      now.second,
      now.millisecond,
      now.microsecond,
    ),
  );
}

double _clampEase(double e) => e < _minEase ? _minEase : e;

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
