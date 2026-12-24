import 'package:flutter_test/flutter_test.dart';
import 'package:viaggio/domain/curriculum/cefr.dart';

void main() {
  group('levelAfterPassing', () {
    test('raises the level to the one above the passed level', () {
      expect(levelAfterPassing(Cefr.a0, 'a0'), 'a1');
      expect(levelAfterPassing(Cefr.a1, 'a1'), 'a2');
      expect(levelAfterPassing(Cefr.b1, 'a0'), 'b2');
    });

    test('never lowers a higher level', () {
      expect(levelAfterPassing(Cefr.a0, 'a1'), 'a1');
      expect(levelAfterPassing(Cefr.a0, 'b1'), 'b1');
    });

    test('b2 is the highest level', () {
      expect(levelAfterPassing(Cefr.b2, 'b2'), 'b2');
      expect(levelAfterPassing(Cefr.b2, 'a0'), 'b2');
    });

    test('reads the current level in any case', () {
      expect(levelAfterPassing(Cefr.a0, 'B1'), 'b1');
    });

    test('an unknown current level counts as A0', () {
      expect(levelAfterPassing(Cefr.a0, ''), 'a1');
      expect(levelAfterPassing(Cefr.a0, 'beginner'), 'a1');
    });
  });
}
