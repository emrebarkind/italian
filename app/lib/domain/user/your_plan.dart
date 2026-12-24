import 'package:meta/meta.dart';

import '../curriculum/can_do.dart';
import '../curriculum/cefr.dart';
import '../curriculum/units.dart';

/// What onboarding promises: the starting level, the first unit, what the
/// learner will be able to do at the end of that level, and the daily time.
@immutable
class YourPlan {
  const YourPlan({
    required this.level,
    required this.firstUnit,
    required this.aheadOfContent,
    required this.canDo,
    required this.dailyMinutes,
  });

  final Cefr level;
  final UnitRef firstUnit;

  /// The learner's level is above every unit with content so far.
  final bool aheadOfContent;
  final List<String> canDo;
  final int dailyMinutes;
}

YourPlan buildYourPlan({
  required Cefr level,
  required int dailyMinutes,
  List<UnitRef> units = courseUnits,
}) {
  final start = firstUnitFor(level, units);
  return YourPlan(
    level: level,
    firstUnit: start.unit,
    aheadOfContent: start.aheadOfContent,
    canDo: canDoFor(level),
    dailyMinutes: dailyMinutes,
  );
}
