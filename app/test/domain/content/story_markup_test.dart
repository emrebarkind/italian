import 'package:flutter_test/flutter_test.dart';
import 'package:viaggio/domain/content/story_markup.dart';

void main() {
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
