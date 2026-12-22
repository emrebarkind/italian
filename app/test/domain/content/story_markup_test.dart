import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:viaggio/domain/content/story_markup.dart';

void main() {
  test('matches the shared cms marker fixture', () {
    final fixture = jsonDecode(
      File('../cms/schemaTypes/storyMarkers.fixture.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    for (final c in (fixture['cases'] as List).cast<Map<String, dynamic>>()) {
      final segments = parseStoryMarkup(c['body'] as String);
      final text = segments
          .map(
            (s) => switch (s) {
              TextSegment(:final text) => text,
              WordSegment(:final surface) => surface,
            },
          )
          .join();
      expect(text, c['text'], reason: c['body'] as String);
      expect(
        [for (final s in segments.whereType<WordSegment>()) s.wordId],
        c['ids'],
        reason: c['body'] as String,
      );
    }
  });

  test('splits text and word markers', () {
    expect(parseStoryMarkup('Order [[w_caffe|un caffè]] now.'), [
      const TextSegment('Order '),
      const WordSegment('w_caffe', 'un caffè'),
      const TextSegment(' now.'),
    ]);
  });

  test('plain text is a single segment', () {
    expect(parseStoryMarkup('No marks.'), [const TextSegment('No marks.')]);
  });

  test('broken marker stays plain text', () {
    expect(parseStoryMarkup('Broken [[w_x|oops'), [
      const TextSegment('Broken [[w_x|oops'),
    ]);
  });

  test('adjacent markers and empty input', () {
    expect(parseStoryMarkup('[[w_a|a]][[w_b|b]]'), [
      const WordSegment('w_a', 'a'),
      const WordSegment('w_b', 'b'),
    ]);
    expect(parseStoryMarkup(''), isEmpty);
  });

  test('marker without separator stays plain text', () {
    expect(parseStoryMarkup('A [[nope]] b'), [
      const TextSegment('A [[nope]] b'),
    ]);
  });
}
