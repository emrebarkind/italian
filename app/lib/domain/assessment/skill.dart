import 'package:meta/meta.dart';

/// The four skills Gatto measures (spec §4).
enum Skill {
  listening,
  reading,
  speaking,
  writing;

  /// 'Listening', 'Reading', ...
  String get label => '${name[0].toUpperCase()}${name.substring(1)}';

  /// The skill stored as [name], or null if unknown.
  static Skill? fromName(Object? name) {
    for (final s in values) {
      if (s.name == name) return s;
    }
    return null;
  }
}

/// One measurement of a skill, 0..1, from one [source] (e.g. `story:rome-1`,
/// `game:rome-1`, `chat:<sessionId>`, `writing:2026-12-24`, `exam:rome`).
@immutable
class SkillEvidence {
  SkillEvidence({
    required this.skill,
    required double score,
    required this.at,
    required this.source,
  }) : score = score.isNaN ? 0 : score.clamp(0.0, 1.0).toDouble();

  final Skill skill;
  final double score;
  final DateTime at;
  final String source;
}

/// The average of each skill's latest [window] pieces of evidence; null for
/// a skill with none.
Map<Skill, double?> skillLevels(List<SkillEvidence> all, {int window = 20}) {
  final sorted = [...all]..sort((a, b) => b.at.compareTo(a.at));
  return {
    for (final s in Skill.values)
      s: () {
        final latest = sorted
            .where((e) => e.skill == s)
            .take(window)
            .map((e) => e.score)
            .toList();
        if (latest.isEmpty) return null;
        return latest.reduce((a, b) => a + b) / latest.length;
      }(),
  };
}

/// The measured skill with the lowest level; ties go to enum order. Null when
/// nothing is measured.
Skill? weakestSkill(Map<Skill, double?> levels) {
  Skill? weakest;
  for (final s in Skill.values) {
    final v = levels[s];
    if (v == null) continue;
    if (weakest == null || v < levels[weakest]!) weakest = s;
  }
  return weakest;
}
