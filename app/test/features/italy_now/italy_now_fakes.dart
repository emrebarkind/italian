import 'package:viaggio/data/phrasebook_repository.dart';
import 'package:viaggio/domain/italy_now/phrasebook.dart';

/// A small in-memory phrasebook: no bundle, no network.
class FakePhrasebookRepository implements PhrasebookRepository {
  int loads = 0;

  @override
  Future<Phrasebook> load() async {
    loads++;
    return fakePhrasebook;
  }
}

final fakePhrasebook = Phrasebook.fromJson({
  'phrases': [
    {
      'id': 'p_coffee',
      'category': 'cafe_food',
      'city': null,
      'italian': 'Un caffè, per favore.',
      'english': 'An espresso, please.',
      'phonetic': 'oon kahf-FEH',
      'tags': ['coffee'],
    },
    {
      'id': 'p_help',
      'category': 'emergency_pharmacy',
      'city': null,
      'italian': 'Aiuto!',
      'english': 'Help!',
      'phonetic': 'ah-YOO-toh',
      'tags': <String>[],
    },
    {
      'id': 'p_vaporetto',
      'category': 'transit',
      'city': 'venice',
      'italian': 'Questo vaporetto va a San Marco?',
      'english': 'Does this water bus go to San Marco?',
      'phonetic': 'KWEH-stoh vah-poh-REHT-toh',
      'tags': <String>[],
    },
    {
      'id': 'p_nasone',
      'category': 'cafe_food',
      'city': 'rome',
      'italian': "Si può bere l'acqua del nasone?",
      'english': 'Can you drink the water from the nasone?',
      'phonetic': 'see pwoh BEH-reh',
      'tags': <String>[],
    },
  ],
  'tips': [
    {
      'id': 't_112',
      'city': null,
      'title': '112 for any emergency',
      'body': 'Call 112.',
    },
    {
      'id': 't_ven',
      'city': 'venice',
      'title': 'Validate before every vaporetto',
      'body': 'Tap in.',
    },
    {
      'id': 't_rome',
      'city': 'rome',
      'title': 'Drink from the nasoni',
      'body': 'Free water.',
    },
  ],
});
