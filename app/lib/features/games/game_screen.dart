import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/progress_retry.dart';
import '../../app/providers.dart';
import '../../data/card_helpers.dart';
import '../../domain/content/models.dart';
import '../../domain/progress/daily_flow.dart';
import '../../domain/user/user_profile.dart';
import '../journey/journey_progress.dart';
import 'game_result.dart';
import 'painting_word_game.dart';
import 'word_match_game.dart';

/// Step 1 of the day (`/day/:dayId/game`): picks the game from `day.game`.
class GameScreen extends ConsumerStatefulWidget {
  const GameScreen({super.key, required this.dayId});

  final String dayId;

  @override
  ConsumerState<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends ConsumerState<GameScreen> {
  GameResult? _result;

  Future<void> _finish(GameResult result) async {
    if (_result != null) return;
    // Show the result first: markStepDone flips progress to "already played".
    setState(() => _result = result);
    final repo = ref.read(userRepositoryProvider);
    final now = ref.read(nowProvider)();
    // Complete the step first, so a card failure can never lose it.
    unawaited(repo.markStepDone(widget.dayId, FlowStep.game));
    ref.read(flowTrackerProvider).stepCompleted(widget.dayId, FlowStep.game);
    for (final id in result.introducedWordIds) {
      try {
        await addCardIfAbsent(repo, id, now, CardSource.game);
      } catch (_) {
        // A missing card is recoverable (the word can be added from the
        // story); keep going with the others.
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final key = parseDayId(widget.dayId);
    var title = 'Game';
    final Widget body;
    if (key == null) {
      body = const Center(child: Text('This day does not exist.'));
    } else {
      body = ref
          .watch(dayContentProvider(key))
          .when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (_, _) => Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('We could not load this game.'),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: () => ref.invalidate(dayContentProvider(key)),
                    child: const Text('Try again'),
                  ),
                ],
              ),
            ),
            data: (day) {
              final game = day.game;
              if (game == null) {
                return const Center(child: Text('This game is not ready yet.'));
              }
              title = switch (game) {
                WordMatchGame() => 'Word Match',
                PaintingWordGame() => 'Word in the Painting',
              };
              final progress = ref.watch(daysProgressProvider);
              if (!progress.hasValue) {
                return progress.hasError
                    ? ProgressRetry(
                        onRetry: () => ref.invalidate(daysProgressProvider),
                      )
                    : const Center(child: CircularProgressIndicator());
              }
              final done = progress.value![widget.dayId]?.doneSteps ?? const {};
              final result = _result;
              if (result != null) {
                return _ResultView(
                  dayId: widget.dayId,
                  day: day,
                  result: result,
                );
              }
              if (done.contains(FlowStep.game)) {
                return _AlreadyPlayed(dayId: widget.dayId);
              }
              return switch (game) {
                WordMatchGame() => WordMatchGameView(
                  words: day.words,
                  game: game,
                  onFinished: _finish,
                ),
                PaintingWordGame() => PaintingWordGameView(
                  words: day.words,
                  game: game,
                  onFinished: _finish,
                ),
              };
            },
          );
    }
    return Scaffold(
      key: const ValueKey('screen-game'),
      appBar: AppBar(title: Text(title)),
      body: body,
    );
  }
}

class _AlreadyPlayed extends StatelessWidget {
  const _AlreadyPlayed({required this.dayId});

  final String dayId;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Already played — on to the story!',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            FilledButton(
              key: const ValueKey('game-to-story'),
              // Replace the finished game so the story's back arrow returns to
              // the screen that opened the game (Today).
              onPressed: () => context.pushReplacement('/day/$dayId/story'),
              child: const Text('Continue to the story'),
            ),
          ],
        ),
      ),
    );
  }
}

class _ResultView extends StatelessWidget {
  const _ResultView({
    required this.dayId,
    required this.day,
    required this.result,
  });

  final String dayId;
  final Day day;
  final GameResult result;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final byId = {for (final w in day.words) w.id: w};
    final n = result.introducedWordIds.length;
    return SingleChildScrollView(
      key: const ValueKey('game-result'),
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            n == 1 ? '1 word learned' : '$n words learned',
            style: text.headlineMedium,
          ),
          const SizedBox(height: 16),
          for (final id in result.introducedWordIds)
            if (byId[id] != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Text(
                  '${byId[id]!.italian} — ${byId[id]!.english}',
                  style: text.bodyLarge,
                ),
              ),
          const SizedBox(height: 24),
          FilledButton(
            key: const ValueKey('game-continue'),
            // Replace the finished game so the story's back arrow returns to
            // the screen that opened the game (Today).
            onPressed: () => context.pushReplacement('/day/$dayId/story'),
            child: const Text('Continue to the story'),
          ),
        ],
      ),
    );
  }
}
