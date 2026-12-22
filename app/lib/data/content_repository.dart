import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:viaggio/domain/content/models.dart';

/// Thrown when content can be fetched neither from the network nor the cache.
class ContentUnavailable implements Exception {
  const ContentUnavailable(this.message);
  final String message;

  @override
  String toString() => 'ContentUnavailable: $message';
}

/// Stores the last successful raw response per query key.
abstract class ContentCache {
  Future<String?> read(String key);
  Future<void> write(String key, String json);
}

class InMemoryContentCache implements ContentCache {
  final Map<String, String> _store = {};

  @override
  Future<String?> read(String key) async => _store[key];

  @override
  Future<void> write(String key, String json) async => _store[key] = json;
}

abstract class ContentRepository {
  Future<List<Region>> regions();
  Future<Day> day(String regionId, int number);
}

const String _approved = 'status == "approved"';

const String _wordProjection = '''{
  "id": wordId, explanationLang, italian, article, english, partOfSpeech, ipa, exampleIt, exampleEn,
  "audioUrl": audio.asset->url, "imageUrl": image.asset->url
}''';

const String _storyProjection = '''{
  "id": _id, explanationLang, title, category, "coverUrl": cover.asset->url, body, translationEn,
  "audioUrl": audio.asset->url, alignment
}''';

const String _gameProjection = '''{
  _type,
  _type == "wordMatchGame" => {
    "items": items[word->$_approved]{ "wordId": word->wordId, "imageUrl": image.asset->url },
    listenRound
  },
  _type == "paintingWordGame" => {
    "imageUrl": image.asset->url, artworkTitle, artist, year,
    "hotspots": hotspots[correctWord->$_approved]{ box, "correctWordId": correctWord->wordId,
      "optionWordIds": optionWords[]->[$_approved].wordId },
    storyAfter
  }
}''';

const String _chatProjection = '''{
  "id": _id, explanationLang, giuliaRole, userTask,
  "targetWordIds": targetWords[]->[$_approved].wordId,
  targetPhrases,
  "cultureNoteIds": cultureNotes[]->[$_approved]._id
}''';

String _lit(String s) => jsonEncode(s);

/// GROQ for one day. Every dereferenced child is filtered on
/// `status == "approved"` so unapproved content is dropped, never shown.
String approvedDayQuery(String regionId, int number) => '''
*[_type == "day" && $_approved && region->slug.current == ${_lit(regionId)} && number == $number][0]{
  "id": _id,
  "regionId": region->slug.current,
  number,
  explanationLang,
  theme,
  "words": words[]->[$_approved]$_wordProjection,
  "story": select(story->$_approved => story->$_storyProjection),
  "game": select(game->$_approved => game->$_gameProjection),
  "chat": select(chatScenario->$_approved => chatScenario->$_chatProjection)
}'''
    .replaceAll(RegExp(r'\s+'), ' ');

const String regionsQuery =
    '*[_type == "region" && $_approved] | order(order){ "id": slug.current, name, order, cefr, isOpen }';

class SanityContentRepository implements ContentRepository {
  /// A disk-backed [ContentCache] is a later task; tests use
  /// [InMemoryContentCache].
  SanityContentRepository({
    required this.projectId,
    required this.dataset,
    required this._client,
    required this._cache,
  });

  final String projectId;
  final String dataset;
  final http.Client _client;
  final ContentCache _cache;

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
            throw ContentUnavailable('No approved day $number for $regionId.');
          }
          return Day.fromJson(result as Map<String, dynamic>);
        },
      );

  /// Fetches, parses, and only then caches. A network error, non-200 or an
  /// unparseable body falls back to the cache; [ContentUnavailable] thrown by
  /// [parse] (an authoritative "nothing here") is not masked by the cache.
  Future<T> _query<T>(
      String key, String groq, T Function(Object? result) parse) async {
    final uri = Uri.https(
      '$projectId.apicdn.sanity.io',
      '/$apiVersion/data/query/$dataset',
      {'query': groq},
    );
    try {
      final res = await _client.get(uri);
      if (res.statusCode == 200) {
        final body = utf8.decode(res.bodyBytes);
        final value = parse((jsonDecode(body) as Map<String, dynamic>)['result']);
        await _cache.write(key, body);
        return value;
      }
    } on ContentUnavailable {
      rethrow;
    } on Object {
      // network failure or malformed response: fall through to the cache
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
