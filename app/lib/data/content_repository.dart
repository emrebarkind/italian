import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:viaggio/domain/assessment/unit_exam.dart';
import 'package:viaggio/domain/content/models.dart';

/// Thrown when content can be fetched neither from the network nor the cache.
class ContentUnavailable implements Exception {
  const ContentUnavailable(this.message);
  final String message;

  @override
  String toString() => 'ContentUnavailable: $message';
}

/// Sanity answered authoritatively that nothing approved exists (for
/// example a day that is not approved yet, or was withdrawn). Unlike a plain
/// [ContentUnavailable] this is not a load failure.
class ContentNotApproved extends ContentUnavailable {
  const ContentNotApproved(super.message);

  @override
  String toString() => 'ContentNotApproved: $message';
}

/// Stores the last successful raw response per query key.
abstract class ContentCache {
  Future<String?> read(String key);
  Future<void> write(String key, String json);
  Future<void> remove(String key);
}

class InMemoryContentCache implements ContentCache {
  final Map<String, String> _store = {};

  @override
  Future<String?> read(String key) async => _store[key];

  @override
  Future<void> write(String key, String json) async => _store[key] = json;

  @override
  Future<void> remove(String key) async => _store.remove(key);
}

/// One file per key in a directory (the app's support directory in
/// production), so content stays available offline across launches.
class FileContentCache implements ContentCache {
  FileContentCache(this._directory);

  final Future<Directory> Function() _directory;

  /// Keys become safe file names (no separators, no `..`).
  Future<File> _file(String key) async {
    final dir = await _directory();
    final name = base64Url.encode(utf8.encode(key));
    return File('${dir.path}${Platform.pathSeparator}$name.json');
  }

  @override
  Future<String?> read(String key) async {
    try {
      final f = await _file(key);
      return await f.exists() ? await f.readAsString() : null;
    } on Object {
      return null;
    }
  }

  @override
  Future<void> write(String key, String json) async {
    try {
      final f = await _file(key);
      await f.parent.create(recursive: true);
      // Write then rename, so a crash never leaves a half-written entry.
      final tmp = File('${f.path}.tmp');
      await tmp.writeAsString(json, flush: true);
      await tmp.rename(f.path);
    } on Object {
      // A cache write failure never breaks loading content.
    }
  }

  @override
  Future<void> remove(String key) async {
    try {
      final f = await _file(key);
      if (await f.exists()) await f.delete();
    } on Object {
      // ignore
    }
  }
}

abstract class ContentRepository {
  Future<List<Region>> regions();
  Future<Day> day(String regionId, int number);

  /// The approved days of a region as path stops, in order. Throws
  /// [ContentNotApproved] when there is none.
  Future<List<CourseStop>> course(String regionId);

  /// The approved exam of a unit. Throws [ContentNotApproved] when there is
  /// none, or a part of it (story, scenario) is not approved yet.
  Future<UnitExam> unitExam(String regionId);
}

const String _approved = 'status == "approved"';

const String _wordProjection = '''{
  "id": wordId, explanationLang, italian, article, english, partOfSpeech, ipa, exampleIt, exampleEn,
  "audioUrl": audio.asset->url, "imageUrl": image.asset->url
}''';

const String _storyProjection = '''{
  "id": _id, explanationLang, title, category, "coverUrl": cover.asset->url, body, translationEn,
  sentences[]{italian, english}, "audioUrl": audio.asset->url, alignment
}''';

const String _gameProjection =
    '''{
  _type,
  _type == "wordMatchGame" => {
    "items": items[word->$_approved]{ "wordId": word->wordId, "imageUrl": image.asset->url },
    listenRound
  },
  _type == "paintingWordGame" => {
    "imageUrl": image.asset->url, artworkTitle, artist, year,
    "hotspots": hotspots[correctWord->$_approved]{ box, "correctWordId": correctWord->wordId,
      "optionWordIds": optionWords[@->$_approved]->wordId },
    storyAfter
  }
}''';

const String _chatProjection =
    '''{
  "id": _id, explanationLang, giuliaRole, userTask,
  "targetWordIds": targetWords[@->$_approved]->wordId,
  targetPhrases,
  "cultureNoteIds": cultureNotes[@->$_approved]->_id
}''';

String _lit(String s) => jsonEncode(s);

/// GROQ for one day. Every dereferenced child is filtered on
/// `status == "approved"` so unapproved content is dropped, never shown.
String approvedDayQuery(String regionId, int number) =>
    '''
*[_type == "day" && $_approved && region->slug.current == ${_lit(regionId)} && number == $number][0]{
  "id": _id,
  "regionId": region->slug.current,
  number,
  explanationLang,
  theme,
  grammarFocus,
  noticeQuestion,
  noticeRule,
  bridge,
  "patterns": patterns[]{italian, english, variantItalian, variantEnglish},
  "conceptIds": concepts[@->$_approved]->conceptId,
  "words": words[@->$_approved]->$_wordProjection,
  "story": select(story->$_approved => story->$_storyProjection),
  "game": select(game->$_approved => game->$_gameProjection),
  "chat": select(chatScenario->$_approved => chatScenario->$_chatProjection)
}'''
        .replaceAll(RegExp(r'\s+'), ' ');

/// GROQ for a region's Course path: one row per approved day. A child only
/// says that it is approved; none of its text is fetched.
String approvedCourseQuery(String regionId) =>
    '''
*[_type == "day" && $_approved && region->slug.current == ${_lit(regionId)}] | order(number asc){
  number,
  theme,
  goalEn,
  noticeQuestion,
  noticeRule,
  "sample": patterns[0]{italian, english},
  "story": select(story->$_approved => story->{"id": _id}),
  "game": select(game->$_approved => game->{_type, "imageUrl": image.asset->url}),
  "scene": select(chatScenario->$_approved => chatScenario->{"id": _id})
}'''
        .replaceAll(RegExp(r'\s+'), ' ');

const String _questionProjection = '{prompt, options, answer, topic}';

/// GROQ for a unit's exam: the exam, its story and its chat scenario must all
/// be approved; a missing part comes back null.
String approvedUnitExamQuery(String regionId) =>
    '''
*[_type == "unitExam" && $_approved && region->slug.current == ${_lit(regionId)}][0]{
  "id": _id,
  "regionId": region->slug.current,
  "listening": select(listening.story->$_approved => {
    "storyTitle": listening.story->title,
    "audioUrl": listening.story->audio.asset->url,
    "questions": listening.questions[]$_questionProjection
  }),
  "reading": {
    "text": reading.text,
    "questions": reading.questions[]$_questionProjection
  },
  "speaking": select(speakingScenario->$_approved => {
    "task": speakingScenario->userTask,
    "phrases": speakingScenario->targetPhrases
  }),
  writingPrompt
}'''
        .replaceAll(RegExp(r'\s+'), ' ');

const String regionsQuery =
    '*[_type == "region" && $_approved] | order(order){ "id": slug.current, name, order, cefr, isOpen }';

class SanityContentRepository implements ContentRepository {
  /// Production uses a [FileContentCache] (see app/bootstrap.dart); tests
  /// use [InMemoryContentCache].
  SanityContentRepository({
    required this.projectId,
    required this.dataset,
    required this._client,
    required this._cache,
    this.timeout = const Duration(seconds: 10),
  });

  final String projectId;
  final String dataset;
  final http.Client _client;
  final ContentCache _cache;

  /// A request slower than this counts as offline (cache fallback).
  final Duration timeout;

  static const String apiVersion = 'v2025-02-19';

  @override
  Future<List<Region>> regions() => _query('regions', regionsQuery, (result) {
    if (result is! List) {
      throw const ContentUnavailable('No regions available.');
    }
    return result
        .cast<Map<String, dynamic>>()
        .map(Region.fromJson)
        .toList(growable: false);
  });

  @override
  Future<Day> day(String regionId, int number) => _query(
    'day:$regionId:$number',
    approvedDayQuery(regionId, number),
    (result) {
      if (result == null) {
        // A valid answer: nothing approved. Never fall back to stale cache.
        throw ContentNotApproved('No approved day $number for $regionId.');
      }
      return Day.fromJson(result as Map<String, dynamic>);
    },
  );

  @override
  Future<List<CourseStop>> course(String regionId) =>
      _query('course:$regionId', approvedCourseQuery(regionId), (result) {
        final rows = result! as List;
        if (rows.isEmpty) {
          throw ContentNotApproved('No approved days for $regionId.');
        }
        return rows
            .cast<Map<String, dynamic>>()
            .map(CourseStop.fromJson)
            .toList(growable: false);
      });

  @override
  Future<UnitExam> unitExam(String regionId) =>
      _query('exam:$regionId', approvedUnitExamQuery(regionId), (result) {
        final exam = result is Map<String, dynamic>
            ? UnitExam.fromJson(result)
            : null;
        if (exam == null) {
          throw ContentNotApproved('No approved exam for $regionId.');
        }
        return exam;
      });

  /// Fetches, parses, and only then caches. A network error, non-200 or an
  /// unparseable body falls back to the cache; [ContentNotApproved] thrown by
  /// [parse] (an authoritative "nothing here") is not masked by the cache and
  /// evicts the stale entry, so a withdrawn day is not served offline later.
  Future<T> _query<T>(
    String key,
    String groq,
    T Function(Object? result) parse,
  ) async {
    final uri = Uri.https(
      '$projectId.apicdn.sanity.io',
      '/$apiVersion/data/query/$dataset',
      {'query': groq},
    );
    try {
      final res = await _client.get(uri).timeout(timeout);
      if (res.statusCode == 200) {
        final body = utf8.decode(res.bodyBytes);
        final value = parse(
          (jsonDecode(body) as Map<String, dynamic>)['result'],
        );
        await _cache.write(key, body);
        return value;
      }
    } on ContentNotApproved {
      await _cache.remove(key);
      rethrow;
    } on ContentUnavailable {
      rethrow;
    } on Object {
      // network failure, timeout or malformed response: use the cache
    }
    final cached = await _cache.read(key);
    if (cached != null) {
      try {
        return parse((jsonDecode(cached) as Map<String, dynamic>)['result']);
      } on ContentUnavailable {
        rethrow;
      } on Object {
        // corrupt cache entry
      }
    }
    throw ContentUnavailable('Offline and nothing usable cached for "$key".');
  }
}
