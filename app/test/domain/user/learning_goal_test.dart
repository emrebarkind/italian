import 'package:flutter_test/flutter_test.dart';
import 'package:viaggio/domain/user/learning_goal.dart';

void main() {
  test('ids and labels', () {
    expect(LearningGoal.values.map((g) => g.id), [
      'culture_art',
      'family_roots',
      'partner_friends',
      'school_exam',
      'work',
      'personal_growth',
    ]);
    expect(LearningGoal.values.map((g) => g.label), [
      'Culture and art',
      'Family and roots',
      'Partner or friends',
      'School or an exam',
      'Work',
      'Personal growth',
    ]);
    for (final g in LearningGoal.values) {
      expect(
        g.label,
        isNot(matches(RegExp('travel|trip', caseSensitive: false))),
      );
    }
  });

  test('legacy reasons map to goals', () {
    const map = {
      'art': LearningGoal.cultureArt,
      'food': LearningGoal.cultureArt,
      'someone_special': LearningGoal.partnerFriends,
      'work': LearningGoal.work,
      'travel': LearningGoal.personalGrowth,
      'moving': LearningGoal.personalGrowth,
      'other': LearningGoal.personalGrowth,
    };
    map.forEach((reason, goal) {
      expect(goalFromStored(legacyReason: reason), goal, reason: reason);
    });
    expect(goalFromStored(), LearningGoal.personalGrowth);
  });

  test('a stored goal wins over the legacy reason', () {
    expect(
      goalFromStored(goal: 'work', legacyReason: 'art'),
      LearningGoal.work,
    );
    expect(
      goalFromStored(goal: 'nonsense', legacyReason: 'art'),
      LearningGoal.personalGrowth,
    );
  });
}
