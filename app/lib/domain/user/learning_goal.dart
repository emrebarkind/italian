/// Why the learner studies Italian (spec §6). Stored as [id] in `goal`.
enum LearningGoal {
  cultureArt('culture_art', 'Culture and art'),
  familyRoots('family_roots', 'Family and roots'),
  partnerFriends('partner_friends', 'Partner or friends'),
  schoolExam('school_exam', 'School or an exam'),
  work('work', 'Work'),
  personalGrowth('personal_growth', 'Personal growth');

  const LearningGoal(this.id, this.label);
  final String id;
  final String label;
}

const _legacyReasons = <String, LearningGoal>{
  'art': LearningGoal.cultureArt,
  'food': LearningGoal.cultureArt,
  'someone_special': LearningGoal.partnerFriends,
  'work': LearningGoal.work,
};

/// Reads the stored goal. Profiles saved before goals existed only have a
/// `reason`; it maps onto the closest goal, anything else is personal growth.
LearningGoal goalFromStored({String? goal, String? legacyReason}) {
  if (goal != null) {
    return LearningGoal.values.where((g) => g.id == goal).firstOrNull ??
        LearningGoal.personalGrowth;
  }
  return _legacyReasons[legacyReason] ?? LearningGoal.personalGrowth;
}
