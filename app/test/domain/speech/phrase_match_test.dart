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

  test('a grammar mistake is not a match', () {
    for (final (heard, expected) in [
      ('Io comprato due mele', 'Ho comprato due mele.'),
      ('Ho comprato due mela', 'Ho comprato due mele.'),
      ('Io volere un caffè per favore', 'Vorrei un caffè, per favore.'),
      ('Vorrei una caffè per favore', 'Vorrei un caffè, per favore.'),
      ("Ci sono un'arena grande", "C'è un'arena grande."),
      ('Vorrei caffè per favore', 'Vorrei un caffè, per favore.'),
    ]) {
      expect(phraseMatches(heard, expected), isFalse, reason: heard);
    }
  });

  test('the words must come in order', () {
    expect(
      phraseMatches(
        'favore per caffè un vorrei',
        'Vorrei un caffè, per favore',
      ),
      isFalse,
    );
  });

  test('a negated phrase is a different phrase', () {
    expect(
      phraseMatches('Non ho comprato due mele', 'Ho comprato due mele.'),
      isFalse,
    );
  });

  test('the phrase may sit inside a longer answer', () {
    expect(
      phraseMatches(
        'Ciao! Io ho comprato due mele oggi',
        'Ho comprato due mele',
      ),
      isTrue,
    );
  });

  test('how the transcript is spelled does not matter', () {
    expect(
      phraseMatches('C’è un arena grande', "C'è un'arena grande."),
      isTrue,
    );
    expect(
      phraseMatches('Ho comprato 2 mele', 'Ho comprato due mele.'),
      isTrue,
    );
    expect(
      phraseMatches('Due mele costano 1 euro', 'Due mele costano un euro.'),
      isTrue,
    );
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
