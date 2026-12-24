import 'package:material_ui/material_ui.dart';

import '../../domain/content/models.dart';

final RegExp _edges = RegExp(
  r"^([^\p{L}\p{N}']*)(.*?)([^\p{L}\p{N}']*)$",
  unicode: true,
);

/// The word at [index] split into leading punctuation, the word, and
/// trailing punctuation ("caffè," -> "", "caffè", ",").
(String, String, String) splitWord(String word) {
  final m = _edges.firstMatch(word)!;
  return (m[1]!, m[2]!, m[3]!);
}

/// The pattern with one word blanked; pick the missing word.
class FillBlankGame extends StatelessWidget {
  const FillBlankGame({
    super.key,
    required this.pattern,
    required this.blankIndex,
    required this.onAnswer,
    this.distractors = const [],
  });

  final LessonPattern pattern;
  final int blankIndex;
  final ValueChanged<bool> onAnswer;

  /// Wrong choices shown beside the right word.
  final List<String> distractors;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final words = pattern.italian.split(' ');
    final (lead, answer, trail) = splitWord(words[blankIndex]);
    final shown = [
      for (final (i, w) in words.indexed)
        i == blankIndex ? '${lead}____$trail' : w,
    ].join(' ');
    final options = {answer, ...distractors.where((d) => d != answer)}.toList()
      ..sort();
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text('Fill the gap', style: text.labelLarge),
        const SizedBox(height: 8),
        Text(shown, style: text.headlineSmall),
        const SizedBox(height: 4),
        Text(pattern.english, style: text.bodyMedium),
        const SizedBox(height: 20),
        for (final o in options)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: OutlinedButton(
              onPressed: () => onAnswer(o == answer),
              child: Text(o),
            ),
          ),
      ],
    );
  }
}
