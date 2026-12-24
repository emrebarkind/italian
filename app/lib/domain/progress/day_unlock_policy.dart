import '../time/local_date.dart';

enum DayAvailability {
  locked,
  available,
  inProgress,
  completed,
  comingTomorrow,
}

bool _isBefore(DateTime a, DateTime b) => dateOnly(a).isBefore(dateOnly(b));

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

/// Whether any of [days] has a lesson that can be played now.
bool hasLessonToPlay(Map<int, DayAvailability> days) => days.values.any(
  (a) => a == DayAvailability.available || a == DayAvailability.inProgress,
);
