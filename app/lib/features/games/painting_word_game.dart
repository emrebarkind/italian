import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../domain/content/models.dart';
import 'game_result.dart';
import 'game_widgets.dart';

/// "Word in the Painting": a highlighted area of an artwork, pick the Italian
/// word for it. After the last correct answer the artwork's story opens.
class PaintingWordGameView extends ConsumerStatefulWidget {
  const PaintingWordGameView({
    super.key,
    required this.words,
    required this.game,
    required this.onFinished,
  });

  final List<Word> words;
  final PaintingWordGame game;
  final void Function(GameResult) onFinished;

  @override
  ConsumerState<PaintingWordGameView> createState() =>
      _PaintingWordGameViewState();
}

class _PaintingWordGameViewState extends ConsumerState<PaintingWordGameView> {
  late final Map<String, Word> _byId = {for (final w in widget.words) w.id: w};
  late final List<List<String>> _options = [
    for (final h in widget.game.hotspots)
      [
        h.correctWordId,
        ...{
          for (final id in h.optionWordIds)
            if (id != h.correctWordId && _byId.containsKey(id)) id,
        }.take(2),
      ]..shuffle(ref.read(gameRandomProvider)),
  ];
  final Map<String, int> _mistakes = {};
  Timer? _timer;
  int _index = 0;
  String? _wrong;

  bool get _done => _index >= widget.game.hotspots.length;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _pick(String id) {
    final hotspot = widget.game.hotspots[_index];
    if (id == hotspot.correctWordId) {
      _timer?.cancel();
      setState(() {
        _index++;
        _wrong = null;
      });
    } else {
      _mistakes[hotspot.correctWordId] =
          (_mistakes[hotspot.correctWordId] ?? 0) + 1;
      setState(() => _wrong = id);
      _timer?.cancel();
      _timer = Timer(const Duration(milliseconds: 500), () {
        if (mounted) setState(() => _wrong = null);
      });
    }
  }

  void _finish() => widget.onFinished(
    GameResult(
      introducedWordIds: [for (final w in widget.words) w.id],
      mistakes: Map.unmodifiable(_mistakes),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final game = widget.game;
    final text = Theme.of(context).textTheme;
    final accent = Theme.of(context).colorScheme.primary;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Stack(
              children: [
                GameImage(url: game.imageUrl, fitWidth: true),
                if (!_done)
                  Positioned.fill(
                    child: LayoutBuilder(
                      builder: (_, c) {
                        final b = game.hotspots[_index].box;
                        return Stack(
                          children: [
                            Positioned(
                              left: b.x * c.maxWidth,
                              top: b.y * c.maxHeight,
                              width: b.w * c.maxWidth,
                              height: b.h * c.maxHeight,
                              child: DecoratedBox(
                                key: const ValueKey('hotspot-box'),
                                decoration: BoxDecoration(
                                  color: accent.withValues(alpha: .18),
                                  border: Border.all(color: accent, width: 3),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          if (!_done) ...[
            Text(
              'What is the highlighted part called in Italian?',
              style: text.titleMedium,
            ),
            const SizedBox(height: 4),
            Text(
              '${_index + 1} of ${game.hotspots.length}',
              style: text.bodySmall,
            ),
            const SizedBox(height: 12),
            for (final id in _options[_index])
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: OutlinedButton(
                  key: ValueKey('painting-option-$id'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(56),
                    backgroundColor: optionColor(context, wrong: _wrong == id),
                  ),
                  onPressed: () => _pick(id),
                  child: Text(_byId[id]!.italian, style: text.titleMedium),
                ),
              ),
          ] else ...[
            Text(game.artworkTitle, style: text.headlineSmall),
            const SizedBox(height: 4),
            Text('${game.artist}, ${game.year}', style: text.titleSmall),
            if (game.storyAfter != null) ...[
              const SizedBox(height: 12),
              Text(game.storyAfter!, style: text.bodyLarge),
            ],
            const SizedBox(height: 24),
            FilledButton(
              key: const ValueKey('game-finish'),
              onPressed: _finish,
              child: const Text('Finish'),
            ),
          ],
        ],
      ),
    );
  }
}
