import 'package:flutter_test/flutter_test.dart';
import 'package:viaggio/data/user_repository.dart';
import 'package:viaggio/domain/assessment/skill.dart';
import 'package:viaggio/domain/assessment/unit_exam.dart';

Map<Skill, double> scores(double l, double r, double s, double w) => {
  Skill.listening: l,
  Skill.reading: r,
  Skill.speaking: s,
  Skill.writing: w,
};

void main() {
  group('gradeUnitExam', () {
    test('0.8 in every skill passes', () {
      final r = gradeUnitExam(scores(.8, .8, .8, .8));
      expect(r.passed, isTrue);
      expect(r.weakTopics, isEmpty);
      expect(r.total, closeTo(.8, 1e-9));
    });

    test('total 0.75 but writing 0.4 fails', () {
      final r = gradeUnitExam(scores(.9, .9, .8, .4));
      expect(r.total, closeTo(.75, 1e-9));
      expect(r.passed, isFalse);
    });

    test('a total below 0.7 fails even with no weak skill', () {
      expect(gradeUnitExam(scores(.6, .6, .6, .6)).passed, isFalse);
    });

    test('failing: weak topics are the topics of skills under 0.5', () {
      final r = gradeUnitExam(
        scores(.9, .3, .8, .4),
        topicsBySkill: {
          Skill.listening: ['numbers'],
          Skill.reading: ['essere', 'articles'],
          Skill.writing: ['essere', 'greetings'],
        },
      );
      expect(r.passed, isFalse);
      expect(r.weakTopics, ['essere', 'articles', 'greetings']);
    });

    test('a missing skill counts as 0', () {
      final r = gradeUnitExam({Skill.listening: 1, Skill.reading: 1});
      expect(r.scores[Skill.speaking], 0);
      expect(r.passed, isFalse);
    });
  });

  group('questions', () {
    const q = [
      ExamQuestion(prompt: 'a', options: ['x', 'y'], answer: 1, topic: 't1'),
      ExamQuestion(prompt: 'b', options: ['x', 'y'], answer: 0, topic: 't2'),
    ];

    test('questionScore is the share answered right; unanswered is wrong', () {
      expect(questionScore(q, {0: 1, 1: 0}), 1.0);
      expect(questionScore(q, {0: 1}), .5);
      expect(questionScore(const [], const {}), 0);
    });

    test(
      'ExamQuestion.fromJson drops a question whose answer is no option',
      () {
        expect(
          ExamQuestion.fromJson({
            'prompt': 'p',
            'options': ['a', 'b'],
            'answer': 2,
            'topic': 't',
          }),
          isNull,
        );
        expect(
          ExamQuestion.fromJson({
            'prompt': 'p',
            'options': ['a', 'b'],
            'answer': 1,
            'topic': 't',
          })!.answer,
          1,
        );
      },
    );
  });

  group('UnitExam.fromJson', () {
    Map<String, dynamic> json() => <String, dynamic>{
      'id': 'exam-rome',
      'regionId': 'rome',
      'listening': <String, dynamic>{
        'storyTitle': 'Ciao, Roma!',
        'audioUrl': 'https://cdn/x.mp3',
        'questions': [
          {
            'prompt': 'Where?',
            'options': ['Roma', 'Milano'],
            'answer': 0,
            'topic': 'places',
          },
        ],
      },
      'reading': {
        'text': 'Sono Sara.',
        'questions': [
          {
            'prompt': 'Who?',
            'options': ['Sara', 'Luca'],
            'answer': 0,
            'topic': 'essere',
          },
        ],
      },
      'speaking': {
        'task': 'Order a coffee.',
        'phrases': ['Vorrei un caffè'],
      },
      'writingPrompt': 'Write about your day.',
    };

    test('parses a complete exam and its topics by skill', () {
      final e = UnitExam.fromJson(json())!;
      expect(e.regionId, 'rome');
      expect(e.listeningQuestions.single.topic, 'places');
      expect(e.speakingPhrases, ['Vorrei un caffè']);
      expect(e.topicsBySkill[Skill.reading], ['essere']);
      expect(e.topicsBySkill[Skill.speaking], ['Vorrei un caffè']);
      expect(e.topicsBySkill[Skill.writing], ['Write about your day.']);
    });

    test('an unapproved story or scenario (null) makes the exam not ready', () {
      expect(UnitExam.fromJson(json()..['listening'] = null), isNull);
      expect(UnitExam.fromJson(json()..['speaking'] = null), isNull);
      final noAudio = json();
      (noAudio['listening'] as Map)['audioUrl'] = null;
      expect(UnitExam.fromJson(noAudio), isNull);
    });
  });

  group('unitExamUnlocked', () {
    test('locked until every day of the unit is completed', () {
      final days = {
        for (var n = 1; n <= 6; n++)
          'rome-$n': DayProgress(completedAtLocal: DateTime(2026, 12, n)),
      };
      expect(unitExamUnlocked('rome', days), isFalse);
      days['rome-7'] = DayProgress(completedAtLocal: DateTime(2026, 12, 7));
      expect(unitExamUnlocked('rome', days), isTrue);
    });
  });
}
