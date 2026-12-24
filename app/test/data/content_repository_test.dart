import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:viaggio/data/content_repository.dart';
import 'package:viaggio/domain/assessment/unit_exam.dart';
import 'package:viaggio/domain/content/models.dart';
import 'package:viaggio/domain/content/story_markup.dart';

String _fixture() => File('test/fixtures/rome_day1.json').readAsStringSync();

int _wordCount(String body) {
  final text = parseStoryMarkup(body)
      .map(
        (s) => switch (s) {
          TextSegment(:final text) => text,
          WordSegment(:final surface) => surface,
        },
      )
      .join();
  return text.trim().split(RegExp(r'\s+')).length;
}

void main() {
  test('query filters to approved documents only', () {
    final q = approvedDayQuery('rome', 1);
    expect(q, contains('status == "approved"'));
    expect(q, contains('"rome"'));
    expect(q, contains('number == 1'));
  });

  test('query approval-filters every child', () {
    final q = approvedDayQuery('rome', 1);
    const a = 'status == "approved"';
    for (final fragment in [
      '_type == "day" && $a', // the day itself
      'words[@->$a]->{', // words
      'story->$a', // story
      'game->$a', // game
      'chatScenario->$a', // chat
      'items[word->$a]', // game item words
      'hotspots[correctWord->$a]', // hotspot correct word
      'optionWords[@->$a]->wordId', // hotspot options
      'targetWords[@->$a]->wordId', // chat targets
      'cultureNotes[@->$a]->_id', // culture notes
    ]) {
      expect(q, contains(fragment));
    }
    expect(q, contains('explanationLang'));
  });

  test('the course query takes approved days of a region in order', () {
    final q = approvedCourseQuery('rome');
    const a = 'status == "approved"';
    expect(q, startsWith('*[_type == "day" && $a && region->slug.current'));
    expect(q, contains('== "rome"] | order(number asc)'));
    for (final fragment in [
      'select(story->$a => story->{"id": _id})',
      'select(game->$a => game->{_type, "imageUrl": image.asset->url})',
      'select(chatScenario->$a => chatScenario->{"id": _id})',
    ]) {
      expect(q, contains(fragment));
    }
    // Only the approved form dereferences a child.
    expect('->{'.allMatches(q), hasLength(3));
    expect(approvedCourseQuery('a"b'), contains(r'"a\"b"'));
  });

  test('query does not use the broken array-deref filter form', () {
    expect(approvedDayQuery('rome', 1), isNot(contains(']->[')));
  });

  test('null elements in reference arrays are skipped', () {
    final raw = jsonDecode(_fixture()) as Map<String, dynamic>;
    final json = Map<String, dynamic>.from(raw['result'] as Map);
    final words = json['words'] as List;
    final chat = Map<String, dynamic>.from(json['chat'] as Map)
      ..['targetWordIds'] = [null, 'w_a', null]
      ..['cultureNoteIds'] = [null, 'c_1'];
    final game = Map<String, dynamic>.from(json['game'] as Map);
    final day = Day.fromJson({
      ...json,
      'words': [null, ...words, null],
      'chat': chat,
    });
    expect(day.words.length, words.length);
    expect(day.chat!.targetWordIds, ['w_a']);
    expect(day.chat!.cultureNoteIds, ['c_1']);
    expect(game['_type'], isNotNull);
    final p = Game.fromJson({
      '_type': 'paintingWordGame',
      'imageUrl': 'u',
      'artworkTitle': 'T',
      'artist': 'A',
      'year': 1600,
      'hotspots': [
        {
          'box': {'x': 0, 'y': 0, 'w': 1, 'h': 1},
          'correctWordId': 'w_a',
          'optionWordIds': [null, 'w_a', null, 'w_b'],
        },
      ],
    }) as PaintingWordGame;
    expect(p.hotspots.single.optionWordIds, ['w_a', 'w_b']);
  });

  test('Day.fromJson parses the live Sanity response for Rome day 1', () {
    final raw = jsonDecode(
      File('test/fixtures/rome_day1_live.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    final day = Day.fromJson(raw['result'] as Map<String, dynamic>);
    expect(day.regionId, 'rome');
    expect(day.words.length, inInclusiveRange(5, 6));
    expect(day.story, isNotNull);
    expect(day.game, isNotNull);
    expect(day.chat, isNotNull);
    // Content from before the learning plan has no notice or patterns.
    expect(day.grammarFocus, isNull);
    expect(day.notice, isNull);
    expect(day.patterns, isEmpty);
  });

  test('Day.fromJson reads the grammar focus, notice and patterns', () {
    final raw = jsonDecode(_fixture()) as Map<String, dynamic>;
    final day = Day.fromJson(raw['result'] as Map<String, dynamic>);
    expect(day.grammarFocus, 'essere: io sono, tu sei');
    expect(
      day.notice?.question,
      'How do people in the story say who they are? Find two ways.',
    );
    expect(day.notice?.rule, startsWith('"Mi chiamo"'));
    expect(day.patterns.map((p) => p.italian), [
      'Ciao, mi chiamo Sam.',
      'Piacere!',
    ]);
    expect(day.patterns.first.english, 'Hi, my name is Sam.');
  });

  test('a pattern variant is read only when both halves are there', () {
    final raw = jsonDecode(_fixture()) as Map<String, dynamic>;
    Day parse(List<Object?> patterns) => Day.fromJson({
      ...raw['result'] as Map<String, dynamic>,
      'patterns': patterns,
    });
    final day = parse([
      {
        'italian': 'Vorrei un caffè.',
        'english': 'I would like a coffee.',
        'variantItalian': 'Vorrei un cornetto.',
        'variantEnglish': 'I would like a croissant.',
      },
      {
        'italian': 'Grazie!',
        'english': 'Thanks!',
        'variantItalian': 'Grazie mille!',
      },
      {
        'italian': 'Prego.',
        'english': "You're welcome.",
        'variantItalian': ' ',
        'variantEnglish': ' ',
      },
    ]);
    final v = day.patterns.first.variant!;
    expect(v.italian, 'Vorrei un cornetto.');
    expect(v.english, 'I would like a croissant.');
    expect(day.patterns[1].variant, isNull);
    expect(day.patterns[2].variant, isNull);
    expect(approvedDayQuery('rome', 1), contains('variantItalian'));
    expect(approvedDayQuery('rome', 1), contains('variantEnglish'));
  });

  test('Day.fromJson reads the approved concept ids', () {
    final raw = jsonDecode(_fixture()) as Map<String, dynamic>;
    final day = Day.fromJson(raw['result'] as Map<String, dynamic>);
    expect(day.conceptIds, ['it.essere.presente']);
    expect(
      Day.fromJson(
        {...raw['result'] as Map<String, dynamic>}..remove('conceptIds'),
      ).conceptIds,
      isEmpty,
    );
    expect(approvedDayQuery('rome', 1), contains('"conceptIds"'));
  });

  test('Day.fromJson reads the Notice bridge; blank or absent is null', () {
    final raw = jsonDecode(_fixture()) as Map<String, dynamic>;
    final json = raw['result'] as Map<String, dynamic>;
    expect(Day.fromJson(json).bridge, startsWith('In English you say'));
    expect(Day.fromJson({...json}..remove('bridge')).bridge, isNull);
    expect(Day.fromJson({...json, 'bridge': '  '}).bridge, isNull);
  });

  test('the day query asks for the notice and patterns', () {
    final q = approvedDayQuery('rome', 1);
    for (final field in [
      'grammarFocus',
      'noticeQuestion',
      'noticeRule',
      'bridge',
      'patterns',
    ]) {
      expect(q, contains(field));
    }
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

  test('absent optional arrays parse as empty', () {
    final w = Game.fromJson({'_type': 'wordMatchGame'}) as WordMatchGame;
    expect(w.items, isEmpty);
    final p = Game.fromJson({
      '_type': 'paintingWordGame',
      'imageUrl': 'u',
      'artworkTitle': 'T',
      'artist': 'A',
      'year': 1600,
    }) as PaintingWordGame;
    expect(p.hotspots, isEmpty);
    final h = Game.fromJson({
      '_type': 'paintingWordGame',
      'imageUrl': 'u',
      'artworkTitle': 'T',
      'artist': 'A',
      'year': '1600',
      'hotspots': [
        {
          'box': {'x': 0, 'y': 0, 'w': 1, 'h': 1},
          'correctWordId': 'w_a',
        },
      ],
    }) as PaintingWordGame;
    expect(h.hotspots.single.optionWordIds, isEmpty);
  });

  test('word-match items without an image parse (text-only card)', () {
    final raw = jsonDecode(_fixture()) as Map<String, dynamic>;
    final json = raw['result'] as Map<String, dynamic>;
    final game = Map<String, dynamic>.from(json['game'] as Map);
    final items = [
      for (final i in game['items'] as List)
        Map<String, dynamic>.from(i as Map)..['imageUrl'] = null,
    ];
    final day = Day.fromJson({
      ...json,
      'game': {...game, 'items': items},
    });
    final w = day.game! as WordMatchGame;
    expect(w.items, isNotEmpty);
    expect(w.items.every((i) => i.imageUrl == null), isTrue);
  });

  test('a painting game without an image makes the day not ready', () {
    final raw = jsonDecode(_fixture()) as Map<String, dynamic>;
    final json = raw['result'] as Map<String, dynamic>;
    final day = Day.fromJson({
      ...json,
      'game': {
        '_type': 'paintingWordGame',
        'imageUrl': null,
        'artworkTitle': 'T',
        'artist': 'A',
        'year': 1600,
      },
    });
    expect(day.game, isNull);
    expect(day.story, isNotNull);
  });

  test('explanationLang is parsed and defaults to en', () {
    final raw = jsonDecode(_fixture()) as Map<String, dynamic>;
    final json = raw['result'] as Map<String, dynamic>;
    final day = Day.fromJson(json);
    expect(day.explanationLang, 'en');
    expect(day.story!.explanationLang, 'en');
    expect(day.words.first.explanationLang, 'en');
    expect(day.chat!.explanationLang, 'en');
    final fr = Day.fromJson({...json, 'explanationLang': 'fr'});
    expect(fr.explanationLang, 'fr');
    final bare = Day.fromJson({...json}..remove('explanationLang'));
    expect(bare.explanationLang, 'en');
  });

  test('story sentence translations are read; half entries are dropped', () {
    final story = Story.fromJson({
      'id': 's',
      'title': 't',
      'category': 'c',
      'body': 'b',
      'sentences': [
        {'italian': 'Un caffè.', 'english': 'A coffee.'},
        {'italian': 'Grazie!'},
        {'italian': ' ', 'english': 'Nothing.'},
        null,
      ],
    });
    expect(story.sentences, [(italian: 'Un caffè.', english: 'A coffee.')]);
    final bare = Story.fromJson({
      'id': 's',
      'title': 't',
      'category': 'c',
      'body': 'b',
    });
    expect(bare.sentences, isEmpty);
    expect(
      approvedDayQuery('rome', 1),
      contains('sentences[]{italian, english}'),
    );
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
        },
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
    SanityContentRepository repo(
      http.Client c,
      ContentCache cache, {
      Duration timeout = const Duration(seconds: 10),
    }) => SanityContentRepository(
      projectId: 'proj',
      dataset: 'production',
      client: c,
      cache: cache,
      timeout: timeout,
    );

    test(
      'a request that hangs times out and falls back to the cache',
      () async {
        final cache = InMemoryContentCache();
        await cache.write('day:rome:1', _fixture());
        final r = repo(
          MockClient((_) => Completer<http.Response>().future),
          cache,
          timeout: const Duration(milliseconds: 20),
        );
        expect((await r.day('rome', 1)).regionId, 'rome');
      },
    );

    test('a hanging request with no cache is ContentUnavailable', () async {
      final r = repo(
        MockClient((_) => Completer<http.Response>().future),
        InMemoryContentCache(),
        timeout: const Duration(milliseconds: 20),
      );
      await expectLater(r.day('rome', 1), throwsA(isA<ContentUnavailable>()));
    });

    test('the default timeout is 10 seconds', () {
      final r = SanityContentRepository(
        projectId: 'p',
        dataset: 'd',
        client: MockClient((_) async => http.Response('', 500)),
        cache: InMemoryContentCache(),
      );
      expect(r.timeout, const Duration(seconds: 10));
    });

    test('an authoritative null evicts the cached day', () async {
      final cache = InMemoryContentCache();
      await cache.write('day:rome:1', _fixture());
      final online = repo(
        MockClient((_) async => http.Response('{"result":null}', 200)),
        cache,
      );
      await expectLater(
        online.day('rome', 1),
        throwsA(isA<ContentNotApproved>()),
      );
      expect(await cache.read('day:rome:1'), isNull);
      // Offline afterwards: the withdrawn day is not served from the cache.
      final offline = repo(
        MockClient((_) async => throw const SocketException('x')),
        cache,
      );
      await expectLater(
        offline.day('rome', 1),
        throwsA(
          isA<ContentUnavailable>().having(
            (e) => e is ContentNotApproved,
            'is not-approved',
            isFalse,
          ),
        ),
      );
    });

    test('fetches from the CDN and caches the response', () async {
      late Uri seen;
      final cache = InMemoryContentCache();
      final r = repo(
        MockClient((req) async {
          seen = req.url;
          return http.Response.bytes(utf8.encode(_fixture()), 200);
        }),
        cache,
      );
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
      final r = repo(
        MockClient((_) async => throw const SocketException('x')),
        cache,
      );
      expect((await r.day('rome', 1)).regionId, 'rome');
    });

    test('falls back to cache on server error', () async {
      final cache = InMemoryContentCache();
      await cache.write('day:rome:1', _fixture());
      final r = repo(MockClient((_) async => http.Response('no', 503)), cache);
      expect((await r.day('rome', 1)).number, 1);
    });

    test(
      'malformed 200 falls back to cache and does not overwrite it',
      () async {
        final cache = InMemoryContentCache();
        final good = _fixture();
        await cache.write('day:rome:1', good);
        for (final bad in [
          'not json',
          '{"result": {"id": "x"}}',
          '{"result": [1]}',
        ]) {
          final r = repo(
            MockClient((_) async => http.Response(bad, 200)),
            cache,
          );
          expect((await r.day('rome', 1)).theme, 'Ciao, Roma!');
          expect(await cache.read('day:rome:1'), good);
        }
      },
    );

    test('malformed 200 with empty cache throws ContentUnavailable', () async {
      final cache = InMemoryContentCache();
      final r = repo(
        MockClient((_) async => http.Response('{"result":{"id":"x"}}', 200)),
        cache,
      );
      await expectLater(r.day('rome', 1), throwsA(isA<ContentUnavailable>()));
      expect(await cache.read('day:rome:1'), isNull);
    });

    test(
      'no approved day is authoritative even if a stale cache exists',
      () async {
        final cache = InMemoryContentCache();
        await cache.write('day:rome:1', _fixture());
        final r = repo(
          MockClient((_) async => http.Response('{"result":null}', 200)),
          cache,
        );
        expect(r.day('rome', 1), throwsA(isA<ContentUnavailable>()));
      },
    );

    test('throws ContentUnavailable with no network and no cache', () async {
      final r = repo(
        MockClient((_) async => throw const SocketException('x')),
        InMemoryContentCache(),
      );
      expect(r.day('rome', 1), throwsA(isA<ContentUnavailable>()));
    });

    test('throws ContentUnavailable when no approved day exists', () async {
      final r = repo(
        MockClient((_) async => http.Response('{"result":null}', 200)),
        InMemoryContentCache(),
      );
      expect(r.day('rome', 9), throwsA(isA<ContentUnavailable>()));
    });

    test('the unit exam query approval-filters the exam and its parts', () {
      final q = approvedUnitExamQuery('rome');
      const a = 'status == "approved"';
      expect(q, contains('_type == "unitExam" && $a'));
      expect(q, contains('region->slug.current == "rome"'));
      expect(q, contains('listening.story->$a'));
      expect(q, contains('speakingScenario->$a'));
    });

    test('an approved unit exam is fetched and parsed', () async {
      final r = repo(
        MockClient(
          (_) async => http.Response(
            jsonEncode({
              'result': {
                'id': 'exam-rome',
                'regionId': 'rome',
                'listening': {
                  'storyTitle': 'Ciao, Roma!',
                  'audioUrl': 'https://cdn/x.mp3',
                  'questions': [
                    {
                      'prompt': 'Where?',
                      'options': ['Roma', 'Milano'],
                      'answer': 0,
                      'topic': 'places',
                    },
                  ],
                },
                'reading': {
                  'text': 'Sono Sara.',
                  'questions': [
                    {
                      'prompt': 'Who?',
                      'options': ['Sara', 'Luca'],
                      'answer': 0,
                      'topic': 'essere',
                    },
                  ],
                },
                'speaking': {
                  'task': 'Order a coffee.',
                  'phrases': ['Vorrei un cappuccino'],
                },
                'writingPrompt': 'Write about your day.',
              },
            }),
            200,
          ),
        ),
        InMemoryContentCache(),
      );
      final exam = await r.unitExam('rome');
      expect(exam, isA<UnitExam>());
      expect(exam.readingQuestions.single.topic, 'essere');
    });

    test('no approved (or an incomplete) exam is ContentNotApproved', () async {
      final none = repo(
        MockClient((_) async => http.Response('{"result":null}', 200)),
        InMemoryContentCache(),
      );
      expect(none.unitExam('rome'), throwsA(isA<ContentNotApproved>()));
      final partial = repo(
        MockClient(
          (_) async => http.Response(
            jsonEncode({
              'result': {'id': 'e', 'regionId': 'rome', 'listening': null},
            }),
            200,
          ),
        ),
        InMemoryContentCache(),
      );
      expect(partial.unitExam('rome'), throwsA(isA<ContentNotApproved>()));
    });

    String courseBody(List<Map<String, Object?>> stops) =>
        jsonEncode({'result': stops});

    final stop = <String, Object?>{
      'number': 1,
      'theme': 'Meeting',
      'goalEn': 'Say hello and give your name',
      'sample': {'italian': 'Piacere!', 'english': 'Nice to meet you!'},
      'noticeQuestion': 'How?',
      'noticeRule': 'Like this.',
      'story': {'id': 'story-rome-1'},
      'game': {'_type': 'wordMatchGame'},
      'scene': {'id': 'chat-rome-1'},
    };

    test('the course is fetched in one call, parsed and cached', () async {
      late Uri seen;
      final cache = InMemoryContentCache();
      final r = repo(
        MockClient((req) async {
          seen = req.url;
          return http.Response(courseBody([stop]), 200);
        }),
        cache,
      );
      final s = (await r.course('rome')).single;
      expect(seen.queryParameters['query'], approvedCourseQuery('rome'));
      expect(s.number, 1);
      expect(s.theme, 'Meeting');
      expect(s.goalEn, 'Say hello and give your name');
      expect(s.sample?.italian, 'Piacere!');
      expect(s.sample?.english, 'Nice to meet you!');
      expect(s.hasNotice, isTrue);
      expect(s.lessonReady, isTrue);
      expect(s.hasScene, isTrue);
      expect(await cache.read('course:rome'), isNotNull);
    });

    test('a stop with an unapproved scene is ready but has no scene', () async {
      final r = repo(
        MockClient(
          (_) async => http.Response(
            courseBody([
              {...stop, 'scene': null},
            ]),
            200,
          ),
        ),
        InMemoryContentCache(),
      );
      final s = (await r.course('rome')).single;
      expect(s.lessonReady, isTrue);
      expect(s.hasScene, isFalse);
    });

    test('the lesson needs both an approved story and a playable game', () {
      CourseStop parse(Map<String, Object?> change) =>
          CourseStop.fromJson({...stop, ...change});
      expect(parse({'story': null}).lessonReady, isFalse);
      expect(parse({'game': null}).lessonReady, isFalse);
      // Same rule as Day: a painting game without its painting is not ready.
      expect(
        parse({
          'game': {'_type': 'paintingWordGame', 'imageUrl': null},
        }).lessonReady,
        isFalse,
      );
      expect(
        parse({
          'game': {'_type': 'paintingWordGame', 'imageUrl': 'u'},
        }).lessonReady,
        isTrue,
      );
    });

    test('missing or blank course fields read as null or false', () {
      final bare = CourseStop.fromJson({'number': 2, 'theme': 'Cafe'});
      expect(bare.goalEn, isNull);
      expect(bare.sample, isNull);
      expect(bare.hasNotice, isFalse);
      expect(bare.lessonReady, isFalse);
      expect(bare.hasScene, isFalse);
      expect(CourseStop.fromJson({...stop, 'goalEn': '  '}).goalEn, isNull);
      // Notice needs both halves, as in Day.
      expect(
        CourseStop.fromJson({...stop, 'noticeRule': ' '}).hasNotice,
        isFalse,
      );
    });

    test('the course is served from the cache when offline', () async {
      final cache = InMemoryContentCache();
      await cache.write('course:rome', courseBody([stop]));
      final r = repo(
        MockClient((_) async => throw const SocketException('x')),
        cache,
      );
      expect((await r.course('rome')).single.number, 1);
    });

    test(
      'an empty course is ContentNotApproved and evicts the cache',
      () async {
        final cache = InMemoryContentCache();
        await cache.write('course:rome', courseBody([stop]));
        final r = repo(
          MockClient((_) async => http.Response(courseBody([]), 200)),
          cache,
        );
        await expectLater(r.course('rome'), throwsA(isA<ContentNotApproved>()));
        expect(await cache.read('course:rome'), isNull);
      },
    );

    test('regions are fetched and parsed', () async {
      final r = repo(
        MockClient(
          (_) async => http.Response(
            jsonEncode({
              'result': [
                {
                  'id': 'rome',
                  'name': 'Rome',
                  'order': 1,
                  'cefr': 'A0',
                  'isOpen': true,
                },
              ],
            }),
            200,
          ),
        ),
        InMemoryContentCache(),
      );
      final regions = await r.regions();
      expect(regions.single.name, 'Rome');
      expect(regions.single.isOpen, isTrue);
    });
  });

  group('FileContentCache', () {
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('content-cache'));
    tearDown(() => dir.deleteSync(recursive: true));

    test('persists entries across instances and removes them', () async {
      final a = FileContentCache(() async => dir);
      expect(await a.read('day:rome:1'), isNull);
      await a.write('day:rome:1', '{"result":1}');
      await a.write('regions', '[]');
      final b = FileContentCache(() async => dir);
      expect(await b.read('day:rome:1'), '{"result":1}');
      expect(await b.read('regions'), '[]');
      await b.remove('day:rome:1');
      expect(await a.read('day:rome:1'), isNull);
      await b.remove('day:rome:1'); // removing twice is fine
    });

    test('keys never escape the directory', () async {
      final c = FileContentCache(() async => dir);
      await c.write('../evil/x', 'v');
      expect(await c.read('../evil/x'), 'v');
      for (final f in dir.parent.listSync()) {
        expect(f.path.contains('evil'), isFalse);
      }
    });
  });
}
