import 'package:flutter_test/flutter_test.dart';
import 'package:viaggio/domain/progress/streak.dart';

DateTime day(int n) => DateTime(2027, 1, n);

void main() {
  test('first activity starts streak at 1', () {
    final s = recordActivity(StreakState.initial(), day(1));
    expect(s.current, 1);
    expect(s.longest, 1);
    expect(s.freezes, 1);
  });

  test('same day activity counts once', () {
    var s = recordActivity(StreakState.initial(), day(1));
    s = recordActivity(s, DateTime(2027, 1, 1, 18));
    expect(s.current, 1);
  });

  test('consecutive days extend streak', () {
    var s = recordActivity(StreakState.initial(), day(1));
    s = recordActivity(s, day(2));
    expect(s.current, 2);
    expect(s.longest, 2);
  });

  test('one missed day spends a freeze on reconcile', () {
    var s = recordActivity(StreakState.initial(), day(1));
    s = reconcile(s, day(3));
    expect(s.current, 1);
    expect(s.freezes, 0);
    // idempotent on the same day
    expect(reconcile(s, day(3)), s);
    // activity that day continues the streak
    expect(recordActivity(s, day(3)).current, 2);
  });

  test('missed day without freeze resets the streak', () {
    final s = reconcile(
      StreakState(current: 5, longest: 5, freezes: 0, lastActiveDate: day(1)),
      day(3),
    );
    expect(s.current, 0);
    expect(s.longest, 5);
  });

  test('two missed days reset even with freezes', () {
    final s = reconcile(
      StreakState(current: 5, longest: 5, freezes: 2, lastActiveDate: day(1)),
      day(4),
    );
    expect(s.current, 0);
  });

  test('reconcile leaves yesterday and today untouched', () {
    final s = StreakState(
      current: 3,
      longest: 3,
      freezes: 1,
      lastActiveDate: day(2),
    );
    expect(reconcile(s, day(2)), s);
    expect(reconcile(s, day(3)), s);
  });

  test('freeze is earned at 7 and capped at 2', () {
    var s = StreakState.initial();
    for (var i = 1; i <= 7; i++) {
      s = recordActivity(s, day(i));
    }
    expect(s.current, 7);
    expect(s.freezes, 2);
    for (var i = 8; i <= 14; i++) {
      s = recordActivity(s, day(i));
    }
    expect(s.current, 14);
    expect(s.freezes, 2);
  });

  test('activity after a reset restarts at 1 and keeps longest', () {
    var s = StreakState(
      current: 5,
      longest: 5,
      freezes: 0,
      lastActiveDate: day(1),
    );
    s = recordActivity(s, day(10));
    expect(s.current, 1);
    expect(s.longest, 5);
  });
}
