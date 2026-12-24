import 'package:material_ui/material_ui.dart';

import '../../domain/content/models.dart';

/// For each pattern: repeat it while you see it, then build it yourself
/// from the English. With [voice], "Say it" moves on (spoken out loud, not
/// scored yet); without it, type the sentence and Check.
class PatternDrill extends StatefulWidget {
  const PatternDrill({
    super.key,
    required this.patterns,
    required this.voice,
    required this.onDone,
  });

  final List<LessonPattern> patterns;
  final bool voice;
  final VoidCallback onDone;

  @override
  State<PatternDrill> createState() => _PatternDrillState();
}

/// Lower case, no punctuation, single spaces: "Piacere!" == "piacere".
String normalizeAnswer(String s) => s
    .toLowerCase()
    .replaceAll(RegExp(r"[^\p{L}\p{N}' ]", unicode: true), ' ')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

class _PatternDrillState extends State<PatternDrill> {
  final _input = TextEditingController();
  int _index = 0;
  bool _yourTurn = false;
  bool _wrong = false;
  bool _done = false;

  LessonPattern get _pattern => widget.patterns[_index];

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  void _next() {
    setState(() {
      _wrong = false;
      _input.clear();
      if (!_yourTurn) {
        _yourTurn = true;
      } else if (_index + 1 < widget.patterns.length) {
        _index++;
        _yourTurn = false;
      } else {
        _done = true;
      }
    });
    if (_done) widget.onDone();
  }

  void _check() {
    if (normalizeAnswer(_input.text) == normalizeAnswer(_pattern.italian)) {
      _next();
    } else {
      setState(() => _wrong = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_done || widget.patterns.isEmpty) return const SizedBox.shrink();
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text(
          '${_index + 1} / ${widget.patterns.length} · '
          '${_yourTurn ? 'Your turn' : 'Repeat'}',
          style: text.labelLarge,
        ),
        const SizedBox(height: 12),
        if (!_yourTurn) ...[
          Text(_pattern.italian, style: text.headlineSmall),
          const SizedBox(height: 4),
        ],
        Text(_pattern.english, style: text.titleMedium),
        const SizedBox(height: 20),
        if (widget.voice) ...[
          FilledButton.icon(
            onPressed: _next,
            icon: const Icon(Icons.mic_none),
            label: const Text('Say it'),
          ),
          const SizedBox(height: 6),
          Text(
            'Say it out loud. Nothing is recorded.',
            textAlign: TextAlign.center,
            style: text.bodySmall,
          ),
        ] else ...[
          TextField(
            key: const ValueKey('drill-input'),
            controller: _input,
            textCapitalization: TextCapitalization.sentences,
            onSubmitted: (_) => _check(),
            decoration: const InputDecoration(
              hintText: 'Type it in Italian',
              border: OutlineInputBorder(),
            ),
          ),
          if (_wrong) ...[
            const SizedBox(height: 8),
            Text(
              'Almost. It is: ${_pattern.italian}',
              key: const ValueKey('drill-wrong'),
              style: TextStyle(color: scheme.error),
            ),
          ],
          const SizedBox(height: 12),
          if (_wrong)
            FilledButton(onPressed: _next, child: const Text('Next'))
          else
            FilledButton(onPressed: _check, child: const Text('Check')),
        ],
      ],
    );
  }
}
