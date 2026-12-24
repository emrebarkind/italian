import '../../domain/user/learning_goal.dart';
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

final goalChoices = <Choice>[
  for (final g in LearningGoal.values) Choice(g.id, g.label),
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
  "Ciao! I'm Gatto. I'll teach you real Italian, step by step, through Italy's art, food and everyday life. What's your name?",
);
const askGoal = ScriptLine('goal', 'Why are you learning Italian?');
const micPriming = ScriptLine(
  'mic_priming',
  "Let's say your first Italian sentences right now: a 60-second hello with "
      'me. Speaking out loud is what makes Italian stick, so I will ask for '
      'your microphone. You will use it in your lessons too.',
);
const sceneIntro = ScriptLine(
  'scene_intro',
  "Gatto waves a paw. Let's meet in Italian!",
);
const askInterests = ScriptLine(
  'interests',
  'Dai, tell me what you love. Pick up to $maxInterests and I will bring them into your stories and chats.',
);
const askSelfLevel = ScriptLine(
  'self_level',
  'How much Italian do you know already?',
);
const askLevel = ScriptLine(
  'level',
  "Let's see which words you already know. Careful: a few are invented, and they only look Italian!",
);
const askGrammar = ScriptLine(
  'grammar',
  'Two quick ones about grammar. Pick the word that fits.',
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

ScriptLine nicePlan(String name) =>
    ScriptLine('hello', 'Piacere, $name! Lovely to meet you.');

const winLine = ScriptLine('win', 'You just introduced yourself in Italian!');
