import 'package:flutter_test/flutter_test.dart';
import 'package:viaggio/domain/italy_now/phrasebook.dart';

void main() {
  final book = Phrasebook.fromJson({
    'phrases': [
      {
        'id': 'p_coffee',
        'category': 'cafe_food',
        'city': null,
        'italian': 'Un caffè, per favore.',
        'english': 'An espresso, please.',
        'phonetic': 'oon kahf-FEH, pehr fah-VOH-reh',
        'tags': ['coffee', 'bar'],
      },
      {
        'id': 'p_why',
        'category': 'directions',
        'city': null,
        'italian': 'Perché è chiuso?',
        'english': 'Why is it closed?',
        'phonetic': 'pehr-KEH eh KYOO-zoh',
        'tags': <String>[],
      },
      {
        'id': 'p_vaporetto',
        'category': 'transit',
        'city': 'venice',
        'italian': 'Questo vaporetto va a San Marco?',
        'english': 'Does this water bus go to San Marco?',
        'phonetic': 'KWEH-stoh vah-poh-REHT-toh vah ah sahn MAHR-koh',
        'tags': ['boat'],
      },
      {
        'id': 'p_nasone',
        'category': 'cafe_food',
        'city': 'rome',
        'italian': "L'acqua del nasone è buona?",
        'english': 'Is the water from the fountain good?',
        'phonetic': 'LAHK-kwah dehl nah-ZOH-neh eh BWOH-nah',
        'tags': ['water'],
      },
    ],
    'tips': [
      {'id': 't_112', 'city': null, 'title': '112', 'body': 'Call 112.'},
      {'id': 't_vap', 'city': 'venice', 'title': 'Validate', 'body': 'Tap in.'},
      {'id': 't_nas', 'city': 'rome', 'title': 'Nasoni', 'body': 'Drink.'},
    ],
  });

  List<String> ids(List<SurvivalPhrase> p) => [for (final x in p) x.id];

  test('parses phrases, categories and tips', () {
    expect(book.phrases, hasLength(4));
    expect(book.phrases.first.category, PhraseCategory.cafeFood);
    expect(book.phrases.first.city, isNull);
    expect(book.phrases[2].city, 'venice');
    expect(book.phrases.first.tags, ['coffee', 'bar']);
    expect(book.tips.map((t) => t.id), ['t_112', 't_vap', 't_nas']);
  });

  test('category labels', () {
    expect(PhraseCategory.values.map((c) => c.label), [
      'Café & Food',
      'Trains & Transit',
      'Directions',
      'Shopping',
      'Emergency & Pharmacy',
      'Politeness & Tipping',
    ]);
    expect(
      PhraseCategory.fromId('emergency_pharmacy'),
      PhraseCategory.emergencyPharmacy,
    );
  });

  test('search ignores case and accents', () {
    expect(ids(filterPhrases(phrases: book.phrases, query: 'CAFFE')), [
      'p_coffee',
    ]);
    expect(ids(filterPhrases(phrases: book.phrases, query: 'perche')), [
      'p_why',
    ]);
    expect(ids(filterPhrases(phrases: book.phrases, query: 'Perché')), [
      'p_why',
    ]);
  });

  test('search matches english, phonetic and tags', () {
    expect(ids(filterPhrases(phrases: book.phrases, query: 'closed')), [
      'p_why',
    ]);
    expect(ids(filterPhrases(phrases: book.phrases, query: 'kahf')), [
      'p_coffee',
    ]);
    expect(ids(filterPhrases(phrases: book.phrases, query: 'boat')), [
      'p_vaporetto',
    ]);
    expect(filterPhrases(phrases: book.phrases, query: '  '), hasLength(4));
  });

  test('category filter', () {
    expect(
      ids(
        filterPhrases(phrases: book.phrases, category: PhraseCategory.cafeFood),
      ),
      ['p_coffee', 'p_nasone'],
    );
  });

  test('cities: universal always, city items only for selected cities', () {
    expect(ids(filterPhrases(phrases: book.phrases, cities: {'venice'})), [
      'p_coffee',
      'p_why',
      'p_vaporetto',
    ]);
    expect(ids(filterPhrases(phrases: book.phrases, cities: {'florence'})), [
      'p_coffee',
      'p_why',
    ]);
    expect(filterPhrases(phrases: book.phrases), hasLength(4));
    expect(filterTips(tips: book.tips, cities: {'rome'}).map((t) => t.id), [
      't_112',
      't_nas',
    ]);
    expect(filterTips(tips: book.tips), hasLength(3));
  });

  test('filters combine', () {
    expect(
      ids(
        filterPhrases(
          phrases: book.phrases,
          query: 'acqua',
          category: PhraseCategory.cafeFood,
          cities: {'venice'},
        ),
      ),
      isEmpty,
    );
  });
}
