import 'package:flutter_test/flutter_test.dart';
import 'package:viaggio/domain/curriculum/can_do.dart';
import 'package:viaggio/domain/curriculum/cefr.dart';

void main() {
  test('labels', () {
    expect(Cefr.values.map((c) => c.label), ['A0', 'A1', 'A2', 'B1', 'B2']);
  });

  test('A1 can-do goals come from the spec', () {
    expect(canDoFor(Cefr.a1), [
      'Introduce yourself and your family.',
      'Describe your daily habits.',
      'Ask and answer simple questions.',
    ]);
  });

  test('every level has at least three goals, none about travel', () {
    for (final level in Cefr.values) {
      final goals = canDoFor(level);
      expect(goals.length, greaterThanOrEqualTo(3), reason: level.label);
      for (final g in goals) {
        expect(
          g,
          isNot(matches(RegExp('trip|travel|ticket', caseSensitive: false))),
        );
      }
    }
  });

  test('B2 reuses the B1 goals', () {
    expect(canDoFor(Cefr.b2), canDoFor(Cefr.b1));
  });
}
