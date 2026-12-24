import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:viaggio/domain/content/models.dart';
import 'package:viaggio/domain/content/story_markup.dart';
import 'package:viaggio/domain/content/story_reading.dart';

const _caffe = LessonPattern(
  italian: 'Un caffè, per favore.',
  english: 'A coffee, please.',
);
const _piacere = LessonPattern(
  italian: 'Piacere!',
  english: 'Nice to meet you!',
);

Word _word(String id, String italian, String english) => Word(
  id: id,
  italian: italian,
  english: english,
  partOfSpeech: '',
  ipa: '',
  exampleIt: '',
  exampleEn: '',
);

void main() {
  test('words keep inner apostrophes and drop punctuation and quotes', () {
    expect(
      storyTokens("C'è un caffè, per favore! 'Grazie' dell'arte")
          .map((t) => t.text),
      ["C'è", 'un', 'caffè', 'per', 'favore', 'Grazie', "dell'arte"],
    );
    final t = storyTokens('Ciao, Roma!');
    expect(t[1], (start: 6, end: 10, text: 'Roma'));
  });

  test('sentence ranges cover the text from one start to the next', () {
    const text = 'Uno. Due due!\n\nTre';
    expect(sentenceStarts(text), [0, 5, 15]);
    expect(sentenceRanges(text), [
      (start: 0, end: 5),
      (start: 5, end: 15),
      (start: 15, end: 18),
    ]);
    expect(sentenceAt(sentenceStarts(text), 7), 1);
    expect(sentenceAt(sentenceStarts(text), 0), 0);
  });

  group('sentence translations', () {
    final fixture = jsonDecode(
      File('../cms/schemaTypes/storySentences.fixture.json').readAsStringSync(),
    ) as Map<String, dynamic>;

    test('sentences split like the shared cms fixture', () {
      for (final c in (fixture['cases'] as List).cast<Map<String, dynamic>>()) {
        final text = parseStoryMarkup(c['body'] as String)
            .map(
              (s) => switch (s) {
                TextSegment(:final text) => text,
                WordSegment(:final surface) => surface,
              },
            )
            .join();
        expect(
          [
            for (final r in sentenceRanges(text))
              text.substring(r.start, r.end).trim(),
          ],
          c['sentences'],
          reason: c['body'] as String,
        );
      }
    });

    test('sentence keys match the shared cms fixture', () {
      for (final c in (fixture['keys'] as List).cast<Map<String, dynamic>>()) {
        expect(sentenceKey(c['text'] as String), c['key'], reason: c['text']);
      }
    });

    const entries = <StorySentence>[
      (italian: 'Un caffè, per favore.', english: 'A coffee, please.'),
      (italian: "C'è il sole!", english: 'The sun is out!'),
    ];

    test('a sentence finds its English by key', () {
      expect(
        storySentenceEnglish('UN CAFFE per favore', entries),
        'A coffee, please.',
      );
      expect(
        storySentenceEnglish('" C’è  il sole.', entries),
        'The sun is out!',
      );
    });

    test('no entry, no translation: nothing is guessed', () {
      expect(storySentenceEnglish('Un caffè.', entries), isNull);
      expect(storySentenceEnglish('"', entries), isNull);
      expect(storySentenceEnglish('Un caffè, per favore.', const []), isNull);
    });
  });

  group('chunks', () {
    const story = 'Marco smiles. You say: un caffè, per favore. He nods.';
    final at = story.indexOf('un caffè');
    final end = story.indexOf('favore') + 'favore'.length;

    test('a day pattern is found in the story, ignoring case and commas', () {
      expect(findChunks(story, const [_caffe, _piacere]), [
        (start: at, end: end, pattern: _caffe),
      ]);
    });

    test('the chunk around a tapped word', () {
      final chunks = findChunks(story, const [_caffe]);
      expect(chunkAt(chunks, story.indexOf('caffè'))?.pattern, _caffe);
      expect(chunkAt(chunks, story.indexOf('favore'))?.pattern, _caffe);
      expect(chunkAt(chunks, story.indexOf('smiles')), isNull);
      expect(chunkAt(chunks, story.indexOf('nods')), isNull);
    });

    test('the longest chunk wins when two cover the word', () {
      const perFavore = LessonPattern(italian: 'per favore', english: 'please');
      final chunks = findChunks(story, const [perFavore, _caffe]);
      expect(chunks, hasLength(2));
      expect(chunkAt(chunks, story.indexOf('favore'))?.pattern, _caffe);
    });

    test('a pattern that contains the word, wherever it is', () {
      expect(patternWithWord(const [_piacere, _caffe], 'CAFFÈ'), _caffe);
      expect(patternWithWord(const [_piacere, _caffe], 'tè'), isNull);
    });

    test('a sentence that is a whole pattern has its own English', () {
      expect(sentencePattern(' Piacere! ', const [_caffe, _piacere]), _piacere);
      expect(
        sentencePattern('Un caffè, per favore, grazie.', const [_caffe]),
        isNull,
      );
    });
  });

  test('a day word matches by its exact surface form only', () {
    final grazie = _word('w_grazie', 'grazie', 'thank you');
    final perFavore = _word('w_per_favore', 'per favore', 'please');
    expect(wordBySurface([perFavore, grazie], 'Grazie'), grazie);
    expect(wordBySurface([perFavore, grazie], 'per'), isNull);
    expect(wordBySurface([perFavore, grazie], 'favore'), isNull);
  });
}
