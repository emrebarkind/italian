import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:viaggio/data/content_repository.dart';
import 'package:viaggio/domain/content/models.dart';
import 'package:viaggio/domain/content/story_markup.dart';

String _fixture() => File('test/fixtures/rome_day1.json').readAsStringSync();

int _wordCount(String body) {
  final text = parseStoryMarkup(body)
      .map((s) => switch (s) {
            TextSegment(:final text) => text,
            WordSegment(:final surface) => surface,
          })
      .join();
  return text.trim().split(RegExp(r'\s+')).length;
}

void main() {
  test('query filters to approved documents only', () {
    final q = approvedDayQuery('rome', 1);
    expect(q, contains('status == "approved"'));
    expect(q, contains('"rome"'));
    expect(q, contains('number == 1'));
    // every dereferenced child is filtered too
    expect(RegExp('status == "approved"').allMatches(q).length,
        greaterThanOrEqualTo(6));
  });

  test('query escapes the region id', () {
    expect(approvedDayQuery('a"b', 2), contains(r'"a\"b"'));
  });

  test('Day.fromJson parses the Rome day 1 fixture', () {
    final raw = jsonDecode(_fixture()) as Map<String, dynamic>;
    final day = Day.fromJson(raw['result'] as Map<String, dynamic>);
    expect(day.regionId, 'rome');
    expect(day.number, 1);
    expect(day.words.length, inInclusiveRange(4, 6));
    expect(day.words.first.italian, 'ciao');
    final story = day.story!;
    expect(_wordCount(story.body), inInclusiveRange(150, 400));
    final ids = day.words.map((w) => w.id).toSet();
    for (final s in parseStoryMarkup(story.body).whereType<WordSegment>()) {
      expect(ids, contains(s.wordId));
    }
    expect(day.game, isA<WordMatchGame>());
    expect(day.chat!.targetWordIds, isNotEmpty);
  });

  test('painting game and alignment parse', () {
    final game = Game.fromJson({
      '_type': 'paintingWordGame',
      'imageUrl': 'u',
      'artworkTitle': 'T',
      'artist': 'A',
      'year': '1600',
      'hotspots': [
        {
          'box': {'x': 0.1, 'y': 0.2, 'w': 0.3, 'h': 0.4},
          'correctWordId': 'w_a',
          'optionWordIds': ['w_a', 'w_b'],
        }
      ],
      'storyAfter': 'After.',
    });
    expect(game, isA<PaintingWordGame>());
    final p = game as PaintingWordGame;
    expect(p.hotspots.single.box.w, 0.3);
    final story = Story.fromJson({
      'id': 's',
      'title': 't',
      'category': 'c',
      'body': 'b',
      'alignment': [
        {'charStart': 0, 'startSec': 0.0},
        {'charStart': 5, 'startSec': 0.5},
      ],
    });
    expect(story.alignment!.last.charStart, 5);
  });

  group('SanityContentRepository', () {
    SanityContentRepository repo(http.Client c, ContentCache cache) =>
        SanityContentRepository(
            projectId: 'proj', dataset: 'production', client: c, cache: cache);

    test('fetches from the CDN and caches the response', () async {
      late Uri seen;
      final cache = InMemoryContentCache();
      final r = repo(MockClient((req) async {
        seen = req.url;
        return http.Response.bytes(utf8.encode(_fixture()), 200);
      }), cache);
      final day = await r.day('rome', 1);
      expect(day.theme, isNotEmpty);
      expect(seen.host, 'proj.apicdn.sanity.io');
      expect(seen.path, '/v2025-02-19/data/query/production');
      expect(seen.queryParameters['query'], approvedDayQuery('rome', 1));
      expect(await cache.read('day:rome:1'), isNotNull);
    });

    test('falls back to cache on network failure', () async {
      final cache = InMemoryContentCache();
      await cache.write('day:rome:1', _fixture());
      final r = repo(MockClient((_) async => throw const SocketException('x')),
          cache);
      expect((await r.day('rome', 1)).regionId, 'rome');
    });

    test('falls back to cache on server error', () async {
      final cache = InMemoryContentCache();
      await cache.write('day:rome:1', _fixture());
      final r = repo(MockClient((_) async => http.Response('no', 503)), cache);
      expect((await r.day('rome', 1)).number, 1);
    });

    test('throws ContentUnavailable with no network and no cache', () async {
      final r = repo(MockClient((_) async => throw const SocketException('x')),
          InMemoryContentCache());
      expect(r.day('rome', 1), throwsA(isA<ContentUnavailable>()));
    });

    test('throws ContentUnavailable when no approved day exists', () async {
      final r = repo(
          MockClient((_) async => http.Response('{"result":null}', 200)),
          InMemoryContentCache());
      expect(r.day('rome', 9), throwsA(isA<ContentUnavailable>()));
    });

    test('regions are fetched and parsed', () async {
      final r = repo(
          MockClient((_) async => http.Response(
              jsonEncode({
                'result': [
                  {
                    'id': 'rome',
                    'name': 'Rome',
                    'order': 1,
                    'cefr': 'A0',
                    'isOpen': true
                  }
                ]
              }),
              200)),
          InMemoryContentCache());
      final regions = await r.regions();
      expect(regions.single.name, 'Rome');
      expect(regions.single.isOpen, isTrue);
    });
  });
}
