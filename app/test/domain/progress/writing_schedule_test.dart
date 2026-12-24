import 'package:flutter_test/flutter_test.dart';
import 'package:viaggio/domain/progress/writing_schedule.dart';

void main() {
  final today = DateTime(2026, 12, 24, 9);

  test('never written: due', () {
    expect(isWritingDue(null, today), isTrue);
  });

  test('six days ago: not due', () {
    expect(isWritingDue(DateTime(2026, 12, 18, 9), today), isFalse);
  });

  test('seven days ago: due', () {
    expect(isWritingDue(DateTime(2026, 12, 17, 9), today), isTrue);
  });

  test('counts calendar days, not hours', () {
    // Late at night seven days ago vs just after midnight today: due.
    expect(
      isWritingDue(DateTime(2026, 12, 17, 23, 50), DateTime(2026, 12, 24)),
      isTrue,
    );
    // Just after midnight six days ago vs late tonight: not due yet.
    expect(
      isWritingDue(
        DateTime(2026, 12, 18, 0, 5),
        DateTime(2026, 12, 24, 23, 59),
      ),
      isFalse,
    );
  });

  test('a DST change does not shift the day count', () {
    // Europe: clocks go forward on 2027-03-28.
    expect(isWritingDue(DateTime(2027, 3, 25), DateTime(2027, 4, 1)), isTrue);
    expect(isWritingDue(DateTime(2027, 3, 26), DateTime(2027, 4, 1)), isFalse);
  });

  test('countSentences mirrors the server', () {
    expect(countSentences('Ciao. Come stai? Bene!'), 3);
    expect(countSentences('Ciao... Sono io'), 2);
    expect(countSentences('   '), 0);
  });
}
