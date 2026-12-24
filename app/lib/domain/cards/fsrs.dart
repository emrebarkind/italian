import 'dart:math' as math;

import 'package:meta/meta.dart';

/// FSRS-5 (Free Spaced Repetition Scheduler) with the published default
/// weights, scheduling in whole days (no same-day learning steps: Keep is a
/// once-a-day review, so every answer is due on a later calendar day).
///
/// Formulas: https://github.com/open-spaced-repetition/fsrs4anki/wiki/The-Algorithm
/// (FSRS-5), as implemented by py-fsrs 5 and ts-fsrs 4.

/// The FSRS-5 default weights w0..w18.
const List<double> fsrsDefaultWeights = [
  0.40255, 1.18385, 3.173, 15.69105, 7.1949, 0.5345, 1.4604, 0.0046, //
  1.54575, 0.1192, 1.01925, 1.9395, 0.11, 0.29605, 2.2698, 0.2315, //
  2.9898, 0.51655, 0.6621,
];

/// The target probability of recall when a card comes due.
const double fsrsDesiredRetention = 0.9;

const double _decay = -0.5;
const double _factor = 19 / 81; // 0.9^(1 / decay) - 1
const int _maxInterval = 36500;

/// The learner's answer, FSRS rating 1..4.
enum Rating {
  again(1),
  hard(2),
  good(3),
  easy(4);

  const Rating(this.value);
  final int value;
}

/// Where a card is in its life. Stored by [name].
enum CardState { newCard, learning, review, relearning }

/// One card's FSRS memory state and schedule.
@immutable
class FsrsCard {
  const FsrsCard({
    required this.due,
    this.stability = 0,
    this.difficulty = 0,
    this.reps = 0,
    this.lapses = 0,
    this.state = CardState.newCard,
    this.scheduledDays = 0,
    this.lastReview,
  });

  /// Never reviewed, due at [now].
  factory FsrsCard.fresh(DateTime now) => FsrsCard(due: now);

  /// Days until recall probability falls to 90% (0 for a new card).
  final double stability;

  /// 1 (easy) .. 10 (hard); 0 for a new card.
  final double difficulty;

  /// Reviews so far, and how many of them were a lapse (Again in review).
  final int reps;
  final int lapses;
  final CardState state;

  /// Days from [lastReview] to [due].
  final int scheduledDays;
  final DateTime due;
  final DateTime? lastReview;

  @override
  bool operator ==(Object other) =>
      other is FsrsCard &&
      other.stability == stability &&
      other.difficulty == difficulty &&
      other.reps == reps &&
      other.lapses == lapses &&
      other.state == state &&
      other.scheduledDays == scheduledDays &&
      other.due == due &&
      other.lastReview == lastReview;

  @override
  int get hashCode => Object.hash(
    stability,
    difficulty,
    reps,
    lapses,
    state,
    scheduledDays,
    due,
    lastReview,
  );

  @override
  String toString() =>
      'FsrsCard(${state.name}, S: $stability, D: $difficulty, reps: $reps, '
      'lapses: $lapses, ivl: $scheduledDays, due: $due, last: $lastReview)';
}

/// Probability of recall [elapsedDays] after a review, at [stability].
double retrievability(num elapsedDays, double stability) =>
    math.pow(1 + _factor * elapsedDays / stability, _decay).toDouble();

/// Schedules [card] after the learner answered [rating] at [now].
FsrsCard schedule(
  FsrsCard card,
  Rating rating,
  DateTime now, {
  List<double> w = fsrsDefaultWeights,
}) {
  final Map<Rating, ({double s, double d})> next;
  if (card.state == CardState.newCard) {
    next = {
      for (final g in Rating.values)
        g: (s: math.max(w[g.value - 1], 0.1), d: _initDifficulty(w, g)),
    };
  } else {
    final elapsed = _calendarDays(card.lastReview ?? card.due, now);
    final r = retrievability(elapsed, card.stability);
    final s = card.stability;
    final d = card.difficulty;
    next = {
      for (final g in Rating.values)
        g: (
          s: g == Rating.again
              ? _forgetStability(w, d, s, r)
              : _recallStability(w, d, s, r, g),
          d: _nextDifficulty(w, d, g),
        ),
    };
  }

  // Intervals, kept in order Again < Hard < Good < Easy.
  var again = _interval(next[Rating.again]!.s);
  var hard = _interval(next[Rating.hard]!.s);
  var good = _interval(next[Rating.good]!.s);
  var easy = _interval(next[Rating.easy]!.s);
  again = math.min(again, hard);
  hard = math.max(hard, again + 1);
  good = math.max(good, hard + 1);
  easy = math.max(easy, good + 1);
  final days = math.min(_maxInterval, switch (rating) {
    Rating.again => again,
    Rating.hard => hard,
    Rating.good => good,
    Rating.easy => easy,
  });

  // A lapse is forgetting a card in review (as Anki counts it).
  final lapse = rating == Rating.again && card.state == CardState.review;
  final state = rating != Rating.again
      ? CardState.review
      : card.state == CardState.newCard || card.state == CardState.learning
      ? CardState.learning
      : CardState.relearning;

  return FsrsCard(
    stability: next[rating]!.s,
    difficulty: next[rating]!.d,
    reps: card.reps + 1,
    lapses: card.lapses + (lapse ? 1 : 0),
    state: state,
    scheduledDays: days,
    lastReview: now,
    due: addCalendarDays(now, days),
  );
}

double _clampD(double d) => d.clamp(1, 10).toDouble();

/// D0(G) = w4 - e^(w5 * (G - 1)) + 1.
double _initDifficulty(List<double> w, Rating g) =>
    _clampD(w[4] - math.exp(w[5] * (g.value - 1)) + 1);

/// Linear damping toward 10, then mean reversion to D0(Easy).
double _nextDifficulty(List<double> w, double d, Rating g) {
  final delta = -w[6] * (g.value - 3);
  final damped = d + delta * (10 - d) / 9;
  return _clampD(w[7] * _initDifficulty(w, Rating.easy) + (1 - w[7]) * damped);
}

double _recallStability(
  List<double> w,
  double d,
  double s,
  double r,
  Rating g,
) {
  final hardPenalty = g == Rating.hard ? w[15] : 1.0;
  final easyBonus = g == Rating.easy ? w[16] : 1.0;
  return s *
      (1 +
          math.exp(w[8]) *
              (11 - d) *
              math.pow(s, -w[9]) *
              (math.exp((1 - r) * w[10]) - 1) *
              hardPenalty *
              easyBonus);
}

/// Post-lapse stability, never above S / e^(w17 * w18).
double _forgetStability(List<double> w, double d, double s, double r) =>
    math.min(
      w[11] *
          math.pow(d, -w[12]) *
          (math.pow(s + 1, w[13]) - 1) *
          math.exp((1 - r) * w[14]),
      s / math.exp(w[17] * w[18]),
    );

/// I = S / F * (R^(1 / decay) - 1), in whole days, 1 .. 36500.
int _interval(double s) {
  final i = s / _factor * (math.pow(fsrsDesiredRetention, 1 / _decay) - 1);
  return i.round().clamp(1, _maxInterval);
}

/// Whole calendar days from [from] to [to], in [to]'s time zone.
int _calendarDays(DateTime from, DateTime to) {
  final f = to.isUtc ? from.toUtc() : from.toLocal();
  final days = DateTime.utc(
    to.year,
    to.month,
    to.day,
  ).difference(DateTime.utc(f.year, f.month, f.day)).inDays;
  return days < 0 ? 0 : days;
}

/// [d] plus [days] calendar days (DST-safe), keeping its time of day and
/// whether it is UTC.
DateTime addCalendarDays(DateTime d, int days) =>
    (d.isUtc ? DateTime.utc : DateTime.new)(
      d.year,
      d.month,
      d.day + days,
      d.hour,
      d.minute,
      d.second,
      d.millisecond,
      d.microsecond,
    );
