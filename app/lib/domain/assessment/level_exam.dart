import '../curriculum/cefr.dart';
import '../curriculum/units.dart';
import 'unit_exam.dart';

/// The id a level exam's result is stored under (`users/{uid}/exams`).
String levelExamId(Cefr level) => 'level-${level.name}';

/// The highest level whose exam is passed in [results], or null.
Cefr? highestPassedLevel(Map<String, ExamResult> results) => Cefr.values
    .where((l) => results[levelExamId(l)]?.passed ?? false)
    .lastOrNull;

/// The level exam opens once every unit of [level] has a passed exam. A
/// level without units never opens.
bool levelExamUnlocked(
  Cefr level,
  Map<String, ExamResult> unitResults,
  List<UnitRef> units,
) {
  final atLevel = units.where((u) => u.level == level).toList();
  return atLevel.isNotEmpty &&
      atLevel.every((u) => unitResults[u.id]?.passed ?? false);
}

/// The level exam, in the unit exam's shape, mixed from every unit exam of
/// the level: reading texts and questions, and speaking phrases, from all of
/// them; listening (one recording) and writing from the last unit.
UnitExam buildLevelExam(Cefr level, List<UnitExam> unitExams) {
  if (unitExams.isEmpty) {
    throw ArgumentError.value(unitExams, 'unitExams', 'is empty');
  }
  final last = unitExams.last;
  final id = levelExamId(level);
  return UnitExam(
    id: id,
    regionId: id,
    storyTitle: last.storyTitle,
    audioUrl: last.audioUrl,
    listeningQuestions: last.listeningQuestions,
    readingText: unitExams.map((e) => e.readingText).join('\n\n'),
    readingQuestions: [for (final e in unitExams) ...e.readingQuestions],
    speakingTask: unitExams.map((e) => e.speakingTask).join(' '),
    speakingPhrases: [
      for (final e in unitExams)
        for (final p in e.speakingPhrases) p,
    ],
    writingPrompt: last.writingPrompt,
  );
}
