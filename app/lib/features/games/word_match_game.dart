import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../domain/content/models.dart';
import '../story/narration_controller.dart';
import 'game_result.dart';
import 'game_widgets.dart';

/// "Word Match": tap a picture, then its Italian word. With `listenRound`,
/// a second round plays each word's audio and asks for it among 3 options.
class WordMatchGameView extends ConsumerStatefulWidget {
  const WordMatchGameView({
    super.key,
    required this.words,
    required this.game,
    required this.onFinished,
  });

  final List<Word> words;
  final WordMatchGame game;
  final void Function(GameResult) onFinished;

  @override
  ConsumerState<WordMatchGameView> createState() => _WordMatchGameViewState();
}

class _WordMatchGameViewState extends ConsumerState<WordMatchGameView> {
  late final Map<String, Word> _byId = {for (final w in widget.words) w.id: w};
  late final List<WordMatchItem> _items = [
    for (final i in widget.game.items)
      if (_byId.containsKey(i.wordId)) i,
  ];
  late final List<String> _wordOrder = [for (final i in _items) i.wordId]
    ..shuffle(ref.read(gameRandomProvider));
  final Map<String, int> _mistakes = {};
  final Set<String> _matched = {};
  final List<Timer> _timers = [];
  NarrationPlayer? _player;
  String? _selected;
  String? _wrongWord;

  // Listen round.
  List<WordMatchItem>? _queue;
  int _q = 0;
  List<String> _options = const [];
  String? _wrongOption;
  String? _rightOption;
  bool _finished = false;

  @override
  void initState() {
    super.initState();
    // Nothing playable (every item's word was dropped): finish rather than
    // leave the learner on an empty board.
    if (_items.isEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _finish();
      });
    }
  }

  @override
  void dispose() {
    for (final t in _timers) {
      t.cancel();
    }
    _player?.dispose();
    super.dispose();
  }

  void _later(Duration d, VoidCallback f) {
    _timers.add(
      Timer(d, () {
        if (mounted) f();
      }),
    );
  }

  void _mistake(String wordId) =>
      _mistakes[wordId] = (_mistakes[wordId] ?? 0) + 1;

  void _tapWord(String wordId) {
    final picked = _selected;
    if (picked == null || _matched.contains(wordId)) return;
    if (picked == wordId) {
      setState(() {
        _matched.add(wordId);
        _selected = null;
      });
      if (_matched.length == _items.length) _startListenOrFinish();
    } else {
      _mistake(picked);
      setState(() => _wrongWord = wordId);
      _later(
        const Duration(milliseconds: 500),
        () => setState(() => _wrongWord = null),
      );
    }
  }

  void _startListenOrFinish() {
    final queue = widget.game.listenRound
        ? [
            for (final i in _items)
              if (_byId[i.wordId]!.audioUrl != null) i,
          ]
        : <WordMatchItem>[];
    if (queue.isEmpty) return _finish();
    queue.shuffle(ref.read(gameRandomProvider));
    setState(() {
      _queue = queue;
      _q = 0;
    });
    _startQuestion();
  }

  void _startQuestion() {
    final correct = _queue![_q].wordId;
    final others = [
      for (final w in widget.words)
        if (w.id != correct) w.id,
    ]..shuffle(ref.read(gameRandomProvider));
    setState(() {
      _options = [correct, ...others.take(2)]
        ..shuffle(ref.read(gameRandomProvider));
      _wrongOption = null;
      _rightOption = null;
    });
    unawaited(_playCurrent());
  }

  Future<void> _playCurrent() async {
    final url = _byId[_queue![_q].wordId]!.audioUrl!;
    try {
      final player = _player ??= ref.read(audioPlayerFactoryProvider)();
      await player.load(url);
      await player.play();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Audio unavailable right now.')),
      );
    }
  }

  void _tapOption(String id) {
    if (_rightOption != null) return;
    final correct = _queue![_q].wordId;
    if (id == correct) {
      setState(() => _rightOption = id);
      _later(const Duration(milliseconds: 400), () {
        if (_q + 1 >= _queue!.length) {
          _finish();
        } else {
          _q++;
          _startQuestion();
        }
      });
    } else {
      _mistake(correct);
      setState(() => _wrongOption = id);
      _later(
        const Duration(milliseconds: 500),
        () => setState(() => _wrongOption = null),
      );
    }
  }

  void _finish() {
    if (_finished) return;
    _finished = true;
    widget.onFinished(
      GameResult(
        introducedWordIds: [for (final w in widget.words) w.id],
        mistakes: Map.unmodifiable(_mistakes),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_queue != null) return _buildListen(context);
    final text = Theme.of(context).textTheme;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _items.any((i) => i.imageUrl == null)
                ? 'Tap a card, then its Italian word.'
                : 'Tap a picture, then its Italian word.',
            style: text.titleMedium,
          ),
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  children: [
                    for (final i in _items)
                      _MatchTile(
                        key: ValueKey('match-image-${i.wordId}'),
                        done: _matched.contains(i.wordId),
                        selected: _selected == i.wordId,
                        onTap: () => setState(() => _selected = i.wordId),
                        child: SizedBox(
                          height: 72,
                          child: i.imageUrl == null
                              ? Center(
                                  child: Padding(
                                    padding: const EdgeInsets.all(8),
                                    child: Text(
                                      _byId[i.wordId]!.english,
                                      textAlign: TextAlign.center,
                                      style: text.titleMedium?.copyWith(
                                        fontStyle: FontStyle.italic,
                                      ),
                                    ),
                                  ),
                                )
                              : GameImage(url: i.imageUrl, aspectRatio: 16 / 9),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  children: [
                    for (final id in _wordOrder)
                      _MatchTile(
                        key: ValueKey('match-word-$id'),
                        done: _matched.contains(id),
                        wrong: _wrongWord == id,
                        onTap: () => _tapWord(id),
                        child: SizedBox(
                          height: 72,
                          child: Center(
                            child: Text(
                              [
                                if (_byId[id]!.article != null)
                                  _byId[id]!.article!,
                                _byId[id]!.italian,
                              ].join(' '),
                              textAlign: TextAlign.center,
                              style: text.titleMedium,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildListen(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Listen, then pick the word',
            textAlign: TextAlign.center,
            style: text.titleMedium,
          ),
          const SizedBox(height: 4),
          Text(
            '${_q + 1} of ${_queue!.length}',
            textAlign: TextAlign.center,
            style: text.bodySmall,
          ),
          const SizedBox(height: 16),
          Center(
            child: IconButton.filledTonal(
              key: const ValueKey('listen-replay'),
              tooltip: 'Play again',
              iconSize: 40,
              onPressed: _playCurrent,
              icon: const Icon(Icons.volume_up),
            ),
          ),
          const SizedBox(height: 16),
          for (final id in _options)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: OutlinedButton(
                key: ValueKey('listen-option-$id'),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(56),
                  backgroundColor: optionColor(
                    context,
                    wrong: _wrongOption == id,
                    right: _rightOption == id,
                  ),
                ),
                onPressed: () => _tapOption(id),
                child: Text(_byId[id]!.italian, style: text.titleMedium),
              ),
            ),
        ],
      ),
    );
  }
}

class _MatchTile extends StatelessWidget {
  const _MatchTile({
    super.key,
    required this.child,
    required this.onTap,
    this.done = false,
    this.selected = false,
    this.wrong = false,
  });

  final Widget child;
  final VoidCallback onTap;
  final bool done;
  final bool selected;
  final bool wrong;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Opacity(
        opacity: done ? .35 : 1,
        child: Material(
          color: optionColor(
            context,
            wrong: wrong,
            right: done,
            selected: selected,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(
              color: selected
                  ? Theme.of(context).colorScheme.primary
                  : Colors.black12,
              width: selected ? 2 : 1,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(onTap: done ? null : onTap, child: child),
        ),
      ),
    );
  }
}
