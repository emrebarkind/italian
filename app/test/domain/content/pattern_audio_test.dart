import 'package:flutter_test/flutter_test.dart';
import 'package:viaggio/domain/content/models.dart';
import 'package:viaggio/domain/content/pattern_audio.dart';

Word _word(String italian, {String? article, String? audioUrl}) => Word(
  id: 'w_$italian',
  italian: italian,
  article: article,
  english: '-',
  partOfSpeech: 'noun',
  ipa: '',
  exampleIt: '',
  exampleEn: '',
  audioUrl: audioUrl,
);

void main() {
  final words = [
    _word('ciao', audioUrl: 'https://x/ciao.mp3'),
    _word('caffè', article: 'il', audioUrl: 'https://x/caffe.mp3'),
    _word('grazie'),
  ];

  test('a word recording is used only when it says exactly the pattern', () {
    expect(exactWordAudio('Ciao!', words), 'https://x/ciao.mp3');
    expect(exactWordAudio('Il caffè.', words), 'https://x/caffe.mp3');
    expect(exactWordAudio('Ciao, mi chiamo Sam.', words), isNull);
    expect(exactWordAudio('caffè', words), isNull);
  });

  test('a matching word without a recording gives nothing', () {
    expect(exactWordAudio('Grazie!', words), isNull);
  });
}
