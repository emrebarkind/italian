import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:viaggio/domain/cards/fsrs.dart';

// Published FSRS-5 default weights, written out here so the test does not
// trust the implementation's own copy.
const _w = [
  0.40255, 1.18385, 3.173, 15.69105, 7.1949, 0.5345, 1.4604, 0.0046, //
  1.54575, 0.1192, 1.01925, 1.9395, 0.11, 0.29605, 2.2698, 0.2315, //
  2.9898, 0.51655, 0.6621,
];

// Reference formulas (FSRS-5), independent of lib/.
double _r(double t, double s) => math.pow(1 + 19 / 81 * t / s, -0.5) as double;
double _d0(int g) => (_w[4] - math.exp(_w[5] * (g - 1)) + 1).clamp(1, 10);
double _nextD(double d, int g) {
  final dp = d + -_w[6] * (g - 3) * (10 - d) / 9;
  return (_w[7] * _d0(4) + (1 - _w[7]) * dp).clamp(1, 10);
}

double _recallS(double d, double s, double r, int g) =>
    s *
    (1 +
        math.exp(_w[8]) *
            (11 - d) *
            math.pow(s, -_w[9]) *
            (math.exp((1 - r) * _w[10]) - 1) *
            (g == 2 ? _w[15] : 1) *
            (g == 4 ? _w[16] : 1));
double _forgetS(double d, double s, double r) => math.min(
  _w[11] *
      math.pow(d, -_w[12]) *
      (math.pow(s + 1, _w[13]) - 1) *
      math.exp((1 - r) * _w[14]),
  s / math.exp(_w[17] * _w[18]),
);

void main() {
  final t0 = DateTime.utc(2026, 3, 10, 9, 30);
  DateTime day(int n) => DateTime.utc(2026, 3, 10 + n, 9, 30);

  test('ships the published FSRS-5 default weights and retention 0.9', () {
    expect(fsrsDefaultWeights, _w);
    expect(fsrsDesiredRetention, 0.9);
  });

  test('retrievability: 0.9 after exactly S days, 1 at t = 0', () {
    expect(retrievability(0, 3.173), 1);
    expect(retrievability(6, 6), closeTo(0.9, 1e-12));
    expect(retrievability(3, 3.173), closeTo(0.9046982108893272, 1e-12));
  });

  test('ratings are 1..4 in order', () {
    expect([for (final r in Rating.values) r.value], [1, 2, 3, 4]);
  });

  group('first review of a new card', () {
    final fresh = FsrsCard.fresh(t0);

    test('starts new: no memory, no reviews, due now', () {
      expect(fresh.state, CardState.newCard);
      expect(fresh.stability, 0);
      expect(fresh.difficulty, 0);
      expect(fresh.reps, 0);
      expect(fresh.lapses, 0);
      expect(fresh.lastReview, isNull);
      expect(fresh.due, t0);
    });

    test('initial stability is w0..w3 and difficulty is D0(G)', () {
      for (final r in Rating.values) {
        final c = schedule(fresh, r, t0);
        expect(c.stability, closeTo(_w[r.value - 1], 1e-12), reason: '$r');
        expect(c.difficulty, closeTo(_d0(r.value), 1e-12), reason: '$r');
        expect(c.reps, 1);
        expect(c.lapses, 0);
        expect(c.lastReview, t0);
      }
      // Literal reference values (FSRS-5 defaults).
      expect(_d0(3), closeTo(5.282434422319005, 1e-12));
      expect(_d0(1), closeTo(7.1949, 1e-12));
    });

    test('Good is due in round(S0) = 3 days; Easy in 16', () {
      final good = schedule(fresh, Rating.good, t0);
      expect(good.scheduledDays, 3);
      expect(good.due, day(3));
      expect(good.state, CardState.review);
      expect(schedule(fresh, Rating.easy, t0).scheduledDays, 16);
    });

    test('Again is due tomorrow and keeps learning; Hard after it', () {
      final again = schedule(fresh, Rating.again, t0);
      expect(again.scheduledDays, 1);
      expect(again.state, CardState.learning);
      // Intervals are ordered Again < Hard < Good < Easy.
      expect(schedule(fresh, Rating.hard, t0).scheduledDays, 2);
    });
  });

  group('a review three days later (reference values)', () {
    final first = schedule(FsrsCard.fresh(t0), Rating.good, t0);
    final r = _r(3, _w[2]);

    test('stability and difficulty follow the FSRS-5 formulas', () {
      for (final g in [Rating.hard, Rating.good, Rating.easy]) {
        final c = schedule(first, g, day(3));
        expect(
          c.stability,
          closeTo(_recallS(_d0(3), _w[2], r, g.value), 1e-9),
          reason: '$g',
        );
        expect(c.difficulty, closeTo(_nextD(_d0(3), g.value), 1e-9));
        expect(c.reps, 2);
        expect(c.state, CardState.review);
      }
      // Literal values from the published formulas.
      final good = schedule(first, Rating.good, day(3));
      expect(good.stability, closeTo(10.73892584613159, 1e-9));
      expect(good.difficulty, closeTo(5.272967931287446, 1e-9));
      expect(good.scheduledDays, 11);
      expect(good.due, day(14));
      final easy = schedule(first, Rating.easy, day(3));
      expect(easy.stability, closeTo(25.79360509476422, 1e-9));
      expect(easy.scheduledDays, 26);
      final hard = schedule(first, Rating.hard, day(3));
      expect(hard.stability, closeTo(4.924511833379462, 1e-9));
      expect(hard.scheduledDays, 5);
    });

    test('a lapse: lapses + 1, forget stability, shorter interval', () {
      final good = schedule(first, Rating.good, day(3));
      final lapsed = schedule(good, Rating.again, day(14));
      expect(lapsed.lapses, 1);
      expect(lapsed.reps, 3);
      expect(lapsed.state, CardState.relearning);
      expect(
        lapsed.stability,
        closeTo(
          _forgetS(good.difficulty, good.stability, _r(11, good.stability)),
          1e-9,
        ),
      );
      expect(lapsed.stability, lessThan(good.stability));
      expect(lapsed.scheduledDays, lessThan(good.scheduledDays));
      expect(lapsed.stability, closeTo(2.185775232039225, 1e-9));
      expect(lapsed.scheduledDays, 2);
      expect(lapsed.difficulty, greaterThan(good.difficulty));
      // Relearned with Good, it is back in review.
      final back = schedule(lapsed, Rating.good, day(15));
      expect(back.state, CardState.review);
      expect(back.lapses, 1);
    });
  });

  test('a same-day review (t = 0) does not grow stability', () {
    final c = schedule(FsrsCard.fresh(t0), Rating.good, t0);
    final again = schedule(c, Rating.good, t0.add(const Duration(hours: 2)));
    expect(again.stability, closeTo(c.stability, 1e-12));
  });

  test('elapsed time counts calendar days, not 24-hour blocks', () {
    final c = schedule(
      FsrsCard.fresh(t0),
      Rating.good,
      DateTime.utc(2026, 3, 10, 20),
    );
    // Next morning, 12 hours later: one calendar day elapsed.
    final next = schedule(c, Rating.good, DateTime.utc(2026, 3, 11, 8));
    expect(
      next.stability,
      closeTo(_recallS(c.difficulty, c.stability, _r(1, c.stability), 3), 1e-9),
    );
  });

  test('due keeps the time of day across months (calendar arithmetic)', () {
    final now = DateTime(2026, 3, 31, 8);
    final c = schedule(FsrsCard.fresh(now), Rating.good, now);
    expect(c.due, DateTime(2026, 4, 3, 8));
  });

  test('difficulty stays within 1..10 under repeated Again / Easy', () {
    var c = FsrsCard.fresh(t0);
    for (var i = 0; i < 30; i++) {
      c = schedule(c, Rating.again, day(i));
      expect(c.difficulty, inInclusiveRange(1, 10));
    }
    for (var i = 0; i < 30; i++) {
      c = schedule(c, Rating.easy, c.due);
      expect(c.difficulty, inInclusiveRange(1, 10));
    }
    expect(c.scheduledDays, lessThanOrEqualTo(36500));
  });

  test('FsrsCard has value equality', () {
    expect(FsrsCard.fresh(t0), FsrsCard.fresh(t0));
    expect(FsrsCard.fresh(t0).hashCode, FsrsCard.fresh(t0).hashCode);
    expect(FsrsCard.fresh(t0), isNot(FsrsCard.fresh(day(1))));
  });
}
