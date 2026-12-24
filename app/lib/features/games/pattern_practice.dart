import 'package:material_ui/material_ui.dart';

import '../../domain/content/models.dart';
import '../../domain/speech/speaking_ladder.dart';
import 'build_sentence_game.dart';
import 'fill_blank_game.dart';
import 'pattern_voice.dart';
import 'speaking_ladder.dart';

/// The index of the word to blank: the longest word, ignoring punctuation
/// (the first one on a tie).
int blankIndexFor(LessonPattern pattern) {
  final words = pattern.italian.split(' ');
  var best = 0;
  for (var i = 1; i < words.length; i++) {
    if (splitWord(words[i]).$2.length > splitWord(words[best]).$2.length) {
      best = i;
    }
  }
  return best;
}

/// After the word game: the speaking ladder, then one production game per
/// pattern, alternating fill the gap and build the sentence.
class PatternPractice extends StatefulWidget {
  const PatternPractice({
    super.key,
    required this.patterns,
    required this.distractorPool,
    required this.onDone,
    this.voice,
    this.requestMic,
    this.words = const [],
    this.onSpoken,
  });

  final List<LessonPattern> patterns;

  /// Words to offer as wrong choices in fill the gap (e.g. the day words).
  final List<String> distractorPool;
  final VoidCallback onDone;

  /// Audio and listening for the ladder; null falls back to reading,
  /// typing and self-report.
  final PatternVoice? voice;
  final Future<bool> Function()? requestMic;

  /// The day's words (exact word recordings for the model audio).
  final List<Word> words;

  /// The ladder's scored spoken answers, when it is over.
  final ValueChanged<SpeakingTally>? onSpoken;

  @override
  State<PatternPractice> createState() => _PatternPracticeState();
}

class _PatternPracticeState extends State<PatternPractice> {
  bool _drilled = false;
  int _index = 0;
  bool _wrong = false;

  void _answer(bool correct) {
    if (!correct) {
      setState(() => _wrong = true);
      return;
    }
    if (_index + 1 < widget.patterns.length) {
      setState(() {
        _index++;
        _wrong = false;
      });
    } else {
      widget.onDone();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_drilled) {
      return SpeakingLadder(
        patterns: widget.patterns,
        voice: widget.voice,
        requestMic: widget.requestMic,
        words: widget.words,
        onDone: (tally) {
          widget.onSpoken?.call(tally);
          setState(() => _drilled = true);
        },
      );
    }
    final pattern = widget.patterns[_index];
    final blank = blankIndexFor(pattern);
    final answer = splitWord(pattern.italian.split(' ')[blank]).$2;
    final game = _index.isEven
        ? FillBlankGame(
            key: ValueKey('fill-$_index'),
            pattern: pattern,
            blankIndex: blank,
            distractors: widget.distractorPool
                .where((w) => w.toLowerCase() != answer.toLowerCase())
                .take(2)
                .toList(),
            onAnswer: _answer,
          )
        : BuildSentenceGame(
            key: ValueKey('build-$_index'),
            pattern: pattern,
            onAnswer: _answer,
          );
    return Column(
      children: [
        if (_wrong)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
            child: Text(
              'Not quite. Try again.',
              key: const ValueKey('practice-wrong'),
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        Expanded(child: game),
      ],
    );
  }
}
