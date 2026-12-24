/// Learner lines that make a conversation a real one. A line counts once the
/// server accepted it, spoken or typed.
const minLearnerTurns = 3;

/// Whether a scene that just ended counts as played: the Director ended it,
/// or the learner spoke enough before it stopped. A time-up, a dropped
/// connection and the learner leaving are all not [endedByDirector].
bool sceneCountsAsPlayed({
  required bool endedByDirector,
  required int learnerTurns,
}) => endedByDirector || learnerTurns >= minLearnerTurns;

/// Whether a conversation (a scene or a talk with Gatto) keeps the streak.
/// Lessons drive the streak; talking does only when there is no
/// [lessonToPlay].
bool conversationKeepsStreak({
  required int learnerTurns,
  required bool lessonToPlay,
}) => learnerTurns >= minLearnerTurns && !lessonToPlay;
