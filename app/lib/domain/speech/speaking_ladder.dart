import 'package:meta/meta.dart';

import '../content/models.dart';

/// The Say step's speaking ladder, one pattern at a time: hear it, say it
/// along with the model, produce it from the English, then use it again.
enum LadderRung {
  /// The model plays; the Italian is hidden ("Show text" reveals it).
  listen,

  /// The model plays again and the learner speaks along (not scored).
  shadow,

  /// English cue, a short countdown, the learner speaks, then the reveal.
  anticipate,

  /// A variant cue from the content, or [anticipate] again with the text
  /// kept hidden.
  makeItYours,
}

@immutable
class LadderStep {
  const LadderStep(this.patternIndex, this.rung);
  final int patternIndex;
  final LadderRung rung;

  @override
  bool operator ==(Object other) =>
      other is LadderStep &&
      other.patternIndex == patternIndex &&
      other.rung == rung;

  @override
  int get hashCode => Object.hash(patternIndex, rung);

  @override
  String toString() => 'LadderStep($patternIndex, ${rung.name})';
}

/// Every step for [patternCount] patterns, in order.
List<LadderStep> ladderSteps(int patternCount) => [
  for (var i = 0; i < patternCount; i++)
    for (final rung in LadderRung.values) LadderStep(i, rung),
];

/// Thinking time before the learner speaks in the anticipate rungs.
const anticipateCountdown = Duration(milliseconds: 2500);

/// What "Make it yours" asks for: the pattern's variant, or the pattern
/// itself with its Italian kept hidden after the answer (audio only).
({LessonPattern target, bool textHidden}) makeItYours(LessonPattern p) =>
    p.variant == null
    ? (target: p, textHidden: true)
    : (target: p.variant!, textHidden: false);

/// What Gatto says after a spoken answer. Never a pronunciation score.
String speakingFeedback({required bool matched}) =>
    matched ? 'Got it' : 'Close! Listen once more.';

/// Counts scored spoken answers (transcribed and checked) for speaking
/// evidence. Self-reported and typed answers are not counted.
class SpeakingTally {
  int scored = 0;
  int matched = 0;

  void add({required bool matched}) {
    scored++;
    if (matched) this.matched++;
  }

  /// Share of scored answers that matched, or null when none was scored.
  double? get score => scored == 0 ? null : matched / scored;
}
