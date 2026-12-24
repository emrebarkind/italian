import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/progress_retry.dart';
import '../../app/providers.dart';
import '../../data/card_helpers.dart';
import '../../domain/assessment/skill.dart';
import '../../domain/content/models.dart';
import '../../domain/progress/daily_flow.dart';
import '../../domain/speech/speaking_ladder.dart';
import '../../domain/user/user_profile.dart';
import '../../domain/progress/region_progress.dart';
import 'game_result.dart';
import 'painting_word_game.dart';
import 'pattern_practice.dart';
import 'pattern_voice.dart';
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

  /// The word game is over but the pattern practice is not.
  GameResult? _practising;

  /// Model audio and listening for the speaking ladder (null: none).
  PatternVoice? _voice;

  @override
  void initState() {
    super.initState();
    _voice = ref.read(patternVoiceFactoryProvider)();
  }

  @override
  void dispose() {
    unawaited(_voice?.dispose());
    super.dispose();
  }

  /// Scored spoken answers from the ladder are speaking evidence.
  void _spoken(SpeakingTally tally) {
    final score = tally.score;
    if (score == null) return;
    unawaited(
      recordSkillEvidence(
        ref,
        SkillEvidence(
          skill: Skill.speaking,
          score: score,
          at: ref.read(nowProvider)(),
          source: 'say:${widget.dayId}',
        ),
      ),
    );
  }

  Future<void> _finish(
    GameResult result, [
    List<LessonPattern> patterns = const [],
  ]) async {
    if (_result != null) return;
    // Show the result first: markStepDone flips progress to "already played".
    setState(() => _result = result);
    final repo = ref.read(userRepositoryProvider);
    final now = ref.read(nowProvider)();
    // Complete the step first, so a card failure can never lose it.
    unawaited(repo.markStepDone(widget.dayId, FlowStep.say));
    ref.read(flowTrackerProvider).stepCompleted(widget.dayId, FlowStep.say);
    final reading = gameAccuracy(result);
    if (reading != null) {
      unawaited(
        recordSkillEvidence(
          ref,
          SkillEvidence(
            skill: Skill.reading,
            score: reading,
            at: now,
            source: 'game:${widget.dayId}',
          ),
        ),
      );
    }
    for (final id in result.introducedWordIds) {
      try {
        await addCardIfAbsent(repo, id, now, CardSource.game);
      } catch (_) {
        // A missing card is recoverable (the word can be added from the
        // story); keep going with the others.
      }
    }
    // The patterns just practised come back in Keep, to say from English.
    if (patterns.isNotEmpty) {
      try {
        await addLessonChunksIfAbsent(repo, patterns, now, CardSource.game);
      } catch (_) {
        // Best effort, like the word cards.
      }
    }
  }

  /// On to the lesson's last step. The finished game is replaced, so the
  /// cards' back arrow returns to the screen that opened the game.
  void _toKeep(Set<FlowStep> done) {
    if (!done.contains(FlowStep.keep)) {
      ref.read(flowTrackerProvider).stepStarted(widget.dayId, FlowStep.keep);
    }
    context.pushReplacement('/review?dayId=${widget.dayId}');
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
              final practising = _practising;
              if (practising != null) {
                return PatternPractice(
                  patterns: day.patterns,
                  distractorPool: [for (final w in day.words) w.italian],
                  voice: _voice,
                  requestMic: () => ref.read(micPermissionProvider).request(),
                  words: day.words,
                  onSpoken: _spoken,
                  onDone: () {
                    setState(() => _practising = null);
                    _finish(practising, day.patterns);
                  },
                );
              }
              final result = _result;
              if (result != null) {
                return _ResultView(
                  day: day,
                  result: result,
                  onContinue: () => _toKeep(done),
                );
              }
              if (done.contains(FlowStep.say)) {
                return _AlreadyPlayed(onContinue: () => _toKeep(done));
              }
              // Days with patterns practise them before the step is done.
              void wordGameDone(GameResult r) => day.patterns.isEmpty
                  ? _finish(r)
                  : setState(() => _practising = r);
              return switch (game) {
                WordMatchGame() => WordMatchGameView(
                  words: day.words,
                  game: game,
                  onFinished: wordGameDone,
                ),
                PaintingWordGame() => PaintingWordGameView(
                  words: day.words,
                  game: game,
                  onFinished: wordGameDone,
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
  const _AlreadyPlayed({required this.onContinue});

  final VoidCallback onContinue;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Already played — on to your cards!',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            FilledButton(
              key: const ValueKey('game-to-keep'),
              onPressed: onContinue,
              child: const Text('Continue'),
            ),
          ],
        ),
      ),
    );
  }
}

class _ResultView extends StatelessWidget {
  const _ResultView({
    required this.day,
    required this.result,
    required this.onContinue,
  });

  final Day day;
  final GameResult result;
  final VoidCallback onContinue;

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
            onPressed: onContinue,
            child: const Text('Continue'),
          ),
        ],
      ),
    );
  }
}
