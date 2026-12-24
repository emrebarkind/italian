import 'package:flutter_test/flutter_test.dart';
import 'package:viaggio/domain/curriculum/can_do.dart';
import 'package:viaggio/domain/curriculum/cefr.dart';
import 'package:viaggio/domain/user/your_plan.dart';

void main() {
  test('an A1 learner starts in Rome, ahead of the content', () {
    final p = buildYourPlan(level: Cefr.a1, dailyMinutes: 10);
    expect(p.level, Cefr.a1);
    expect(p.firstUnit.id, 'rome');
    expect(p.aheadOfContent, isTrue);
    expect(p.canDo, canDoFor(Cefr.a1));
    expect(p.dailyMinutes, 10);
  });

  test('an A0 learner starts in Rome, on level', () {
    final p = buildYourPlan(level: Cefr.a0, dailyMinutes: 5);
    expect(p.aheadOfContent, isFalse);
    expect(p.canDo, canDoFor(Cefr.a0));
  });
}
