import 'package:flutter_test/flutter_test.dart';
import 'package:viaggio/domain/assessment/skill.dart';

SkillEvidence ev(Skill s, double score, int minute) => SkillEvidence(
  skill: s,
  score: score,
  at: DateTime.utc(2026, 12, 24, 0, minute),
  source: 'test:$minute',
);

void main() {
  test('the window keeps only the latest 20 of each skill', () {
    final all = [
      // 10 old zeros, then 20 newer ones: the zeros fall out of the window.
      for (var i = 0; i < 10; i++) ev(Skill.reading, 0, i),
      for (var i = 10; i < 30; i++) ev(Skill.reading, 1, i),
    ]..shuffle();
    expect(skillLevels(all)[Skill.reading], 1.0);
    expect(skillLevels(all, window: 30)[Skill.reading], closeTo(20 / 30, 1e-9));
  });

  test('a skill without evidence is null', () {
    final levels = skillLevels([ev(Skill.speaking, .5, 1)]);
    expect(levels.keys, Skill.values);
    expect(levels[Skill.speaking], .5);
    expect(levels[Skill.listening], isNull);
    expect(levels[Skill.writing], isNull);
  });

  test('weakestSkill skips nulls; ties go to enum order', () {
    expect(
      weakestSkill({
        Skill.listening: null,
        Skill.reading: .8,
        Skill.speaking: .4,
        Skill.writing: null,
      }),
      Skill.speaking,
    );
    expect(
      weakestSkill({
        Skill.listening: .4,
        Skill.reading: .4,
        Skill.speaking: null,
        Skill.writing: .9,
      }),
      Skill.listening,
    );
    expect(weakestSkill({for (final s in Skill.values) s: null}), isNull);
  });

  test('labels are English', () {
    expect(Skill.values.map((s) => s.label), [
      'Listening',
      'Reading',
      'Speaking',
      'Writing',
    ]);
  });

  test('scores are clamped to 0..1', () {
    expect(ev(Skill.reading, 1.4, 0).score, 1.0);
    expect(ev(Skill.reading, -1, 0).score, 0.0);
  });
}
