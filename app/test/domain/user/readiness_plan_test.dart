import 'package:flutter_test/flutter_test.dart';
import 'package:viaggio/domain/user/readiness_plan.dart';

void main() {
  test('the plan names the daily minutes', () {
    final p = buildReadinessPlan(dailyMinutes: 10);
    expect(p.headline, 'Your Italian plan · 10 min/day');
    expect(p.focus, 'Focus: everyday phrases you can use right away.');
    expect(
      buildReadinessPlan(dailyMinutes: 5).headline,
      'Your Italian plan · 5 min/day',
    );
  });
}
