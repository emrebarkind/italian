import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/region_palette.dart';
import '../../data/user_repository.dart';
import '../../domain/assessment/skill.dart';
import '../../domain/cards/prioritize.dart';
import '../../domain/cards/sm2.dart';
import '../../domain/progress/daily_flow.dart';
import '../../domain/progress/streak.dart';
import '../../domain/user/user_profile.dart';
import '../gatto/gatto_avatar.dart';
import '../journey/journey_progress.dart';
import '../story/narration_controller.dart';
import '../../domain/content/models.dart';

/// A due card and its word (null for a pattern card).
typedef _Item = ({StoredCard card, Word? word});

/// Reviews the cards due today. Launched from the daily flow with [dayId], it
/// also completes the review step and the day when it ends.
class ReviewSession extends ConsumerStatefulWidget {
  const ReviewSession({super.key, this.dayId});

  final String? dayId;

  @override
  ConsumerState<ReviewSession> createState() => _ReviewSessionState();
}

enum _Phase { loading, reviewing, caughtUp, done, error, saveError }

class _ReviewSessionState extends ConsumerState<ReviewSession> {
  _Phase _phase = _Phase.loading;
  List<_Item> _queue = const [];
  int _index = 0;
  bool _flipped = false;
  int _reviewed = 0;
  NarrationPlayer? _player;

  // Outcome of finishing, for the celebration.
  bool _finished = false;
  bool _celebrate = false;
  int _streak = 0;
  bool _romeFinished = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    _player?.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      await _loadCards();
    } catch (_) {
      if (mounted) setState(() => _phase = _Phase.error);
    }
  }

  Future<void> _loadCards() async {
    final repo = ref.read(userRepositoryProvider);
    final now = ref.read(nowProvider)();
    final stored = await repo.watchCards().first;
    final words = await ref.read(wordsByIdProvider.future);
    final byId = {for (final c in stored) c.schedule.cardId: c};
    final due = dueToday([for (final c in stored) c.schedule], now);
    bool isPattern(StoredCard c) =>
        c.kind == CardKind.pattern && c.front != null && c.back != null;
    // Adaptive order: frequent mistakes, then the weakest skill's cards.
    final evidence = await _skillEvidence();
    final ordered = prioritizeDue(
      [for (final s in due) byId[s.cardId]!],
      weakest: weakestSkill(skillLevels(evidence)),
      errorCounts: errorCountsOf(stored),
    );
    final items = <_Item>[
      for (final c in ordered)
        if (isPattern(c))
          (card: c, word: null)
        else if (words[c.schedule.cardId] != null)
          (card: c, word: words[c.schedule.cardId]!),
    ];
    // A due card whose word did not load must not look like "nothing due":
    // that would complete the day without a review. But once every day
    // answered, a missing word was removed from the course: skip its card so
    // it can never block the day.
    if (items.length < due.length && !words.complete) {
      throw StateError('words unavailable');
    }
    if (!mounted) return;
    if (items.isEmpty) {
      setState(() => _phase = _Phase.caughtUp);
      await _finishSafely();
      return;
    }
    setState(() {
      _queue = items;
      _phase = _Phase.reviewing;
    });
  }

  /// Skill evidence for the adaptive order; none when it cannot load.
  Future<List<SkillEvidence>> _skillEvidence() async {
    try {
      return await ref
          .read(userRepositoryProvider)
          .watchSkillEvidence()
          .first
          .timeout(const Duration(seconds: 3));
    } on Object {
      return const [];
    }
  }

  void _grade(ReviewGrade grade) {
    final item = _queue[_index];
    final now = ref.read(nowProvider)();
    final next = review(item.card.schedule, grade, now);
    // Not awaited: Firestore completes writes on server acknowledgement.
    unawaited(
      ref.read(userRepositoryProvider).upsertCard(next, item.card.source),
    );
    _reviewed++;
    if (_index + 1 < _queue.length) {
      setState(() {
        _index++;
        _flipped = false;
      });
    } else {
      setState(() => _phase = _Phase.done);
      unawaited(_finishSafely());
    }
  }

  Future<void> _finishSafely() async {
    try {
      await _finish();
    } catch (_) {
      if (mounted) setState(() => _phase = _Phase.saveError);
    }
  }

  Future<void> _finish() async {
    final repo = ref.read(userRepositoryProvider);
    final now = ref.read(nowProvider)();
    final dayId = widget.dayId;
    final tracker = ref.read(flowTrackerProvider);
    final days = await repo.watchDays().first;
    final profile = await repo.watchProfile().first;
    var record = false;
    final already = dayId != null && days[dayId]?.completedAtLocal != null;

    if (dayId != null) {
      record = true;
      if (!already) {
        unawaited(repo.markStepDone(dayId, FlowStep.keep));
        unawaited(repo.completeDay(dayId, now));
        tracker.stepCompleted(dayId, FlowStep.keep);
        tracker.dayCompleted(dayId);
      }
    } else if (_reviewed > 0) {
      // No new day to play: a finished review session keeps the streak alive.
      final allDone = [
        for (var n = 1; n <= daysPerRegion; n++)
          days[dayIdFor('rome', n)]?.completedAtLocal,
      ].every((d) => d != null);
      record = allDone;
    }

    var streak = profile?.streak.current ?? 0;
    if (record && profile != null) {
      final updated = recordActivity(profile.streak, now);
      if (updated != profile.streak) {
        unawaited(repo.saveProfile(profile.copyWith(streak: updated)));
      }
      streak = updated.current;
    }

    var stamp = false;
    if (dayId != null) {
      final parsed = parseDayId(dayId);
      stamp =
          !already &&
          parsed != null &&
          parsed.regionId == 'rome' &&
          parsed.number == daysPerRegion;
    }
    if (!mounted) return;
    setState(() {
      _finished = true;
      _celebrate = dayId != null && !already;
      _streak = streak;
      _romeFinished = stamp;
    });
  }

  Future<void> _playAudio(Word word) async {
    final url = word.audioUrl;
    try {
      if (url == null) throw StateError('no audio');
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

  void _leave() {
    if (widget.dayId != null) {
      context.go('/today');
    } else if (context.canPop()) {
      context.pop();
    } else {
      context.go('/cards');
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final Widget body;
    switch (_phase) {
      case _Phase.loading:
        body = const Center(child: CircularProgressIndicator());
      case _Phase.error:
        body = Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text("Can't load your cards."),
              const SizedBox(height: 12),
              FilledButton(
                key: const ValueKey('review-retry'),
                onPressed: () {
                  ref.invalidate(wordsByIdProvider);
                  setState(() => _phase = _Phase.loading);
                  unawaited(_load());
                },
                child: const Text('Try again'),
              ),
            ],
          ),
        );
      case _Phase.saveError:
        body = Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text("Couldn't save your progress. Check your connection."),
              const SizedBox(height: 12),
              FilledButton(
                key: const ValueKey('review-save-retry'),
                onPressed: () {
                  setState(() => _phase = _Phase.done);
                  unawaited(_finishSafely());
                },
                child: const Text('Try again'),
              ),
            ],
          ),
        );
      case _Phase.reviewing:
        body = _CardView(
          item: _queue[_index],
          position: '${_index + 1} / ${_queue.length}',
          flipped: _flipped,
          onFlip: () => setState(() => _flipped = true),
          onAudio: () {
            final word = _queue[_index].word;
            if (word != null) _playAudio(word);
          },
          onGrade: _grade,
        );
      case _Phase.caughtUp || _Phase.done when !_finished:
        body = const Center(child: CircularProgressIndicator());
      case _Phase.caughtUp:
      case _Phase.done:
        final caughtUp = _phase == _Phase.caughtUp;
        body = _celebrate
            ? _Celebration(
                streak: _streak,
                romeFinished: _romeFinished,
                onContinue: _leave,
              )
            : Center(
                child: Padding(
                  padding: const EdgeInsets.all(32),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const GattoAvatar(
                        mood: GattoMood.happy,
                        size: 140,
                        animate: false,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        caughtUp ? 'All caught up' : 'Session complete',
                        style: text.headlineMedium,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        caughtUp
                            ? 'No cards are due today. Bravissimo!'
                            : 'Ottimo lavoro! See you tomorrow.',
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 24),
                      FilledButton(
                        key: const ValueKey('review-done'),
                        onPressed: _leave,
                        child: const Text('Done'),
                      ),
                    ],
                  ),
                ),
              );
    }
    return Scaffold(
      key: const ValueKey('screen-review'),
      appBar: AppBar(title: const Text('Review')),
      body: SafeArea(child: body),
    );
  }
}

class _CardView extends StatelessWidget {
  const _CardView({
    required this.item,
    required this.position,
    required this.flipped,
    required this.onFlip,
    required this.onAudio,
    required this.onGrade,
  });

  final _Item item;
  final String position;
  final bool flipped;
  final VoidCallback onFlip;
  final VoidCallback onAudio;
  final void Function(ReviewGrade) onGrade;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final word = item.word;
    if (word == null) {
      return _PatternCardView(
        card: item.card,
        position: position,
        flipped: flipped,
        onFlip: onFlip,
        grades: flipped ? _grades(onGrade) : const SizedBox(height: 40),
      );
    }
    final italian = word.article == null
        ? word.italian
        : '${word.article} ${word.italian}';
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          Text(position, style: text.labelLarge),
          const SizedBox(height: 12),
          Expanded(
            child: GestureDetector(
              key: const ValueKey('card-front'),
              behavior: HitTestBehavior.opaque,
              onTap: flipped ? null : onFlip,
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: RegionPalette.rome.accentSoft,
                  borderRadius: BorderRadius.circular(24),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    // Pictures are optional: without one the card is
                    // text-first instead of showing an empty box.
                    if (word.imageUrl != null) ...[
                      SizedBox(
                        key: const ValueKey('card-image'),
                        height: 160,
                        width: 160,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(16),
                          child: Image.network(
                            word.imageUrl!,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) =>
                                const _ImagePlaceholder(),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Flexible(
                          child: Text(
                            italian,
                            style: text.headlineLarge,
                            textAlign: TextAlign.center,
                          ),
                        ),
                        if (word.audioUrl != null)
                          IconButton(
                            key: const ValueKey('card-audio'),
                            tooltip: 'Play pronunciation',
                            icon: const Icon(Icons.volume_up),
                            onPressed: onAudio,
                          ),
                      ],
                    ),
                    if (flipped) ...[
                      const Divider(height: 32),
                      Text(
                        word.english,
                        style: text.titleLarge,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 12),
                      Text(word.exampleIt, textAlign: TextAlign.center),
                      Text(
                        word.exampleEn,
                        style: text.bodyMedium,
                        textAlign: TextAlign.center,
                      ),
                    ] else ...[
                      const SizedBox(height: 12),
                      Text('Tap to flip', style: text.bodySmall),
                    ],
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          if (flipped) _grades(onGrade) else const SizedBox(height: 40),
        ],
      ),
    );
  }
}

/// The four grade buttons under a flipped card.
Widget _grades(void Function(ReviewGrade) onGrade) => Row(
  children: [
    for (final g in ReviewGrade.values)
      Expanded(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: FilledButton(
            key: ValueKey('grade-${g.name}'),
            onPressed: () => onGrade(g),
            // Four buttons share a 375 pt row: keep the side
            // padding small and shrink, never wrap, the label.
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 6),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                '${g.name[0].toUpperCase()}${g.name.substring(1)}',
                maxLines: 1,
                softWrap: false,
              ),
            ),
          ),
        ),
      ),
  ],
);

/// A pattern card: the learner's mistake on the front, the better
/// sentence on the back. A chunk saved from a lesson has no mistake: its
/// English is on the front and the Italian on the back.
class _PatternCardView extends StatelessWidget {
  const _PatternCardView({
    required this.card,
    required this.position,
    required this.flipped,
    required this.onFlip,
    required this.grades,
  });

  final StoredCard card;
  final String position;
  final bool flipped;
  final VoidCallback onFlip;
  final Widget grades;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          Text(position, style: text.labelLarge),
          const SizedBox(height: 12),
          Expanded(
            child: GestureDetector(
              key: const ValueKey('card-front'),
              behavior: HitTestBehavior.opaque,
              onTap: flipped ? null : onFlip,
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: RegionPalette.rome.accentSoft,
                  borderRadius: BorderRadius.circular(24),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      card.lessonChunk ? card.back! : 'You said: ${card.back}',
                      style: text.titleMedium,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      card.lessonChunk ? 'Say it in Italian' : 'Say it better',
                      style: text.headlineSmall,
                      textAlign: TextAlign.center,
                    ),
                    if (flipped) ...[
                      const Divider(height: 32),
                      Text(
                        card.front!,
                        style: text.headlineLarge,
                        textAlign: TextAlign.center,
                      ),
                    ] else ...[
                      const SizedBox(height: 12),
                      Text('Tap to flip', style: text.bodySmall),
                    ],
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          grades,
        ],
      ),
    );
  }
}

class _ImagePlaceholder extends StatelessWidget {
  const _ImagePlaceholder();

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: RegionPalette.rome.accent.withValues(alpha: .15),
    child: Icon(Icons.image_outlined, color: RegionPalette.rome.accent),
  );
}

class _Celebration extends StatelessWidget {
  const _Celebration({
    required this.streak,
    required this.romeFinished,
    required this.onContinue,
  });

  final int streak;
  final bool romeFinished;
  final VoidCallback onContinue;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Center(
      key: const ValueKey('celebration'),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const GattoAvatar(mood: GattoMood.happy, size: 140, animate: false),
            const SizedBox(height: 16),
            if (romeFinished) ...[
              Text(
                "Complimenti! You finished Rome's seven days. "
                'Pass the Rome exam to earn its stamp.',
                style: text.titleLarge,
                textAlign: TextAlign.center,
              ),
            ] else
              Text(
                'Bravissimo! Day complete.',
                style: text.headlineSmall,
                textAlign: TextAlign.center,
              ),
            const SizedBox(height: 16),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.local_fire_department,
                  color: RegionPalette.rome.accent,
                ),
                const SizedBox(width: 6),
                Text('$streak-day streak', style: text.titleLarge),
              ],
            ),
            const SizedBox(height: 24),
            FilledButton(
              key: const ValueKey('celebration-continue'),
              onPressed: onContinue,
              child: const Text('Continue'),
            ),
          ],
        ),
      ),
    );
  }
}
