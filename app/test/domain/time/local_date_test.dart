import 'package:flutter_test/flutter_test.dart';
import 'package:viaggio/domain/time/local_date.dart';

void main() {
  test('dateOnly strips the time and keeps the calendar date', () {
    expect(
      dateOnly(DateTime(2026, 12, 22, 23, 59, 59)),
      DateTime(2026, 12, 22),
    );
  });

  test('dateOnlyString pads year, month and day', () {
    expect(dateOnlyString(DateTime(2026, 3, 5, 18)), '2026-03-05');
    expect(dateOnlyString(DateTime(987, 1, 1)), '0987-01-01');
  });
}
