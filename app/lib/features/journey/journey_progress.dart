import '../../data/user_repository.dart';
import '../../domain/progress/day_unlock_policy.dart';

/// Days per region in the MVP.
const int daysPerRegion = 7;

/// Progress documents are keyed `<regionId>-<number>`, e.g. `rome-1`.
String dayIdFor(String regionId, int number) => '$regionId-$number';

/// Splits `rome-1` into its region and day number; null when malformed.
({String regionId, int number})? parseDayId(String dayId) {
  final i = dayId.lastIndexOf('-');
  if (i <= 0) return null;
  final number = int.tryParse(dayId.substring(i + 1));
  if (number == null) return null;
  return (regionId: dayId.substring(0, i), number: number);
}

/// Availability of every day of [regionId], keyed by day number.
Map<int, DayAvailability> regionAvailability({
  required String regionId,
  required Map<String, DayProgress> progress,
  required DateTime now,
}) {
  final completed = <int, DateTime>{};
  final started = <int>{};
  for (var n = 1; n <= daysPerRegion; n++) {
    final p = progress[dayIdFor(regionId, n)];
    if (p == null) continue;
    final done = p.completedAtLocal;
    if (done != null) completed[n] = done;
    if (p.started || p.doneSteps.isNotEmpty) started.add(n);
  }
  return {
    for (var n = 1; n <= daysPerRegion; n++)
      n: dayAvailability(
        dayNumber: n,
        completedAtLocal: completed,
        startedDays: started,
        nowLocal: now,
      ),
  };
}
