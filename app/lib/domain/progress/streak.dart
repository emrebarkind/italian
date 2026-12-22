import 'package:flutter/foundation.dart';

const int _maxFreezes = 2;
const int _initialFreezes = 1;
const int _freezeEveryDays = 7;

DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

/// Whole calendar days from [a] to [b], DST-safe (computed in UTC).
int _daysBetween(DateTime a, DateTime b) =>
    DateTime.utc(b.year, b.month, b.day)
        .difference(DateTime.utc(a.year, a.month, a.day))
        .inDays;

@immutable
class StreakState {
  const StreakState({
    required this.current,
    required this.longest,
    required this.freezes,
    this.lastActiveDate,
  });

  const StreakState.initial()
      : current = 0,
        longest = 0,
        freezes = _initialFreezes,
        lastActiveDate = null;

  final int current;
  final int longest;
  final int freezes;

  /// Local calendar date of the last activity (time stripped).
  final DateTime? lastActiveDate;

  @override
  bool operator ==(Object other) =>
      other is StreakState &&
      other.current == current &&
      other.longest == longest &&
      other.freezes == freezes &&
      other.lastActiveDate == lastActiveDate;

  @override
  int get hashCode => Object.hash(current, longest, freezes, lastActiveDate);

  @override
  String toString() => 'StreakState(current: $current, longest: $longest, '
      'freezes: $freezes, lastActiveDate: $lastActiveDate)';
}

/// Run on app open: covers a single missed day with one freeze, otherwise
/// resets the streak to 0.
StreakState reconcile(StreakState s, DateTime todayLocal) {
  final last = s.lastActiveDate;
  if (last == null || s.current == 0) return s;
  final today = _dateOnly(todayLocal);
  final gap = _daysBetween(last, today);
  if (gap <= 1) return s;
  if (gap == 2 && s.freezes > 0) {
    return StreakState(
      current: s.current,
      longest: s.longest,
      freezes: s.freezes - 1,
      lastActiveDate: DateTime(today.year, today.month, today.day - 1),
    );
  }
  return StreakState(
    current: 0,
    longest: s.longest,
    freezes: s.freezes,
    lastActiveDate: s.lastActiveDate,
  );
}

/// Records a finished daily flow (or review session). Multiple calls on the
/// same calendar date count once.
StreakState recordActivity(StreakState s, DateTime localDate) {
  final date = _dateOnly(localDate);
  final base = reconcile(s, date);
  final last = base.lastActiveDate;
  if (last != null && _daysBetween(last, date) == 0 && base.current > 0) {
    return base;
  }
  final current = base.current + 1;
  final earnedFreeze = current % _freezeEveryDays == 0;
  return StreakState(
    current: current,
    longest: current > base.longest ? current : base.longest,
    freezes: earnedFreeze
        ? (base.freezes + 1).clamp(0, _maxFreezes)
        : base.freezes,
    lastActiveDate: date,
  );
}
