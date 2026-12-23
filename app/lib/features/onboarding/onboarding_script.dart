import '../../domain/user/trip_countdown.dart';
import 'level_test.dart';

/// One thing Gatto says. [audioAssetKey] is reserved for pre-recorded audio.
class ScriptLine {
  const ScriptLine(this.id, this.text, {this.audioAssetKey});

  final String id;
  final String text;
  final String? audioAssetKey;
}

class Choice {
  const Choice(this.id, this.label);
  final String id;
  final String label;
}

const maxInterests = 4;

const pathChoices = <Choice>[
  Choice('trip', "I'm going to Italy"),
  Choice('general', 'I just love Italian'),
];

/// Trip cities, multi-select (at least one). Labels come from the domain so
/// the plan headline names them the same way.
final cityChoices = <Choice>[
  for (final e in tripCityNames.entries) Choice(e.key, e.value),
];

const fearChoices = <Choice>[
  Choice('freeze_ordering', 'Freezing when I order'),
  Choice('fast_replies', 'Not understanding fast replies'),
  Choice('being_rude', 'Sounding rude'),
  Choice('emergencies', 'Emergencies'),
];

const reasonChoices = <Choice>[
  Choice('travel', 'Travel'),
  Choice('food', 'Food'),
  Choice('art', 'Art'),
  Choice('work', 'Work'),
  Choice('someone_special', 'Someone special'),
  Choice('moving', 'Moving to Italy'),
  Choice('other', 'Other'),
];

const interestChoices = <Choice>[
  Choice('food', 'Food'),
  Choice('art', 'Art'),
  Choice('history', 'History'),
  Choice('music', 'Music'),
  Choice('nature', 'Nature'),
  Choice('fashion', 'Fashion'),
  Choice('cinema', 'Cinema'),
  Choice('football', 'Football'),
];

const minuteChoices = <int>[5, 10, 15];

const _commitment = {5: 'Casual', 10: 'Regular', 15: 'Serious'};

/// "10 min · Regular": the daily minutes with a commitment label.
String minuteLabel(int minutes) => _commitment[minutes] == null
    ? '$minutes min'
    : '$minutes min · ${_commitment[minutes]}';

const selfLevelChoices = <Choice>[
  Choice('beginner', 'Complete beginner — starting from zero'),
  Choice('few_words', 'I know a few words'),
  Choice('rusty', 'Rusty — studied before'),
];

/// Reminder times as "HH:mm".
const reminderChoices = <String>['08:00', '12:30', '19:00', '21:00'];

const greeting = ScriptLine(
  'greeting',
  "Ciao! I'm Gatto. I'll get you speaking real Italian — starting with your trip. What's your name?",
);
const askPath = ScriptLine(
  'path',
  'Are you heading to Italy soon, or learning Italian for the love of it?',
);
const askReason = ScriptLine('reason', 'What brings you to Italian?');
const askCities = ScriptLine(
  'cities',
  'Where are you going? Pick every stop on your trip.',
);
const askTripDate = ScriptLine('trip_date', 'When does your trip start?');
const askFear = ScriptLine(
  'fear',
  'What worries you most about speaking Italian there?',
);
const micPriming = ScriptLine(
  'mic_priming',
  "Let's practise right now: a 60-second order at a bar in Rome. Speaking "
      'out loud is what makes Italian stick, so I will ask for your '
      'microphone. You will use it to talk with me in your lessons too.',
);
const cafeIntro = ScriptLine(
  'cafe_intro',
  "You're at a busy bar in Rome and the barista looks up. Andiamo!",
);
const askInterests = ScriptLine(
  'interests',
  'Dai, tell me what you love. Pick up to $maxInterests and I will build your trip around them.',
);
const askSelfLevel = ScriptLine(
  'self_level',
  'How much Italian do you know already?',
);
const askLevel = ScriptLine(
  'level',
  "Let's see which words you already know. Careful: a few are invented, and they only look Italian!",
);
const askMinutes = ScriptLine(
  'minutes',
  'How much time can you give me each day?',
);
const askReminder = ScriptLine('reminder', 'When should I nudge you?');
const startRome = ScriptLine('rome', 'We start in Rome.');

/// Gatto's reaction to the level test, said before the next question.
ScriptLine levelResult(Cefr level) => level == Cefr.a0
    ? const ScriptLine(
        'level_result',
        "Perfetto, a fresh start! We'll begin with the very first words.",
      )
    : ScriptLine(
        'level_result',
        'Ottimo! You already know some Italian, about ${level.name.toUpperCase()}.',
      );
const skipAhead = ScriptLine(
  'skip',
  'Further regions are coming soon — you can breeze through Rome.',
);

ScriptLine planLine({required List<String> cities, required int? daysUntil}) =>
    ScriptLine('plan', planHeadline(cities: cities, daysUntil: daysUntil));

ScriptLine nicePlan(String name) =>
    ScriptLine('hello', 'Piacere, $name! Lovely to meet you.');

const winLine = ScriptLine('win', 'You just ordered in Italian!');
