import 'package:meta/meta.dart';

/// Fractions (0..1) of an image's width/height. Pure-Dart stand-in for Rect.
@immutable
class HotspotBox {
  const HotspotBox({
    required this.x,
    required this.y,
    required this.w,
    required this.h,
  });

  factory HotspotBox.fromJson(Map<String, dynamic> json) => HotspotBox(
    x: (json['x'] as num).toDouble(),
    y: (json['y'] as num).toDouble(),
    w: (json['w'] as num).toDouble(),
    h: (json['h'] as num).toDouble(),
  );

  final double x;
  final double y;
  final double w;
  final double h;
}

@immutable
class Region {
  const Region({
    required this.id,
    required this.name,
    required this.order,
    required this.cefr,
    required this.isOpen,
  });

  factory Region.fromJson(Map<String, dynamic> json) => Region(
    id: json['id'] as String,
    name: json['name'] as String,
    order: (json['order'] as num).toInt(),
    cefr: json['cefr'] as String,
    isOpen: json['isOpen'] as bool? ?? false,
  );

  final String id;
  final String name;
  final int order;
  final String cefr;
  final bool isOpen;
}

@immutable
class Word {
  const Word({
    required this.id,
    required this.italian,
    required this.english,
    required this.partOfSpeech,
    required this.ipa,
    required this.exampleIt,
    required this.exampleEn,
    this.article,
    this.audioUrl,
    this.imageUrl,
    this.explanationLang = 'en',
  });

  factory Word.fromJson(Map<String, dynamic> json) => Word(
    id: json['id'] as String,
    italian: json['italian'] as String,
    article: json['article'] as String?,
    english: json['english'] as String,
    partOfSpeech: json['partOfSpeech'] as String,
    ipa: json['ipa'] as String,
    exampleIt: json['exampleIt'] as String,
    exampleEn: json['exampleEn'] as String,
    audioUrl: json['audioUrl'] as String?,
    imageUrl: json['imageUrl'] as String?,
    explanationLang: json['explanationLang'] as String? ?? 'en',
  );

  final String id;
  final String italian;
  final String? article;
  final String english;
  final String partOfSpeech;
  final String ipa;
  final String exampleIt;
  final String exampleEn;
  final String? audioUrl;
  final String? imageUrl;
  final String explanationLang;
}

typedef AlignmentPoint = ({int charStart, double startSec});

/// One story sentence as read and its English, written by the editor.
typedef StorySentence = ({String italian, String english});

@immutable
class Story {
  const Story({
    required this.id,
    required this.title,
    required this.category,
    required this.body,
    this.coverUrl,
    this.translationEn,
    this.audioUrl,
    this.alignment,
    this.explanationLang = 'en',
    this.sentences = const [],
  });

  factory Story.fromJson(Map<String, dynamic> json) => Story(
    id: json['id'] as String,
    title: json['title'] as String,
    category: json['category'] as String,
    coverUrl: json['coverUrl'] as String?,
    body: json['body'] as String,
    translationEn: json['translationEn'] as String?,
    explanationLang: json['explanationLang'] as String? ?? 'en',
    audioUrl: json['audioUrl'] as String?,
    alignment: (json['alignment'] as List?)
        ?.cast<Map<String, dynamic>>()
        .map<AlignmentPoint>(
          (a) => (
            charStart: (a['charStart'] as num).toInt(),
            startSec: (a['startSec'] as num).toDouble(),
          ),
        )
        .toList(growable: false),
    sentences: [
      for (final s in (json['sentences'] as List?) ?? const [])
        if (s case {'italian': final String it, 'english': final String en}
            when it.trim().isNotEmpty && en.trim().isNotEmpty)
          (italian: it, english: en),
    ],
  );

  final String id;
  final String title;
  final String category;
  final String? coverUrl;
  final String body;
  final String? translationEn;

  /// Per-sentence English for the sentence help's Translate. Empty when the
  /// editor wrote none.
  final List<StorySentence> sentences;
  final String? audioUrl;
  final String explanationLang;

  /// ElevenLabs character timestamps (start of each aligned chunk).
  final List<AlignmentPoint>? alignment;
}

/// [imageUrl] is null when the editor attached no image: the game then shows
/// a text-only card (the English meaning) instead of a picture.
typedef WordMatchItem = ({String wordId, String? imageUrl});
typedef PaintingHotspot = ({
  HotspotBox box,
  String correctWordId,
  List<String> optionWordIds,
});

@immutable
sealed class Game {
  const Game();

  factory Game.fromJson(Map<String, dynamic> json) {
    switch (json['_type']) {
      case 'wordMatchGame':
        return WordMatchGame.fromJson(json);
      case 'paintingWordGame':
        return PaintingWordGame.fromJson(json);
      default:
        throw FormatException('Unknown game type: ${json['_type']}');
    }
  }
}

@immutable
final class WordMatchGame extends Game {
  const WordMatchGame({required this.items, required this.listenRound});

  factory WordMatchGame.fromJson(Map<String, dynamic> json) => WordMatchGame(
    items: ((json['items'] as List?) ?? const [])
        .cast<Map<String, dynamic>>()
        .map<WordMatchItem>(
          (i) => (
            wordId: i['wordId'] as String,
            imageUrl: i['imageUrl'] as String?,
          ),
        )
        .toList(growable: false),
    listenRound: json['listenRound'] as bool? ?? false,
  );

  final List<WordMatchItem> items;
  final bool listenRound;
}

@immutable
final class PaintingWordGame extends Game {
  const PaintingWordGame({
    required this.imageUrl,
    required this.artworkTitle,
    required this.artist,
    required this.year,
    required this.hotspots,
    this.storyAfter,
  });

  factory PaintingWordGame.fromJson(Map<String, dynamic> json) =>
      PaintingWordGame(
        imageUrl: json['imageUrl'] as String,
        artworkTitle: json['artworkTitle'] as String,
        artist: json['artist'] as String,
        year: json['year'].toString(),
        hotspots: ((json['hotspots'] as List?) ?? const [])
            .cast<Map<String, dynamic>>()
            .map<PaintingHotspot>(
              (h) => (
                box: HotspotBox.fromJson(h['box'] as Map<String, dynamic>),
                correctWordId: h['correctWordId'] as String,
                optionWordIds: _strings(h['optionWordIds']),
              ),
            )
            .toList(growable: false),
        storyAfter: json['storyAfter'] as String?,
      );

  final String imageUrl;
  final String artworkTitle;
  final String artist;
  final String year;
  final List<PaintingHotspot> hotspots;

  /// Short text shown after the game completes.
  final String? storyAfter;
}

@immutable
class ChatScenario {
  const ChatScenario({
    required this.id,
    required this.giuliaRole,
    required this.userTask,
    required this.targetWordIds,
    required this.targetPhrases,
    required this.cultureNoteIds,
    this.explanationLang = 'en',
  });

  factory ChatScenario.fromJson(Map<String, dynamic> json) => ChatScenario(
    id: json['id'] as String,
    giuliaRole: json['giuliaRole'] as String,
    userTask: json['userTask'] as String,
    targetWordIds: _strings(json['targetWordIds']),
    targetPhrases: _strings(json['targetPhrases']),
    cultureNoteIds: _strings(json['cultureNoteIds']),
    explanationLang: json['explanationLang'] as String? ?? 'en',
  );

  final String id;
  final String giuliaRole;
  final String userTask;
  final List<String> targetWordIds;
  final List<String> targetPhrases;
  final List<String> cultureNoteIds;
  final String explanationLang;
}

/// A painting game without its painting cannot be played: treat it like an
/// unapproved game, so the day shows as "not ready yet".
Game? _readyGame(Map<String, dynamic>? json) =>
    _isPlayable(json) ? Game.fromJson(json!) : null;

bool _isPlayable(Map<String, dynamic>? json) =>
    json != null &&
    !(json['_type'] == 'paintingWordGame' && json['imageUrl'] == null);

/// Null elements (a dangling or unapproved reference) are skipped.
List<String> _strings(Object? v) =>
    List.unmodifiable((v as List?)?.whereType<String>() ?? const <String>[]);

/// A useful sentence a day teaches, with its English.
@immutable
class LessonPattern {
  const LessonPattern({
    required this.italian,
    required this.english,
    this.variant,
  });

  /// Reads one `patterns[]` entry; null when a half is missing.
  static LessonPattern? fromJson(Object? json) {
    if (json is! Map<String, dynamic>) return null;
    final it = json['italian'];
    final en = json['english'];
    if (it is! String || en is! String) return null;
    final vIt = json['variantItalian'];
    final vEn = json['variantEnglish'];
    final hasVariant =
        vIt is String &&
        vEn is String &&
        vIt.trim().isNotEmpty &&
        vEn.trim().isNotEmpty;
    return LessonPattern(
      italian: it,
      english: en,
      variant: hasVariant ? LessonPattern(italian: vIt, english: vEn) : null,
    );
  }

  final String italian;
  final String english;

  /// The same pattern with one part changed ("Vorrei un cornetto."), from
  /// the editor, for the "Make it yours" rung. Null when there is none.
  final LessonPattern? variant;
}

/// The Notice step: a question about the story, then the rule.
@immutable
class Notice {
  const Notice({required this.question, required this.rule});
  final String question;
  final String rule;
}

/// A day of the course. [story], [game] and [chat] are null when the
/// referenced document is not editor-approved (the query drops it).
@immutable
class Day {
  const Day({
    required this.id,
    required this.regionId,
    required this.number,
    required this.theme,
    required this.words,
    this.story,
    this.game,
    this.chat,
    this.explanationLang = 'en',
    this.grammarFocus,
    this.notice,
    this.bridge,
    this.patterns = const [],
    this.conceptIds = const [],
  });

  factory Day.fromJson(Map<String, dynamic> json) => Day(
    id: json['id'] as String,
    regionId: json['regionId'] as String,
    number: (json['number'] as num).toInt(),
    theme: json['theme'] as String,
    explanationLang: json['explanationLang'] as String? ?? 'en',
    words: ((json['words'] as List?) ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(Word.fromJson)
        .toList(growable: false),
    story: json['story'] == null
        ? null
        : Story.fromJson(json['story'] as Map<String, dynamic>),
    game: _readyGame(json['game'] as Map<String, dynamic>?),
    chat: json['chat'] == null
        ? null
        : ChatScenario.fromJson(json['chat'] as Map<String, dynamic>),
    grammarFocus: json['grammarFocus'] as String?,
    conceptIds: _strings(json['conceptIds']),
    notice: _notice(json),
    bridge: switch (json['bridge']) {
      final String b when b.trim().isNotEmpty => b.trim(),
      _ => null,
    },
    patterns: [
      for (final p in (json['patterns'] as List?) ?? const [])
        ?LessonPattern.fromJson(p),
    ],
  );

  /// Null unless both halves are present (older content has neither).
  static Notice? _notice(Map<String, dynamic> json) {
    final q = json['noticeQuestion'] as String?;
    final r = json['noticeRule'] as String?;
    if (q == null || r == null || q.trim().isEmpty || r.trim().isEmpty) {
      return null;
    }
    return Notice(question: q, rule: r);
  }

  final String id;
  final String regionId;
  final int number;
  final String theme;
  final List<Word> words;
  final Story? story;
  final Game? game;
  final ChatScenario? chat;
  final String explanationLang;

  /// The day's one grammar point; null for content made before it existed.
  final String? grammarFocus;
  final Notice? notice;

  /// What Gatto says at the top of Notice: today's grammar linked to
  /// something the learner knows in English. Null when the editor wrote none.
  final String? bridge;
  final List<LessonPattern> patterns;

  /// Approved concepts the day teaches (knowledge-graph ids).
  final List<String> conceptIds;
}

/// One stop on the Course path: a day, without its lesson content.
@immutable
class CourseStop {
  const CourseStop({
    required this.number,
    required this.theme,
    required this.hasNotice,
    required this.lessonReady,
    required this.hasScene,
    this.goalEn,
    this.sample,
  });

  /// Reads one row of the course query, where `story`, `game` and `scene`
  /// are null unless the referenced document is editor-approved.
  factory CourseStop.fromJson(Map<String, dynamic> json) => CourseStop(
    number: (json['number'] as num).toInt(),
    theme: json['theme'] as String,
    goalEn: switch (json['goalEn']) {
      final String g when g.trim().isNotEmpty => g.trim(),
      _ => null,
    },
    sample: LessonPattern.fromJson(json['sample']),
    hasNotice: Day._notice(json) != null,
    lessonReady:
        json['story'] != null &&
        _isPlayable(json['game'] as Map<String, dynamic>?),
    hasScene: json['scene'] != null,
  );

  final int number;
  final String theme;

  /// The English can-do sentence; null when the editor wrote none.
  final String? goalEn;

  /// The day's first pattern.
  final LessonPattern? sample;

  /// Whether the day's lesson has a Notice step (the same rule as [Day]).
  final bool hasNotice;

  /// Story and game are both approved, so the lesson can be taken.
  final bool lessonReady;

  /// The day's chat scenario is approved.
  final bool hasScene;
}
