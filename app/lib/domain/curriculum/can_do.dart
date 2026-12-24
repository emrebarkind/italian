import 'cefr.dart';

/// What a learner can do in Italian at the end of each level (spec §2).
const _canDo = <Cefr, List<String>>{
  Cefr.a0: [
    'Greet people and say goodbye.',
    'Say your name and ask someone theirs.',
    'Count to twenty and ask how much something is.',
    'Ask and answer very simple questions.',
  ],
  Cefr.a1: [
    'Introduce yourself and your family.',
    'Describe your daily habits.',
    'Ask and answer simple questions.',
  ],
  Cefr.a2: [
    'Tell what you did yesterday or last summer.',
    'Describe people, places and things you like.',
    'Talk about how things used to be.',
  ],
  Cefr.b1: [
    'Talk about plans and what you would do.',
    'Give and explain your opinion.',
    'Tell a story and describe how you felt.',
  ],
};

/// The can-do goals for [level]; B2 has no list yet and reuses B1's.
List<String> canDoFor(Cefr level) => _canDo[level] ?? _canDo[Cefr.b1]!;
