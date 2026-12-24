import '../../data/user_repository.dart' show StoredCard;
import '../assessment/skill.dart';
import '../user/user_profile.dart';

/// Where cards that train each skill come from.
const Map<Skill, Set<CardSource>> sourcesForSkill = {
  Skill.speaking: {CardSource.chat},
  Skill.writing: {CardSource.writing},
  Skill.reading: {CardSource.story, CardSource.game},
  Skill.listening: {CardSource.story, CardSource.game},
};

/// Adaptive review order (spec §4): cards with more mistakes first, then
/// cards from the sources of the [weakest] skill, then the original [due]
/// order. Stable.
List<StoredCard> prioritizeDue(
  List<StoredCard> due, {
  required Skill? weakest,
  required Map<String, int> errorCounts,
}) {
  final weakSources = weakest == null
      ? const <CardSource>{}
      : sourcesForSkill[weakest]!;
  final indexed = [for (final (i, c) in due.indexed) (i, c)];
  int errors(StoredCard c) => errorCounts[c.schedule.cardId] ?? 0;
  int weak(StoredCard c) => weakSources.contains(c.source) ? 0 : 1;
  indexed.sort((a, b) {
    final byErrors = errors(b.$2).compareTo(errors(a.$2));
    if (byErrors != 0) return byErrors;
    final byWeak = weak(a.$2).compareTo(weak(b.$2));
    if (byWeak != 0) return byWeak;
    return a.$1.compareTo(b.$1);
  });
  return [for (final (_, c) in indexed) c];
}

/// How often the learner got each card wrong in chat or writing (the
/// server counts every correction on the card).
Map<String, int> errorCountsOf(List<StoredCard> cards) => {
  for (final c in cards)
    if (c.errors > 0) c.schedule.cardId: c.errors,
};
