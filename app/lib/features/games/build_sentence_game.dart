import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../../domain/content/models.dart';

/// Build the pattern from shuffled word tiles (split on spaces, so
/// punctuation stays on its word). Check answers whether the order is right.
class BuildSentenceGame extends StatefulWidget {
  const BuildSentenceGame({
    super.key,
    required this.pattern,
    required this.onAnswer,
    this.random,
  });

  final LessonPattern pattern;
  final ValueChanged<bool> onAnswer;

  /// Seeds the shuffle; tests pass a fixed one.
  final Random? random;

  @override
  State<BuildSentenceGame> createState() => _BuildSentenceGameState();
}

class _BuildSentenceGameState extends State<BuildSentenceGame> {
  late final List<String> _words = widget.pattern.italian.split(' ');
  late final List<int> _pool;
  final _picked = <int>[];

  @override
  void initState() {
    super.initState();
    final order = List<int>.generate(_words.length, (i) => i);
    // Never show the answer already in order (when there is a choice).
    final random = widget.random ?? Random();
    do {
      order.shuffle(random);
    } while (_words.length > 1 && _isSorted(order));
    _pool = order;
  }

  static bool _isSorted(List<int> xs) {
    for (var i = 1; i < xs.length; i++) {
      if (xs[i] < xs[i - 1]) return false;
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text('Build the sentence', style: text.labelLarge),
        const SizedBox(height: 8),
        Text(widget.pattern.english, style: text.titleLarge),
        const SizedBox(height: 16),
        Container(
          constraints: const BoxConstraints(minHeight: 56),
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            border: Border.all(color: Theme.of(context).colorScheme.outline),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (slot, i) in _picked.indexed)
                InputChip(
                  key: ValueKey('answer-$slot'),
                  label: Text(_words[i]),
                  onPressed: () => setState(() => _picked.removeAt(slot)),
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final i in _pool)
              if (!_picked.contains(i))
                ActionChip(
                  key: ValueKey('tile-${_words[i]}'),
                  label: Text(_words[i]),
                  onPressed: () => setState(() => _picked.add(i)),
                ),
          ],
        ),
        const SizedBox(height: 20),
        FilledButton(
          onPressed: _picked.length == _words.length
              ? () => widget.onAnswer(
                  _picked.map((i) => _words[i]).join(' ') ==
                      widget.pattern.italian,
                )
              : null,
          child: const Text('Check'),
        ),
      ],
    );
  }
}
