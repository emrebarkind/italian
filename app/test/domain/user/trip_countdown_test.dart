import 'package:flutter_test/flutter_test.dart';
import 'package:viaggio/domain/user/trip_countdown.dart';

void main() {
  final today = DateTime(2026, 12, 23, 21, 30);

  group('daysUntilTrip', () {
    test('null when the trip is not booked', () {
      expect(daysUntilTrip(null, today), isNull);
    });

    test('0 on the trip day, whatever the time', () {
      expect(daysUntilTrip(DateTime(2026, 12, 23), today), 0);
    });

    test('counts calendar days to a future trip', () {
      expect(daysUntilTrip(DateTime(2027, 1, 16), today), 24);
    });

    test('counts calendar days across a DST change', () {
      expect(
        daysUntilTrip(DateTime(2027, 4, 1), DateTime(2027, 3, 20, 23, 59)),
        12,
      );
    });

    test('negative after the trip', () {
      expect(daysUntilTrip(DateTime(2026, 12, 20), today), -3);
    });
  });

  group('planHeadline', () {
    test('with a date: days, missions and roleplays', () {
      expect(
        planHeadline(cities: const ['rome'], daysUntil: 24),
        'Your 24-day Rome plan is ready: 12 missions, 6 roleplays.',
      );
    });

    test('singular counts for a one-day plan', () {
      expect(
        planHeadline(cities: const ['venice'], daysUntil: 1),
        'Your 1-day Venice plan is ready: 1 mission, 1 roleplay.',
      );
    });

    test('without a date: a starter plan', () {
      expect(
        planHeadline(cities: const ['rome'], daysUntil: null),
        'Your Rome starter plan is ready.',
      );
    });

    test('trip day or later: a starter plan', () {
      expect(
        planHeadline(cities: const ['rome'], daysUntil: 0),
        'Your Rome starter plan is ready.',
      );
      expect(
        planHeadline(cities: const ['rome'], daysUntil: -2),
        'Your Rome starter plan is ready.',
      );
    });

    test('names several cities', () {
      expect(
        planHeadline(cities: const ['rome', 'florence'], daysUntil: null),
        'Your Rome & Florence starter plan is ready.',
      );
      expect(
        planHeadline(
          cities: const ['rome', 'florence', 'amalfi'],
          daysUntil: null,
        ),
        'Your Rome, Florence & Amalfi Coast starter plan is ready.',
      );
    });

    test('no city picked falls back to Italy', () {
      expect(
        planHeadline(cities: const [], daysUntil: null),
        'Your Italy starter plan is ready.',
      );
    });
  });
}
