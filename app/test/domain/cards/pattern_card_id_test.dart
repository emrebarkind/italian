import 'package:flutter_test/flutter_test.dart';
import 'package:viaggio/domain/cards/pattern_card_id.dart';

void main() {
  test('sha1 matches the standard vectors', () {
    expect(sha1Hex(''), 'da39a3ee5e6b4b0d3255bfef95601890afd80709');
    expect(sha1Hex('abc'), 'a9993e364706816aba3e25717850c26c9cd0d89d');
    // Longer than one 64-byte block.
    expect(sha1Hex('a' * 1000), '291e9a6c66994949b57ba5e650361e98fc36b1ba');
  });

  test('pattern card ids match the server (patternCardId in functions)', () {
    // Values from Node's createHash('sha1') over the UTF-8 text.
    expect(patternCardId('Vorrei un caffè'), 'p_74145e5b9e33');
    expect(patternCardId('Un caffè, per favore.'), 'p_2d7e4a90bf47');
    expect(patternCardId('  Vorrei un caffè \n'), 'p_74145e5b9e33');
  });
}
