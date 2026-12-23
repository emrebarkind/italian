import 'package:flutter_test/flutter_test.dart';
import 'package:viaggio/domain/billing/trip_pass_window.dart';

void main() {
  test('expiry uses calendar trip or exact purchase time', () {
    final purchase = DateTime.utc(2027, 1, 1, 10);
    expect(
      tripPassUntil(purchase, DateTime(2027, 2, 1)),
      DateTime.utc(2027, 3, 3),
    );
    expect(tripPassUntil(purchase, null), DateTime.utc(2027, 3, 2, 10));
  });
}
