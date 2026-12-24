import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/gatto_colors.dart';
import '../../app/providers.dart';
import '../../data/card_helpers.dart';
import '../../domain/assessment/skill.dart';
import '../../domain/content/models.dart';
import '../../domain/content/story_markup.dart';
import '../../domain/content/story_reading.dart';
import '../../domain/progress/daily_flow.dart';
import '../../domain/user/user_profile.dart';
import '../../ui/gatto_bubble.dart';
import '../../ui/gatto_button.dart';
import '../../ui/gatto_card.dart';
import '../../ui/gatto_stage.dart';
import '../../ui/gatto_state_view.dart';
import '../../domain/progress/region_progress.dart';
import 'gloss_sheet.dart';
import 'narration_controller.dart';
import 'story_body.dart';
import 'word_sheet.dart';

/// Magazine-style story for one day (`/day/:dayId/story`).
class StoryScreen extends ConsumerWidget {
  const StoryScreen({super.key, required this.dayId});

  final String dayId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final key = parseDayId(dayId);
    void toCourse() => context.go('/course');
    final Widget body;
    if (key == null) {
      body = GattoStateView(
        title: 'This day does not exist.',
        actionLabel: 'Back to Course',
        onAction: toCourse,
      );
    } else {
      body = ref
          .watch(dayContentProvider(key))
          .when(
            loading: GattoStateView.loading,
            error: (_, _) => GattoStateView(
              title: 'I could not load this story.',
              message: 'Check your connection and try again.',
              actionLabel: 'Try again',
              onAction: () => ref.invalidate(dayContentProvider(key)),
            ),
            data: (day) {
              if (day.story == null) {
                return GattoStateView(
                  title: 'This story is not ready yet.',
                  actionLabel: 'Back to Course',
                  onAction: toCourse,
                );
              }
              final progress = ref.watch(daysProgressProvider);
              if (!progress.hasValue) {
                return progress.hasError
                    ? GattoStateView(
                        title: 'I lost your progress for a second.',
                        message: 'Check your connection and try again.',
                        actionLabel: 'Try again',
                        actionKey: const ValueKey('progress-retry'),
                        onAction: () => ref.invalidate(daysProgressProvider),
                      )
                    : const GattoStateView.loading();
              }
              // Listen is the first step, so the story is never locked.
              return _StoryView(dayId: dayId, day: day, story: day.story!);
            },
          );
    }
    return Scaffold(
      key: const ValueKey('screen-story'),
      appBar: AppBar(
        // Opened by a deep link or `go` there is nothing to pop: fall back
        // to Course so the reader is never stuck.
        leading: BackButton(
          key: const ValueKey('story-back'),
          onPressed: () =>
              context.canPop() ? context.pop() : context.go('/course'),
        ),
      ),
      body: body,
    );
  }
}

class _StoryView extends ConsumerStatefulWidget {
  const _StoryView({
    required this.dayId,
    required this.day,
    required this.story,
  });

  final String dayId;
  final Day day;
  final Story story;

  @override
  ConsumerState<_StoryView> createState() => _StoryViewState();
}

class _StoryViewState extends ConsumerState<_StoryView> {
  late final List<StorySegment> _segments = parseStoryMarkup(widget.story.body);
  late final Map<String, Word> _words = {
    for (final w in widget.day.words) w.id: w,
  };
  late final String _text = storySurfaceText(_segments);
  late final List<int> _starts = sentenceStarts(_text);
  late final List<({int start, int end})> _sentences = sentenceRanges(_text);
  late final List<StoryChunk> _chunks = findChunks(_text, widget.day.patterns);

  NarrationController? _narration;
  NarrationPlayer? _wordPlayer;
  bool _showTranslation = false;
  bool _playing = false;
  int? _currentSentence;
  int? _currentWord;

  /// The sentence whose help bar is open, and a selected word in it that
  /// has no gloss (the bar then offers Ask Gatto).
  int? _selectedSentence;
  ({int index, String text})? _selectedWord;
  bool _hintShown = false;
  bool _translationShown = false;

  /// The narration was played: finishing the story is listening evidence.
  bool _listened = false;
  final List<StreamSubscription<Object>> _subs = [];

  @override
  void initState() {
    super.initState();
    if (widget.story.audioUrl != null) {
      final n = _narration = NarrationController(
        player: ref.read(audioPlayerFactoryProvider)(),
        text: _text,
        alignment: widget.story.alignment,
      );
      _subs
        ..add(
          n.playing.listen((p) {
            if (mounted) setState(() => _playing = p);
          }),
        )
        ..add(
          n.currentSentenceIndex.listen((i) {
            if (mounted) setState(() => _currentSentence = i);
          }),
        )
        ..add(
          n.currentWordIndex.listen((i) {
            if (mounted) setState(() => _currentWord = i);
          }),
        );
    }
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    _narration?.dispose();
    _wordPlayer?.dispose();
    super.dispose();
  }

  void _audioUnavailable() {
    if (!mounted) return;
    setState(() => _playing = false);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Audio unavailable right now.')),
    );
  }

  Future<void> _narrate(
    Future<void> Function(NarrationController n) run,
  ) async {
    try {
      await run(_narration!);
      _listened = true;
    } catch (_) {
      _audioUnavailable();
    }
  }

  Future<void> _togglePlay() async {
    if (_playing) {
      await _pause();
      return;
    }
    await _narrate((n) => n.play(widget.story.audioUrl!));
  }

  /// Pauses for help; the bar shows Play until the learner resumes.
  Future<void> _pause() async {
    final n = _narration;
    if (n == null || !_playing) return;
    setState(() => _playing = false);
    try {
      await n.pause();
    } catch (_) {
      _audioUnavailable();
    }
  }

  Future<void> _cycleSpeed() async {
    try {
      await _narration!.cycleSpeed();
    } catch (_) {
      _audioUnavailable();
      return;
    }
    if (mounted) setState(() {});
  }

  void _onWord(StoryWordTap tap) {
    unawaited(_pause());
    final chunk = chunkAt(_chunks, tap.token.start)?.pattern;
    final word = tap.word;
    if (word != null) {
      // A chunk that is only this word adds nothing to its sheet.
      final wider =
          chunk != null && sentencePattern(word.italian, [chunk]) == null;
      _openWord(word, chunk: wider ? chunk : null);
      return;
    }
    final gloss = wordBySurface(widget.day.words, tap.token.text);
    final pattern =
        chunk ?? patternWithWord(widget.day.patterns, tap.token.text);
    if (gloss == null && pattern == null) {
      setState(() {
        _select(sentenceAt(_starts, tap.token.start));
        _selectedWord = (index: tap.index, text: tap.token.text);
      });
      return;
    }
    _openGloss(tap.token.text, gloss, pattern);
  }

  void _onSentence(int sentence) {
    setState(() {
      if (_selectedSentence == sentence && _selectedWord == null) {
        _selectedSentence = null;
      } else {
        _select(sentence);
      }
    });
  }

  void _select(int sentence) {
    _selectedSentence = sentence;
    _selectedWord = null;
    _hintShown = false;
    _translationShown = false;
  }

  Future<void> _sheet(Widget Function(BuildContext sheetContext) builder) =>
      showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        isScrollControlled: true,
        backgroundColor: GattoColors.of(context).ground,
        builder: builder,
      );

  void _openWord(Word word, {LessonPattern? chunk}) {
    final messenger = ScaffoldMessenger.of(context);
    _sheet(
      (sheetContext) => WordSheet(
        word: word,
        onPlayAudio: word.audioUrl == null
            ? null
            : () => _playWord(word.audioUrl!),
        onAddToCards: () {
          Navigator.of(sheetContext).pop();
          _addToCards(word, messenger);
        },
        onAskGatto: () {
          Navigator.of(sheetContext).pop();
          _askGatto(word.id);
        },
        chunk: chunk,
        onSaveChunk: chunk == null
            ? null
            : () {
                Navigator.of(sheetContext).pop();
                _saveChunk(chunk, messenger);
              },
      ),
    );
  }

  void _openGloss(String surface, Word? word, LessonPattern? chunk) {
    final messenger = ScaffoldMessenger.of(context);
    _sheet(
      (sheetContext) => GlossSheet(
        surface: surface,
        word: word,
        chunk: chunk,
        onAddToCards: word == null
            ? null
            : () {
                Navigator.of(sheetContext).pop();
                _addToCards(word, messenger);
              },
        onAskGatto: () {
          Navigator.of(sheetContext).pop();
          _askGatto(word?.id);
        },
        onSaveChunk: chunk == null
            ? null
            : () {
                Navigator.of(sheetContext).pop();
                _saveChunk(chunk, messenger);
              },
      ),
    );
  }

  /// Free chat, about [wordId] when the word is one of the course's.
  void _askGatto(String? wordId) => context.push(
    wordId == null
        ? '/chat'
        : '/chat?focusWordId=${Uri.encodeQueryComponent(wordId)}',
  );

  Future<void> _playWord(String url) async {
    try {
      final player = _wordPlayer ??= ref.read(audioPlayerFactoryProvider)();
      await player.load(url);
      await player.play();
    } catch (_) {
      _audioUnavailable();
    }
  }

  Future<void> _addToCards(Word word, ScaffoldMessengerState messenger) async {
    final added = await addCardIfAbsent(
      ref.read(userRepositoryProvider),
      word.id,
      ref.read(nowProvider)(),
      CardSource.story,
    );
    messenger.showSnackBar(
      SnackBar(
        content: Text(added ? 'Added to cards' : 'Already in your cards'),
      ),
    );
  }

  Future<void> _saveChunk(
    LessonPattern chunk,
    ScaffoldMessengerState messenger,
  ) async {
    final added = await addLessonChunkIfAbsent(
      ref.read(userRepositoryProvider),
      italian: chunk.italian,
      english: chunk.english,
      now: ref.read(nowProvider)(),
    );
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(added ? 'Saved for review' : 'Already in your review'),
        ),
      );
  }

  void _done() {
    final replay =
        ref
            .read(daysProgressProvider)
            .value?[widget.dayId]
            ?.isReplay(FlowStep.listen) ??
        false;
    if (!replay) {
      ref
          .read(flowTrackerProvider)
          .stepCompleted(widget.dayId, FlowStep.listen);
      unawaited(
        ref
            .read(userRepositoryProvider)
            .markStepDone(widget.dayId, FlowStep.listen),
      );
    }
    if (_listened) {
      unawaited(
        recordSkillEvidence(
          ref,
          SkillEvidence(
            skill: Skill.listening,
            score: 1,
            at: ref.read(nowProvider)(),
            source: 'story:${widget.dayId}',
          ),
          replay: replay,
        ),
      );
    }
    context.go('/course');
  }

  /// The help bar under the selected sentence.
  Widget? _sentenceBar() {
    final i = _selectedSentence;
    if (i == null || i >= _sentences.length) return null;
    final picked = _selectedWord;
    if (picked != null) {
      return _UnknownWordBar(
        word: picked.text,
        onAskGatto: () => _askGatto(null),
      );
    }
    final range = _sentences[i];
    final sentence = _text.substring(range.start, range.end).trim();
    final whole = sentencePattern(sentence, widget.day.patterns);
    final inside = [
      for (final c in _chunks)
        if (c.start >= range.start && c.end <= range.end && c.pattern != whole)
          c.pattern,
    ];
    // The editor's sentence English first, then a pattern that is the whole
    // sentence. An "English" that is the sentence itself (an all-English
    // line at A0) is no translation.
    final english =
        storySentenceEnglish(sentence, widget.story.sentences) ??
        whole?.english;
    final translation =
        english == null || sentenceKey(english) == sentenceKey(sentence)
        ? null
        : english;
    // Without a chunk, the day's marked words in the sentence are the hint.
    final hints = inside.isNotEmpty
        ? [for (final p in inside) '“${p.italian}” means “${p.english}”']
        : [
            for (final s in _markedWords(range.start, range.end))
              '“${s.italian}” means “${s.english}”',
          ];
    final save = whole ?? (inside.isEmpty ? null : inside.first);
    final narration = _narration;
    return _SentenceBar(
      hints: hints,
      translation: translation,
      hintShown: _hintShown || hints.isEmpty,
      translationShown: _translationShown,
      onHint: () => setState(() => _hintShown = true),
      onTranslate: () => setState(() => _translationShown = true),
      onPlay: narration != null && narration.hasAlignment
          ? () => _narrate((n) => n.playFromSentence(i, widget.story.audioUrl!))
          : null,
      onSave: save == null
          ? null
          : () => _saveChunk(save, ScaffoldMessenger.of(context)),
    );
  }

  /// The day's marked words whose surface lies in [start, end).
  List<({String italian, String english})> _markedWords(int start, int end) {
    final found = <({String italian, String english})>[];
    var offset = 0;
    for (final s in _segments) {
      switch (s) {
        case TextSegment(:final text):
          offset += text.length;
        case WordSegment(:final wordId, :final surface):
          final w = _words[wordId];
          if (w != null && offset >= start && offset < end) {
            found.add((italian: surface, english: w.english));
          }
          offset += surface.length;
      }
    }
    return found;
  }

  @override
  Widget build(BuildContext context) {
    final c = GattoColors.of(context);
    final story = widget.story;
    final text = Theme.of(context).textTheme;
    final narration = _narration;

    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _Cover(url: story.coverUrl),
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    GattoSpace.page,
                    GattoSpace.page,
                    GattoSpace.page,
                    GattoSpace.xl,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: GattoSpace.md,
                          vertical: GattoSpace.xs,
                        ),
                        decoration: BoxDecoration(
                          color: c.accent,
                          borderRadius: BorderRadius.circular(GattoRadius.card),
                        ),
                        child: Text(
                          story.category,
                          style: text.labelLarge?.copyWith(
                            color: c.onAccent,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(height: GattoSpace.md),
                      Text(story.title, style: text.headlineMedium),
                      const SizedBox(height: GattoSpace.lg),
                      if (narration != null) ...[
                        _NarrationBar(
                          playing: _playing,
                          speed: narration.speed,
                          onToggle: _togglePlay,
                          onSpeed: _cycleSpeed,
                          onReplay: narration.hasAlignment
                              ? () => _narrate(
                                  (n) =>
                                      n.replaySentence(widget.story.audioUrl!),
                                )
                              : null,
                        ),
                        const SizedBox(height: GattoSpace.page),
                      ],
                      Text(
                        'Tap a word for its meaning. Hold a sentence for help.',
                        style: text.bodySmall,
                      ),
                      const SizedBox(height: GattoSpace.sm),
                      StoryBody(
                        segments: _segments,
                        words: _words,
                        onWordTap: _onWord,
                        onSentenceTap: _onSentence,
                        currentSentence: _currentSentence,
                        currentWord: _currentWord,
                        selectedSentence: _selectedSentence,
                        selectedWord: _selectedWord?.index,
                        sentenceBar: _sentenceBar(),
                      ),
                      if (story.translationEn != null) ...[
                        const SizedBox(height: GattoSpace.lg),
                        TextButton(
                          onPressed: () => setState(
                            () => _showTranslation = !_showTranslation,
                          ),
                          child: Text(
                            _showTranslation
                                ? 'Hide translation'
                                : 'Show translation',
                          ),
                        ),
                        if (_showTranslation)
                          GattoCard(
                            padding: const EdgeInsets.all(GattoSpace.lg),
                            child: Text(
                              story.translationEn!,
                              style: text.bodyLarge,
                            ),
                          ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        SafeArea(
          top: false,
          minimum: const EdgeInsets.fromLTRB(
            GattoSpace.page,
            GattoSpace.sm,
            GattoSpace.page,
            GattoSpace.page,
          ),
          child: GattoButton(
            key: const ValueKey('story-done'),
            label: 'Done',
            onPressed: _done,
          ),
        ),
      ],
    );
  }
}

/// The story's picture; Gatto on his stage when there is none.
class _Cover extends StatelessWidget {
  const _Cover({required this.url});

  final String? url;

  @override
  Widget build(BuildContext context) {
    const fallback = GattoStage(roundBottom: false, scrim: false);
    return ClipRRect(
      borderRadius: const BorderRadius.vertical(
        bottom: Radius.circular(GattoRadius.stage),
      ),
      child: AspectRatio(
        aspectRatio: 4 / 3,
        child: url == null
            ? fallback
            : Image.network(
                url!,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => fallback,
                loadingBuilder: (_, child, progress) =>
                    progress == null ? child : fallback,
              ),
      ),
    );
  }
}

class _NarrationBar extends StatelessWidget {
  const _NarrationBar({
    required this.playing,
    required this.speed,
    required this.onToggle,
    required this.onSpeed,
    this.onReplay,
  });

  final bool playing;
  final double speed;
  final VoidCallback onToggle;
  final VoidCallback onSpeed;

  /// Null when the story has no timings to find the sentence start.
  final VoidCallback? onReplay;

  @override
  Widget build(BuildContext context) {
    final c = GattoColors.of(context);
    final text = Theme.of(context).textTheme;
    final label = speed == 1.0 ? '1x' : '${speed}x';
    return Container(
      key: const ValueKey('narration-player'),
      padding: const EdgeInsets.all(GattoSpace.xs),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(GattoRadius.control + 8),
      ),
      child: Row(
        children: [
          IconButton(
            key: const ValueKey('narration-play'),
            tooltip: playing ? 'Pause' : 'Listen',
            onPressed: onToggle,
            style: IconButton.styleFrom(
              backgroundColor: c.text,
              foregroundColor: c.ground,
              fixedSize: const Size(48, 48),
            ),
            icon: Icon(
              playing ? CupertinoIcons.pause_fill : CupertinoIcons.play_fill,
            ),
          ),
          const SizedBox(width: GattoSpace.md),
          Expanded(
            child: Text(
              'Listen to the story',
              style: text.bodyLarge?.copyWith(fontWeight: FontWeight.w600),
            ),
          ),
          if (onReplay != null)
            IconButton(
              key: const ValueKey('narration-replay'),
              tooltip: 'Replay sentence',
              onPressed: onReplay,
              constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
              icon: Icon(CupertinoIcons.gobackward, color: c.text),
            ),
          TextButton(
            key: const ValueKey('narration-speed'),
            onPressed: onSpeed,
            style: TextButton.styleFrom(
              foregroundColor: c.text,
              minimumSize: const Size(56, 44),
            ),
            child: Text(label),
          ),
        ],
      ),
    );
  }
}

/// Help for one sentence: Hint (the chunk's English), then Translate (when
/// the sentence has its own English), Save phrase, and play from here.
class _SentenceBar extends StatelessWidget {
  const _SentenceBar({
    required this.hints,
    required this.translation,
    required this.hintShown,
    required this.translationShown,
    required this.onHint,
    required this.onTranslate,
    this.onPlay,
    this.onSave,
  });

  final List<String> hints;
  final String? translation;
  final bool hintShown;
  final bool translationShown;
  final VoidCallback onHint;
  final VoidCallback onTranslate;
  final VoidCallback? onPlay;
  final VoidCallback? onSave;

  @override
  Widget build(BuildContext context) {
    final c = GattoColors.of(context);
    final text = Theme.of(context).textTheme;
    final actions = <Widget>[
      if (onPlay != null)
        IconButton(
          key: const ValueKey('sentence-play'),
          tooltip: 'Play this sentence',
          onPressed: onPlay,
          constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
          icon: Icon(CupertinoIcons.play_circle, color: c.text),
        ),
      if (!hintShown)
        _BarButton(
          key: const ValueKey('sentence-hint'),
          label: 'Hint',
          icon: CupertinoIcons.lightbulb,
          onPressed: onHint,
        )
      else if (translation != null && !translationShown)
        _BarButton(
          key: const ValueKey('sentence-translate'),
          label: 'Translate',
          icon: CupertinoIcons.globe,
          onPressed: onTranslate,
        ),
      if (onSave != null)
        _BarButton(
          key: const ValueKey('sentence-save'),
          label: 'Save phrase',
          icon: CupertinoIcons.bookmark,
          onPressed: onSave!,
        ),
    ];
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: GattoSpace.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (hintShown && hints.isNotEmpty) ...[
            _GattoSays(lines: hints),
            const SizedBox(height: GattoSpace.sm),
          ],
          if (translationShown && translation != null) ...[
            Text(
              translation!,
              style: text.bodyLarge?.copyWith(color: c.textMuted),
            ),
            const SizedBox(height: GattoSpace.sm),
          ],
          if (actions.isEmpty && hints.isEmpty && translation == null)
            const _GattoSays(lines: ['Tap any word and I will explain it.'])
          else
            Wrap(
              spacing: GattoSpace.sm,
              runSpacing: GattoSpace.sm,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: actions,
            ),
        ],
      ),
    );
  }
}

/// The bar for a selected word the lesson has no gloss for.
class _UnknownWordBar extends StatelessWidget {
  const _UnknownWordBar({required this.word, required this.onAskGatto});

  final String word;
  final VoidCallback onAskGatto;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: GattoSpace.sm),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _GattoSays(
          lines: ['“$word” is not in this lesson. Ask me and I will explain.'],
        ),
        const SizedBox(height: GattoSpace.sm),
        _BarButton(
          label: 'Ask Gatto',
          icon: CupertinoIcons.chat_bubble,
          onPressed: onAskGatto,
        ),
      ],
    ),
  );
}

/// Gatto's portrait with a small bubble: he is the one giving the help.
class _GattoSays extends StatelessWidget {
  const _GattoSays({required this.lines});

  final List<String> lines;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.end,
    children: [
      const GattoPortrait(size: 36),
      const SizedBox(width: GattoSpace.sm),
      Flexible(
        child: GattoBubble(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final l in lines)
                Text(
                  l,
                  style: const TextStyle(
                    fontSize: 15,
                    height: 1.35,
                    fontWeight: FontWeight.w500,
                  ),
                ),
            ],
          ),
        ),
      ),
    ],
  );
}

/// A small quiet pill (44 pt) for the sentence help actions.
class _BarButton extends StatelessWidget {
  const _BarButton({
    super.key,
    required this.label,
    required this.icon,
    required this.onPressed,
  });

  final String label;
  final IconData icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final c = GattoColors.of(context);
    return TextButton.icon(
      onPressed: onPressed,
      icon: Icon(icon, size: 18),
      label: Text(label),
      style: TextButton.styleFrom(
        foregroundColor: c.text,
        backgroundColor: c.surface,
        minimumSize: const Size(44, 44),
        padding: const EdgeInsets.symmetric(horizontal: GattoSpace.md),
        textStyle: const TextStyle(
          fontFamily: gattoDisplayFont,
          fontSize: 15,
          fontWeight: FontWeight.w700,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(GattoRadius.control),
        ),
      ),
    );
  }
}
