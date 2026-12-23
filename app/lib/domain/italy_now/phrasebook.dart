import 'package:meta/meta.dart';

enum PhraseCategory {
  cafeFood('cafe_food', 'Café & Food'),
  transit('transit', 'Trains & Transit'),
  directions('directions', 'Directions'),
  shopping('shopping', 'Shopping'),
  emergencyPharmacy('emergency_pharmacy', 'Emergency & Pharmacy'),
  politenessTipping('politeness_tipping', 'Politeness & Tipping');

  const PhraseCategory(this.id, this.label);

  /// The id used in `phrasebook.json`.
  final String id;
  final String label;

  static PhraseCategory fromId(String id) =>
      values.firstWhere((c) => c.id == id);
}

@immutable
class SurvivalPhrase {
  const SurvivalPhrase({
    required this.id,
    required this.category,
    required this.city,
    required this.italian,
    required this.english,
    required this.phonetic,
    this.tags = const [],
  });

  factory SurvivalPhrase.fromJson(Map<String, dynamic> j) => SurvivalPhrase(
    id: j['id'] as String,
    category: PhraseCategory.fromId(j['category'] as String),
    city: j['city'] as String?,
    italian: j['italian'] as String,
    english: j['english'] as String,
    phonetic: j['phonetic'] as String,
    tags: List<String>.from((j['tags'] as List?) ?? const []),
  );

  final String id;
  final PhraseCategory category;

  /// Null for phrases that work everywhere; otherwise a city slug.
  final String? city;
  final String italian;
  final String english;
  final String phonetic;
  final List<String> tags;
}

@immutable
class CulturalTip {
  const CulturalTip({
    required this.id,
    required this.city,
    required this.title,
    required this.body,
  });

  factory CulturalTip.fromJson(Map<String, dynamic> j) => CulturalTip(
    id: j['id'] as String,
    city: j['city'] as String?,
    title: j['title'] as String,
    body: j['body'] as String,
  );

  final String id;
  final String? city;
  final String title;
  final String body;
}

@immutable
class Phrasebook {
  const Phrasebook({required this.phrases, required this.tips});

  factory Phrasebook.fromJson(Map<String, dynamic> j) => Phrasebook(
    phrases: [
      for (final p in j['phrases'] as List)
        SurvivalPhrase.fromJson(p as Map<String, dynamic>),
    ],
    tips: [
      for (final t in j['tips'] as List)
        CulturalTip.fromJson(t as Map<String, dynamic>),
    ],
  );

  final List<SurvivalPhrase> phrases;
  final List<CulturalTip> tips;
}

const _folds = {
  'à': 'a', 'á': 'a', 'â': 'a', 'ä': 'a', //
  'è': 'e', 'é': 'e', 'ê': 'e', 'ë': 'e', //
  'ì': 'i', 'í': 'i', 'î': 'i', 'ï': 'i', //
  'ò': 'o', 'ó': 'o', 'ô': 'o', 'ö': 'o', //
  'ù': 'u', 'ú': 'u', 'û': 'u', 'ü': 'u', //
  'ç': 'c', '’': "'",
};

/// Lower case without accents, so "caffe" finds "caffè".
String foldForSearch(String s) {
  final b = StringBuffer();
  for (final ch in s.toLowerCase().split('')) {
    b.write(_folds[ch] ?? ch);
  }
  return b.toString();
}

bool _inCities(String? city, Set<String> cities) =>
    city == null || cities.isEmpty || cities.contains(city);

/// Phrases matching every given filter. Universal phrases (no city) always
/// pass the city filter; an empty [cities] set means every city.
List<SurvivalPhrase> filterPhrases({
  required List<SurvivalPhrase> phrases,
  String query = '',
  PhraseCategory? category,
  Set<String> cities = const {},
}) {
  final q = foldForSearch(query.trim());
  return [
    for (final p in phrases)
      if ((category == null || p.category == category) &&
          _inCities(p.city, cities) &&
          (q.isEmpty ||
              [
                p.italian,
                p.english,
                p.phonetic,
                ...p.tags,
              ].any((f) => foldForSearch(f).contains(q))))
        p,
  ];
}

List<CulturalTip> filterTips({
  required List<CulturalTip> tips,
  Set<String> cities = const {},
}) => [
  for (final t in tips)
    if (_inCities(t.city, cities)) t,
];
