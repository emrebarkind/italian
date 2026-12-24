import 'package:flutter_test/flutter_test.dart';
import 'package:viaggio/domain/assessment/level_exam.dart';
import 'package:viaggio/domain/assessment/skill.dart';
import 'package:viaggio/domain/assessment/unit_exam.dart';
import 'package:viaggio/domain/curriculum/cefr.dart';
import 'package:viaggio/domain/curriculum/units.dart';

import '../../support/exam_fixture.dart';

ExamResult result({required bool passed}) => ExamResult(
  scores: {for (final s in Skill.values) s: passed ? .9 : .3},
  passed: passed,
);

void main() {
  const units = [
    UnitRef('rome', 'Rome', Cefr.a0),
    UnitRef('tuscany', 'Tuscany', Cefr.a1),
    UnitRef('milan', 'Milan', Cefr.a1),
  ];

  test('the highest passed level exam, whatever else is stored', () {
    expect(highestPassedLevel(const {}), isNull);
    expect(
      highestPassedLevel({
        'rome': result(passed: true),
        'level-a0': result(passed: false),
      }),
      isNull,
    );
    expect(
      highestPassedLevel({
        'level-a1': result(passed: true),
        'level-a0': result(passed: true),
        'level-a2': result(passed: false),
      }),
      Cefr.a1,
    );
  });

  test('locked while a unit of the level is not passed', () {
    expect(
      levelExamUnlocked(Cefr.a1, {'tuscany': result(passed: true)}, units),
      isFalse,
    );
    expect(
      levelExamUnlocked(Cefr.a1, {
        'tuscany': result(passed: true),
        'milan': result(passed: false),
      }, units),
      isFalse,
    );
  });

  test('open once every unit of the level is passed', () {
    expect(
      levelExamUnlocked(Cefr.a1, {
        'tuscany': result(passed: true),
        'milan': result(passed: true),
        'rome': result(passed: false),
      }, units),
      isTrue,
    );
    expect(
      levelExamUnlocked(Cefr.a0, {'rome': result(passed: true)}, units),
      isTrue,
    );
  });

  test('a level with no units never opens', () {
    expect(levelExamUnlocked(Cefr.b1, const {}, units), isFalse);
  });

  test('the level exam mixes every unit exam of the level', () {
    const other = UnitExam(
      id: 'exam-milan',
      regionId: 'milan',
      storyTitle: 'Milano',
      audioUrl: 'https://cdn/milan.mp3',
      listeningQuestions: [
        ExamQuestion(prompt: 'm1', options: ['a', 'b'], answer: 0, topic: 'm'),
      ],
      readingText: 'Milano è grande.',
      readingQuestions: [
        ExamQuestion(prompt: 'm2', options: ['a', 'b'], answer: 1, topic: 'm'),
      ],
      speakingTask: 'Ask for the station.',
      speakingPhrases: ['Dov è la stazione?'],
      writingPrompt: 'Write about Milan.',
    );
    final mixed = buildLevelExam(Cefr.a1, [exam, other]);
    expect(mixed.id, 'level-a1');
    expect(mixed.regionId, 'level-a1');
    // One recording: listening stays on the last unit's story.
    expect(mixed.audioUrl, 'https://cdn/milan.mp3');
    expect(mixed.listeningQuestions.single.prompt, 'm1');
    expect(mixed.readingText, contains('Mi chiamo Luca.'));
    expect(mixed.readingText, contains('Milano è grande.'));
    expect(mixed.readingQuestions.map((q) => q.prompt), contains('m2'));
    expect(mixed.speakingPhrases, contains('Dov è la stazione?'));
    expect(mixed.speakingPhrases, contains('Vorrei un caffè'));
  });

  test('levelExamId names the stored result', () {
    expect(levelExamId(Cefr.a0), 'level-a0');
  });
}
