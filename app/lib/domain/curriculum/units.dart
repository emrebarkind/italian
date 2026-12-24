import 'package:meta/meta.dart';

import 'cefr.dart';

/// One unit of the course: a themed block of lessons at one level.
@immutable
class UnitRef {
  const UnitRef(this.id, this.name, this.level);
  final String id;
  final String name;
  final Cefr level;
}

/// Units with approved content, in course order. Part 3 grows this list.
const courseUnits = <UnitRef>[UnitRef('rome', 'Rome', Cefr.a0)];

/// Where a learner at [level] starts: the first unit at that level, or the
/// last unit below it when the content does not reach the level yet
/// (`aheadOfContent`).
({UnitRef unit, bool aheadOfContent}) firstUnitFor(
  Cefr level,
  List<UnitRef> units,
) {
  if (units.isEmpty) throw ArgumentError.value(units, 'units', 'is empty');
  for (final u in units) {
    if (u.level == level) return (unit: u, aheadOfContent: false);
  }
  final lower = units.where((u) => u.level.index < level.index);
  return lower.isEmpty
      ? (unit: units.first, aheadOfContent: false)
      : (unit: lower.last, aheadOfContent: true);
}
