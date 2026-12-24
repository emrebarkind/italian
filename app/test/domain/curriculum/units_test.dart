import 'package:flutter_test/flutter_test.dart';
import 'package:viaggio/domain/curriculum/cefr.dart';
import 'package:viaggio/domain/curriculum/units.dart';

void main() {
  test('an A0 learner starts at the first A0 unit', () {
    final r = firstUnitFor(Cefr.a0, courseUnits);
    expect(r.unit.id, 'rome');
    expect(r.aheadOfContent, isFalse);
  });

  test('a level above the content starts at the last lower unit', () {
    final r = firstUnitFor(Cefr.b1, courseUnits);
    expect(r.unit.id, 'rome');
    expect(r.aheadOfContent, isTrue);
  });

  test('an exact match wins over lower units', () {
    const units = [
      UnitRef('rome', 'Rome', Cefr.a0),
      UnitRef('florence', 'Florence', Cefr.a1),
      UnitRef('naples', 'Naples', Cefr.a1),
    ];
    final r = firstUnitFor(Cefr.a1, units);
    expect(r.unit.id, 'florence');
    expect(r.aheadOfContent, isFalse);
    expect(firstUnitFor(Cefr.b1, units).unit.id, 'naples');
  });

  test('no units is an error', () {
    expect(() => firstUnitFor(Cefr.a0, const []), throwsArgumentError);
  });
}
