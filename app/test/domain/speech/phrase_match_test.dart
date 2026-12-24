import 'package:flutter_test/flutter_test.dart';
import 'package:viaggio/domain/speech/phrase_match.dart';

void main() {
  test('ignores case, accents and punctuation', () {
    expect(phraseMatches('bene grazie e tu', 'Bene, grazie. E tu?'), isTrue);
    expect(phraseMatches('Si andiamo', 'Sì, andiamo!'), isTrue);
  });

  test('tolerates a misheard name', () {
    expect(phraseMatches('Mi chiamo Emry.', 'Mi chiamo Emre.'), isTrue);
  });

  test('rejects a different sentence or silence', () {
    expect(
      phraseMatches('Il conto, per favore', 'Bene, grazie. E tu?'),
      isFalse,
    );
    expect(phraseMatches('', 'Sì, andiamo!'), isFalse);
    expect(phraseMatches('grazie', 'Bene, grazie. E tu?'), isFalse);
  });
}
