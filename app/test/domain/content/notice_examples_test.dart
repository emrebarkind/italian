import 'package:flutter_test/flutter_test.dart';
import 'package:viaggio/domain/content/notice_examples.dart';

void main() {
  const body =
      'You walk in. [[w_ciao|Ciao]], says the barista! Nothing here. '
      'He asks: [[w_vorrei|vorrei]] what? You smile. '
      '"[[w_grazie|Grazie]]," you say. Then [[w_conto|il conto]] arrives.';

  test('picks up to three sentences with marked words, as plain text', () {
    expect(noticeExamples(body), [
      'Ciao, says the barista!',
      'He asks: vorrei what?',
      '"Grazie," you say.',
    ]);
  });

  test('max limits the count; no markers gives none', () {
    expect(noticeExamples(body, max: 1), ['Ciao, says the barista!']);
    expect(noticeExamples('No words here. None at all.'), isEmpty);
  });
}
