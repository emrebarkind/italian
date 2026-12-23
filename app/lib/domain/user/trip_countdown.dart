import '../time/local_date.dart';

/// Display names of the trip cities a learner can pick, by id.
const tripCityNames = <String, String>{
  'rome': 'Rome',
  'florence': 'Florence',
  'venice': 'Venice',
  'amalfi': 'Amalfi Coast',
};

/// Whole calendar days from [todayLocal] to [tripDate]: null when the trip
/// is not booked, 0 on the trip day, negative after it. Counted on calendar
/// dates, so the time of day and DST changes never shift the result.
int? daysUntilTrip(DateTime? tripDate, DateTime todayLocal) {
  if (tripDate == null) return null;
  final from = dateOnly(todayLocal);
  final to = dateOnly(tripDate);
  return DateTime.utc(
    to.year,
    to.month,
    to.day,
  ).difference(DateTime.utc(from.year, from.month, from.day)).inDays;
}

/// "Rome", "Rome & Florence", "Rome, Florence & Venice"; "Italy" when empty.
String tripCitiesLabel(List<String> cityIds) {
  final names = [for (final id in cityIds) tripCityNames[id] ?? id];
  if (names.isEmpty) return 'Italy';
  if (names.length == 1) return names.single;
  return '${names.sublist(0, names.length - 1).join(', ')} & ${names.last}';
}

/// The line Gatto says on the personalised plan screen. A dated trip gets a
/// mission every other day and a roleplay every fourth day; an unbooked trip
/// (or one that has already started) gets a starter plan.
String planHeadline({required List<String> cities, required int? daysUntil}) {
  final where = tripCitiesLabel(cities);
  if (daysUntil == null || daysUntil <= 0) {
    return 'Your $where starter plan is ready.';
  }
  final missions = (daysUntil / 2).ceil();
  final roleplays = (daysUntil / 4).ceil();
  return 'Your $daysUntil-day $where plan is ready: '
      '${_count(missions, 'mission')}, ${_count(roleplays, 'roleplay')}.';
}

String _count(int n, String noun) => '$n $noun${n == 1 ? '' : 's'}';
