import 'package:meta/meta.dart';

import '../../data/user_repository.dart' show DayProgress;
import 'skill.dart';

/// Pass marks (plan, Part 5): at least 70% overall and no skill under 50%.
const double examPassTotal = 0.7;
const double examPassSkill = 0.5;

/// Days in a unit (same as `daysPerRegion` on the course map).
const int daysPerUnit = 7;

/// A graded exam: each skill's score (0..1), whether it passed and, when it
/// did not, the topics of the weak skills to review.
@immutable
class ExamResult {
  const ExamResult({
    required this.scores,
    required this.passed,
    this.weakTopics = const [],
    this.takenAt,
  });

  final Map<Skill, double> scores;
  final bool passed;
  final List<String> weakTopics;

  /// When the kept attempt was taken (UTC), once stored.
  final DateTime? takenAt;

  /// The mean of the four skills.
  double get total =>
      Skill.values.map((s) => scores[s] ?? 0).reduce((a, b) => a + b) /
      Skill.values.length;
}

/// Grades an exam: passes with a mean of at least [passTotal] and no skill
/// under [passSkill]. A missing skill scores 0. When it fails, the topics of
/// every skill under [passSkill] (in skill order, without repeats) are the
/// weak topics.
ExamResult gradeUnitExam(
  Map<Skill, double> scores, {
  double passTotal = examPassTotal,
  double passSkill = examPassSkill,
  Map<Skill, List<String>> topicsBySkill = const {},
}) {
  final all = {for (final s in Skill.values) s: scores[s] ?? 0.0};
  final total = all.values.reduce((a, b) => a + b) / all.length;
  final weak = [
    for (final s in Skill.values)
      if (all[s]! < passSkill) s,
  ];
  final passed = total >= passTotal - 1e-9 && weak.isEmpty;
  final topics = <String>[];
  if (!passed) {
    for (final s in weak) {
      for (final t in topicsBySkill[s] ?? const <String>[]) {
        if (!topics.contains(t)) topics.add(t);
      }
    }
  }
  return ExamResult(scores: all, passed: passed, weakTopics: topics);
}

/// A multiple-choice exam question.
@immutable
class ExamQuestion {
  const ExamQuestion({
    required this.prompt,
    required this.options,
    required this.answer,
    required this.topic,
  });

  final String prompt;
  final List<String> options;
  final int answer;
  final String topic;

  /// Null when the question is unusable (no prompt, or no such answer).
  static ExamQuestion? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final prompt = raw['prompt'];
    final options = [
      for (final o in (raw['options'] as List?) ?? const [])
        if (o is String && o.trim().isNotEmpty) o.trim(),
    ];
    final answer = raw['answer'];
    if (prompt is! String || prompt.trim().isEmpty) return null;
    if (answer is! num || answer < 0 || answer >= options.length) return null;
    return ExamQuestion(
      prompt: prompt.trim(),
      options: options,
      answer: answer.toInt(),
      topic: (raw['topic'] as String?)?.trim() ?? '',
    );
  }
}

List<ExamQuestion> _questions(Object? raw) => [
  for (final q in (raw as List?) ?? const []) ?ExamQuestion.fromJson(q),
];

/// Share of [questions] answered right; [answers] maps a question index to
/// the chosen option.
double questionScore(List<ExamQuestion> questions, Map<int, int> answers) {
  if (questions.isEmpty) return 0;
  var right = 0;
  for (final (i, q) in questions.indexed) {
    if (answers[i] == q.answer) right++;
  }
  return right / questions.length;
}

/// An approved unit exam as the app shows it.
@immutable
class UnitExam {
  const UnitExam({
    required this.id,
    required this.regionId,
    required this.storyTitle,
    required this.audioUrl,
    required this.listeningQuestions,
    required this.readingText,
    required this.readingQuestions,
    required this.speakingTask,
    required this.speakingPhrases,
    required this.writingPrompt,
  });

  final String id;
  final String regionId;
  final String storyTitle;
  final String audioUrl;
  final List<ExamQuestion> listeningQuestions;
  final String readingText;
  final List<ExamQuestion> readingQuestions;
  final String speakingTask;

  /// What the learner should manage to say (the scenario's target phrases).
  final List<String> speakingPhrases;
  final String writingPrompt;

  /// The topics each skill covers, for the review pack.
  Map<Skill, List<String>> get topicsBySkill => {
    Skill.listening: [for (final q in listeningQuestions) q.topic],
    Skill.reading: [for (final q in readingQuestions) q.topic],
    Skill.speaking: speakingPhrases,
    Skill.writing: [writingPrompt],
  };

  /// Null when a part is missing (for example its story or scenario is not
  /// approved, or the story has no narration): the exam is not ready.
  static UnitExam? fromJson(Map<String, dynamic> m) {
    final listening = m['listening'];
    final reading = m['reading'];
    final speaking = m['speaking'];
    final writingPrompt = m['writingPrompt'];
    if (listening is! Map || reading is! Map || speaking is! Map) return null;
    final audioUrl = listening['audioUrl'];
    final text = reading['text'];
    final task = speaking['task'];
    if (audioUrl is! String || text is! String || task is! String) return null;
    if (writingPrompt is! String || writingPrompt.trim().isEmpty) return null;
    final lq = _questions(listening['questions']);
    final rq = _questions(reading['questions']);
    if (lq.isEmpty || rq.isEmpty) return null;
    return UnitExam(
      id: m['id'] as String? ?? '',
      regionId: m['regionId'] as String? ?? '',
      storyTitle: listening['storyTitle'] as String? ?? '',
      audioUrl: audioUrl,
      listeningQuestions: lq,
      readingText: text,
      readingQuestions: rq,
      speakingTask: task,
      speakingPhrases: [
        for (final p in (speaking['phrases'] as List?) ?? const [])
          if (p is String && p.trim().isNotEmpty) p.trim(),
      ],
      writingPrompt: writingPrompt.trim(),
    );
  }
}

/// The exam opens once every day of the unit is completed.
bool unitExamUnlocked(String unitId, Map<String, DayProgress> days) => [
  for (var n = 1; n <= daysPerUnit; n++) days['$unitId-$n']?.completedAtLocal,
].every((d) => d != null);
