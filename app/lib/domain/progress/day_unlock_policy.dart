enum DayAvailability {
  locked,
  available,
  inProgress,
  completed,
  comingTomorrow,
}

/// Calendar-day comparison key (local date, time stripped). DST-safe because
/// it never relies on Duration differences.
DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

bool _isBefore(DateTime a, DateTime b) => _dateOnly(a).isBefore(_dateOnly(b));

DayAvailability dayAvailability({
  required int dayNumber,
  required Map<int, DateTime> completedAtLocal,
  required Set<int> startedDays,
  required DateTime nowLocal,
}) {
  if (completedAtLocal.containsKey(dayNumber)) return DayAvailability.completed;

  final bool available;
  if (dayNumber <= 1) {
    available = true;
  } else {
    final previous = completedAtLocal[dayNumber - 1];
    if (previous == null) return DayAvailability.locked;
    if (!_isBefore(previous, nowLocal)) return DayAvailability.comingTomorrow;
    available = true;
  }

  if (available && startedDays.contains(dayNumber)) {
    return DayAvailability.inProgress;
  }
  return DayAvailability.available;
}
