import 'package:flutter_test/flutter_test.dart';
import 'package:viaggio/domain/progress/day_unlock_policy.dart';

DateTime d(int y, int m, int day, [int h = 0, int min = 0]) =>
    DateTime(y, m, day, h, min);

void main() {
  test('day 1 is always available', () {
    expect(
      dayAvailability(
        dayNumber: 1,
        completedAtLocal: {},
        startedDays: {},
        nowLocal: d(2027, 1, 1, 9),
      ),
      DayAvailability.available,
    );
  });

  test('day 2 is comingTomorrow when day 1 completed today', () {
    expect(
      dayAvailability(
        dayNumber: 2,
        completedAtLocal: {1: d(2027, 1, 1, 23, 58)},
        startedDays: {},
        nowLocal: d(2027, 1, 1, 23, 59),
      ),
      DayAvailability.comingTomorrow,
    );
  });

  test('day 2 is available after midnight', () {
    expect(
      dayAvailability(
        dayNumber: 2,
        completedAtLocal: {1: d(2027, 1, 1, 23, 58)},
        startedDays: {},
        nowLocal: d(2027, 1, 2, 0, 1),
      ),
      DayAvailability.available,
    );
  });

  test('day 3 is locked when day 2 is not completed', () {
    expect(
      dayAvailability(
        dayNumber: 3,
        completedAtLocal: {1: d(2027, 1, 1)},
        startedDays: {},
        nowLocal: d(2027, 1, 5),
      ),
      DayAvailability.locked,
    );
  });

  test('completed day reports completed', () {
    expect(
      dayAvailability(
        dayNumber: 1,
        completedAtLocal: {1: d(2027, 1, 1, 10)},
        startedDays: {1},
        nowLocal: d(2027, 1, 3),
      ),
      DayAvailability.completed,
    );
  });

  test('started but not completed available day is inProgress', () {
    expect(
      dayAvailability(
        dayNumber: 2,
        completedAtLocal: {1: d(2027, 1, 1)},
        startedDays: {2},
        nowLocal: d(2027, 1, 2, 8),
      ),
      DayAvailability.inProgress,
    );
  });

  test('started day that is not yet available is not inProgress', () {
    expect(
      dayAvailability(
        dayNumber: 2,
        completedAtLocal: {1: d(2027, 1, 1)},
        startedDays: {2},
        nowLocal: d(2027, 1, 1, 22),
      ),
      DayAvailability.comingTomorrow,
    );
  });

  test('dst transition does not unlock twice', () {
    final completed = {1: d(2027, 3, 28, 0, 30)};
    expect(
      dayAvailability(
        dayNumber: 2,
        completedAtLocal: completed,
        startedDays: {},
        nowLocal: d(2027, 3, 28, 23, 30),
      ),
      DayAvailability.comingTomorrow,
    );
    expect(
      dayAvailability(
        dayNumber: 2,
        completedAtLocal: completed,
        startedDays: {},
        nowLocal: d(2027, 3, 29, 0, 30),
      ),
      DayAvailability.available,
    );
  });

  test('a lesson is there to play when a day is open or half done', () {
    for (final a in [DayAvailability.available, DayAvailability.inProgress]) {
      expect(
        hasLessonToPlay({1: DayAvailability.completed, 2: a}),
        isTrue,
        reason: a.name,
      );
    }
    expect(
      hasLessonToPlay({
        1: DayAvailability.completed,
        2: DayAvailability.comingTomorrow,
        3: DayAvailability.locked,
      }),
      isFalse,
    );
  });
}
