import 'package:flutter_test/flutter_test.dart';
import 'package:viaggio/domain/user/gatto_opener.dart';

void main() {
  test('a recent mistake comes first', () {
    expect(
      gattoOpener(
        name: 'Ada',
        lastMistake: (said: 'io voglio', better: 'vorrei'),
        todayGrammar: 'essere',
      ),
      'Ciao Ada! Last time you said "io voglio". Let\'s try "vorrei" again today.',
    );
  });

  test("otherwise today's grammar", () {
    expect(
      gattoOpener(name: 'Ada', todayGrammar: "c'è / ci sono"),
      "Ciao Ada! Today we look at c'è / ci sono.",
    );
  });

  test('otherwise a simple hello', () {
    expect(gattoOpener(name: 'Ada'), 'Ciao Ada! Pronto?');
  });
}
