import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/gatto_colors.dart';
import '../../app/providers.dart';
import '../../app/region_palette.dart';
import '../../data/user_repository.dart';
import '../../domain/assessment/skill.dart';
import '../../domain/cards/prioritize.dart';
import '../../domain/cards/card_schedule.dart';
import '../../domain/progress/daily_flow.dart';
import '../../domain/progress/day_unlock_policy.dart';
import '../../domain/progress/streak.dart';
import '../../domain/content/pattern_audio.dart';
import '../../domain/speech/phrase_match.dart';
import '../../domain/speech/speaking_ladder.dart';
import '../../ui/gatto_button.dart';
import '../../ui/speak_controls.dart';
import '../games/pattern_voice.dart';
import '../../domain/user/user_profile.dart';
import '../gatto/gatto_avatar.dart';
import '../../domain/progress/region_progress.dart';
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

  /// Model audio and listening for lesson chunk cards (null: none).
  PatternVoice? _voice;
  bool? _mic;
  final _spoken = SpeakingTally();

  /// What Gatto said about the spoken answer on the current chunk card.
  String? _chunkFeedback;
  String? _chunkHeard;
  List<Word> _words = const [];

  /// The day's patterns, for "Today you can say:" on the win.
  List<LessonPattern> _dayPatterns = const [];

  // Outcome of finishing, for the celebration.
  bool _finished = false;
  bool _celebrate = false;
  int _streak = 0;
  bool _romeFinished = false;

  /// The finished lesson has a scene waiting in Speak.
  bool _sceneOpen = false;

  @override
  void initState() {
    super.initState();
    _voice = ref.read(patternVoiceFactoryProvider)();
    unawaited(_load());
  }

  @override
  void dispose() {
    _player?.dispose();
    unawaited(_voice?.dispose());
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
    _words = words.words.values.toList(growable: false);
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
    unawaited(_voice?.stopPlaying());
    if (_index + 1 < _queue.length) {
      setState(() {
        _index++;
        _flipped = false;
        _chunkFeedback = null;
        _chunkHeard = null;
      });
    } else {
      setState(() => _phase = _Phase.done);
      _recordSpeaking();
      unawaited(_finishSafely());
    }
  }

  /// Scored spoken chunk answers are speaking evidence.
  void _recordSpeaking() {
    final score = _spoken.score;
    if (score == null) return;
    unawaited(
      recordSkillEvidence(
        ref,
        SkillEvidence(
          skill: Skill.speaking,
          score: score,
          at: ref.read(nowProvider)(),
          source: 'review',
        ),
      ),
    );
  }

  Future<bool> _askMic() async {
    if (_mic != null) return _mic!;
    var ok = false;
    try {
      ok = await ref.read(micPermissionProvider).request();
    } catch (_) {}
    _mic = ok;
    return ok;
  }

  /// The learner tried to say the chunk (or chose to see it): reveal it
  /// and play the model. [matched] is null when the answer was not scored.
  void _chunkAnswered(StoredCard card, bool? matched, String? heard) {
    if (matched != null) _spoken.add(matched: matched);
    setState(() {
      _flipped = true;
      _chunkFeedback = matched == null
          ? null
          : speakingFeedback(matched: matched);
      _chunkHeard = heardLine(heard);
    });
    unawaited(_playChunk(card.front!));
  }

  Future<void> _playChunk(String italian) async {
    try {
      await _voice?.play(italian, audioUrl: exactWordAudio(italian, _words));
    } catch (_) {
      // The text is on the card; the audio is a bonus.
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

    if (dayId != null && !already) {
      record = true;
      unawaited(repo.markStepDone(dayId, FlowStep.keep));
      unawaited(repo.completeDay(dayId, now));
      if (!(days[dayId]?.isReplay(FlowStep.keep) ?? false)) {
        tracker.stepCompleted(dayId, FlowStep.keep);
      }
      tracker.dayCompleted(dayId);
    } else if (dayId != null || _reviewed > 0) {
      // A repeated day or a free review keeps the streak alive only when
      // there is no new lesson to play.
      record = !hasLessonToPlay(
        regionAvailability(regionId: 'rome', progress: days, now: now),
      );
    }

    var streak = profile?.streak.current ?? 0;
    if (record && profile != null) {
      final updated = recordActivity(profile.streak, now);
      if (updated != profile.streak) {
        unawaited(repo.saveProfile(profile.copyWith(streak: updated)));
      }
      streak = updated.current;
    }

    var patterns = const <LessonPattern>[];
    final key = dayId == null ? null : parseDayId(dayId);
    if (key != null && !already) {
      try {
        patterns = (await ref.read(
          dayContentProvider((regionId: key.regionId, number: key.number))
              .future,
        )).patterns;
      } catch (_) {
        // The win works without them.
      }
    }

    // Whether the lesson was finished now or before, its scene is open.
    var sceneOpen = false;
    if (key != null) {
      try {
        final stops = await ref.read(courseProvider(key.regionId).future);
        sceneOpen = stops.any((s) => s.number == key.number && s.hasScene);
      } catch (_) {
        // Course is the way on without it.
      }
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
      _sceneOpen = sceneOpen;
      _dayPatterns = patterns;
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
      context.go('/course');
    } else if (context.canPop()) {
      context.pop();
    } else {
      context.go('/keep');
    }
  }

  /// The way on from the last screen: to the lesson's scene when it has one,
  /// else the one button [label], which leaves.
  Widget _next(String label, Key key) => _sceneOpen
      ? Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FilledButton(
              key: const ValueKey('lesson-to-speak'),
              onPressed: () => context.go('/speak'),
              child: const Text('Go to Speak'),
            ),
            const SizedBox(height: GattoSpace.sm),
            OutlinedButton(
              key: const ValueKey('lesson-later'),
              onPressed: _leave,
              child: const Text('Later'),
            ),
          ],
        )
      : FilledButton(key: key, onPressed: _leave, child: Text(label));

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
        final item = _queue[_index];
        body = _CardView(
          item: item,
          position: '${_index + 1} / ${_queue.length}',
          flipped: _flipped,
          feedback: _chunkFeedback,
          heard: _chunkHeard,
          speak: item.card.lessonChunk && !_flipped
              ? _ChunkSpeak(
                  key: ValueKey('speak-${item.card.schedule.cardId}'),
                  expected: item.card.front!,
                  voice: _voice,
                  askMic: _askMic,
                  onAnswered: (matched, heard) =>
                      _chunkAnswered(item.card, matched, heard),
                )
              : null,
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
                patterns: _dayPatterns,
                // No voice, no play buttons (the text is still there).
                onPlay: _voice == null
                    ? null
                    : (p) => unawaited(_playChunk(p.italian)),
                next: _next('Continue', const ValueKey('celebration-continue')),
              )
            : Center(
                child: SingleChildScrollView(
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
                        textAlign: TextAlign.center,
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
                      _next('Done', const ValueKey('review-done')),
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
    this.feedback,
    this.heard,
    this.speak,
    required this.onFlip,
    required this.onAudio,
    required this.onGrade,
  });

  final _Item item;
  final String position;
  final bool flipped;

  /// Lesson chunks: Gatto's word on the spoken answer, and the speak-first
  /// controls before the reveal.
  final String? feedback;
  final String? heard;
  final Widget? speak;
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
        feedback: feedback,
        heard: heard,
        onFlip: onFlip,
        grades: flipped
            ? _grades(onGrade)
            : speak ?? const SizedBox(height: 40),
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
/// English is on the front, the learner says the Italian first, then the
/// Italian is revealed.
class _PatternCardView extends StatelessWidget {
  const _PatternCardView({
    required this.card,
    required this.position,
    required this.flipped,
    required this.onFlip,
    required this.grades,
    this.feedback,
    this.heard,
  });

  final StoredCard card;
  final String position;
  final bool flipped;
  final String? feedback;
  final String? heard;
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
                      if (feedback != null) ...[
                        Text(
                          feedback!,
                          key: const ValueKey('review-feedback'),
                          style: text.titleMedium?.copyWith(
                            color: feedback == 'Got it'
                                ? GattoColors.of(context).success
                                : null,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 8),
                      ],
                      if (heard != null) ...[
                        Text(
                          heard!,
                          key: const ValueKey('review-heard'),
                          style: text.bodyLarge?.copyWith(
                            color: GattoColors.of(context).textMuted,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 8),
                      ],
                      Text(
                        card.front!,
                        style: text.headlineLarge,
                        textAlign: TextAlign.center,
                      ),
                    ] else ...[
                      const SizedBox(height: 12),
                      Text(
                        card.lessonChunk
                            ? 'Say it out loud first, or tap to see it'
                            : 'Tap to flip',
                        style: text.bodySmall,
                        textAlign: TextAlign.center,
                      ),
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

enum _SpeakPhase { counting, ready, listening, checking }

/// Speak-first for a lesson chunk: a short countdown to think, then hold
/// to say it (checked with [phraseMatches]). Without a voice or a
/// microphone, "Show me" reveals it for self-grading; a failed
/// transcription does the same.
class _ChunkSpeak extends StatefulWidget {
  const _ChunkSpeak({
    super.key,
    required this.expected,
    required this.voice,
    required this.askMic,
    required this.onAnswered,
  });

  final String expected;
  final PatternVoice? voice;
  final Future<bool> Function() askMic;

  /// True or false when the answer was heard and checked, null otherwise.
  /// With the transcript, when there is one.
  final void Function(bool? matched, String? heard) onAnswered;

  @override
  State<_ChunkSpeak> createState() => _ChunkSpeakState();
}

class _ChunkSpeakState extends State<_ChunkSpeak> {
  _SpeakPhase _phase = _SpeakPhase.counting;
  bool _canSpeak = false;

  Future<void> _ready() async {
    final ok = widget.voice != null && await widget.askMic();
    if (mounted) {
      setState(() {
        _canSpeak = ok;
        _phase = _SpeakPhase.ready;
      });
    }
  }

  Future<void> _press() async {
    if (_phase != _SpeakPhase.ready) return;
    setState(() => _phase = _SpeakPhase.listening);
    try {
      await widget.voice!.startListening();
    } catch (_) {}
  }

  Future<void> _release() async {
    if (_phase != _SpeakPhase.listening) return;
    setState(() => _phase = _SpeakPhase.checking);
    String? heard;
    try {
      heard = await widget.voice!.stopListening();
    } catch (_) {}
    if (!mounted) return;
    widget.onAnswered(
      heard == null ? null : phraseMatches(heard, widget.expected),
      heard,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_phase == _SpeakPhase.counting) {
      return CountdownRing(
        key: const ValueKey('review-countdown'),
        duration: anticipateCountdown,
        size: 72,
        onDone: () => unawaited(_ready()),
      );
    }
    if (!_canSpeak) {
      return GattoButton(
        key: const ValueKey('review-show'),
        label: 'Show me',
        icon: CupertinoIcons.eye,
        onPressed: () => widget.onAnswered(null, null),
      );
    }
    return HoldToSpeakButton(
      key: const ValueKey('review-hold'),
      listening: _phase == _SpeakPhase.listening,
      checking: _phase == _SpeakPhase.checking,
      onPress: () => unawaited(_press()),
      onRelease: () => unawaited(_release()),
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
    required this.next,
    this.patterns = const [],
    this.onPlay,
  });

  final int streak;
  final bool romeFinished;

  /// The way on.
  final Widget next;

  /// The day's patterns: "Today you can say:".
  final List<LessonPattern> patterns;
  final ValueChanged<LessonPattern>? onPlay;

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
            if (patterns.isNotEmpty) ...[
              const SizedBox(height: 24),
              _CanSay(patterns: patterns, onPlay: onPlay),
            ],
            const SizedBox(height: 24),
            next,
          ],
        ),
      ),
    );
  }
}

/// The day win's proof: the sentences the learner can now say, each with
/// a play button. The rows slide in one after another.
class _CanSay extends StatelessWidget {
  const _CanSay({required this.patterns, this.onPlay});

  final List<LessonPattern> patterns;
  final ValueChanged<LessonPattern>? onPlay;

  @override
  Widget build(BuildContext context) {
    final c = GattoColors.of(context);
    final text = Theme.of(context).textTheme;
    return Column(
      key: const ValueKey('win-can-say'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Today you can say:', style: text.titleMedium),
        const SizedBox(height: GattoSpace.sm),
        for (var i = 0; i < patterns.length; i++)
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: GattoMotion.settle + Duration(milliseconds: 120 * i),
            curve: GattoMotion.spring,
            builder: (context, v, child) => Opacity(
              opacity: v.clamp(0.0, 1.0),
              child: Transform.translate(
                offset: Offset(0, 12 * (1 - v)),
                child: child,
              ),
            ),
            child: Container(
              margin: const EdgeInsets.only(top: GattoSpace.sm),
              padding: const EdgeInsets.fromLTRB(16, 10, 6, 10),
              decoration: BoxDecoration(
                color: c.surface,
                borderRadius: BorderRadius.circular(GattoRadius.control),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(patterns[i].italian, style: text.titleMedium),
                        Text(
                          patterns[i].english,
                          style: text.bodySmall?.copyWith(color: c.textMuted),
                        ),
                      ],
                    ),
                  ),
                  if (onPlay != null)
                    IconButton(
                      key: ValueKey('win-play-$i'),
                      tooltip: 'Play',
                      style: IconButton.styleFrom(
                        minimumSize: const Size(44, 44),
                      ),
                      onPressed: () => onPlay!(patterns[i]),
                      icon: Icon(CupertinoIcons.speaker_2_fill, color: c.text),
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
