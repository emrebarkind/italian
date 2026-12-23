import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/progress_retry.dart';
import '../../app/providers.dart';
import '../../app/region_palette.dart';
import '../../data/card_helpers.dart';
import '../../domain/content/models.dart';
import '../../domain/content/story_markup.dart';
import '../../domain/progress/daily_flow.dart';
import '../../domain/user/user_profile.dart';
import '../journey/journey_progress.dart';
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
                  const Text('We could not load this story.'),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: () => ref.invalidate(dayContentProvider(key)),
                    child: const Text('Try again'),
                  ),
                ],
              ),
            ),
            data: (day) {
              if (day.story == null) {
                return const Center(
                  child: Text('This story is not ready yet.'),
                );
              }
              final progress = ref.watch(daysProgressProvider);
              if (!progress.hasValue) {
                return progress.hasError
                    ? ProgressRetry(
                        onRetry: () => ref.invalidate(daysProgressProvider),
                      )
                    : const Center(child: CircularProgressIndicator());
              }
              final done =
                  progress.value?[dayId]?.doneSteps ?? const <FlowStep>{};
              if (!isStepUnlocked(FlowStep.story, done)) {
                return const Center(
                  child: Padding(
                    padding: EdgeInsets.all(32),
                    child: Text(
                      'Finish the game first to unlock this story.',
                      key: ValueKey('story-locked'),
                      textAlign: TextAlign.center,
                    ),
                  ),
                );
              }
              return _StoryView(dayId: dayId, day: day, story: day.story!);
            },
          );
    }
    return Scaffold(
      key: const ValueKey('screen-story'),
      appBar: AppBar(
        // Opened by a deep link or `go` there is nothing to pop: fall back
        // to Today so the reader is never stuck.
        leading: BackButton(
          key: const ValueKey('story-back'),
          onPressed: () =>
              context.canPop() ? context.pop() : context.go('/today'),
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
  NarrationController? _narration;
  NarrationPlayer? _wordPlayer;
  bool _showTranslation = false;
  bool _playing = false;
  StreamSubscription<bool>? _playingSub;

  @override
  void initState() {
    super.initState();
    if (widget.story.audioUrl != null) {
      _narration = NarrationController(
        player: ref.read(audioPlayerFactoryProvider)(),
        text: storySurfaceText(_segments),
        alignment: widget.story.alignment,
      );
      _playingSub = _narration!.playing.listen((p) {
        if (mounted) setState(() => _playing = p);
      });
    }
  }

  @override
  void dispose() {
    _playingSub?.cancel();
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

  Future<void> _togglePlay() async {
    final n = _narration!;
    try {
      if (_playing) {
        await n.pause();
      } else {
        await n.play(widget.story.audioUrl!);
      }
    } catch (_) {
      _audioUnavailable();
    }
  }

  Future<void> _toggleSpeed() async {
    final n = _narration!;
    try {
      await n.setSpeed(n.speed == 1.0 ? 0.75 : 1.0);
    } catch (_) {
      _audioUnavailable();
      return;
    }
    if (mounted) setState(() {});
  }

  void _openWord(Word word) {
    final messenger = ScaffoldMessenger.of(context);
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      backgroundColor: AppColors.paper,
      builder: (sheetContext) => WordSheet(
        word: word,
        onPlayAudio: word.audioUrl == null
            ? null
            : () => _playWord(word.audioUrl!),
        onAddToCards: () {
          Navigator.of(sheetContext).pop();
          _addToCards(word, messenger);
        },
        onAskGiulia: () {
          Navigator.of(sheetContext).pop();
          context.push(
            '/chat?focusWordId=${Uri.encodeQueryComponent(word.id)}',
          );
        },
      ),
    );
  }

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
    if (!added) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Already in your cards')),
      );
      return;
    }
    messenger.showSnackBar(const SnackBar(content: Text('Added to cards')));
  }

  void _done() {
    final alreadyDone =
        ref
            .read(daysProgressProvider)
            .value?[widget.dayId]
            ?.doneSteps
            .contains(FlowStep.story) ??
        false;
    if (!alreadyDone) {
      ref.read(flowTrackerProvider).stepCompleted(widget.dayId, FlowStep.story);
    }
    unawaited(
      ref
          .read(userRepositoryProvider)
          .markStepDone(widget.dayId, FlowStep.story),
    );
    context.go('/today');
  }

  @override
  Widget build(BuildContext context) {
    final story = widget.story;
    final key = parseDayId(widget.dayId)!;
    final palette = RegionPalette.of(key.regionId);
    final text = Theme.of(context).textTheme;
    final narration = _narration;

    Widget body(int? current) => StoryBody(
      segments: _segments,
      words: _words,
      palette: palette,
      onWordTap: _openWord,
      currentSentence: current,
    );

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Cover(url: story.coverUrl, palette: palette),
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 20, 22, 40),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: palette.accent,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    story.category,
                    style: text.labelMedium?.copyWith(
                      color: palette.onAccent,
                      letterSpacing: 1.2,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(story.title, style: text.headlineLarge),
                const SizedBox(height: 16),
                if (narration != null) ...[
                  _NarrationBar(
                    playing: _playing,
                    speed: narration.speed,
                    palette: palette,
                    onToggle: _togglePlay,
                    onSpeed: _toggleSpeed,
                  ),
                  const SizedBox(height: 16),
                ],
                if (narration == null)
                  body(null)
                else
                  StreamBuilder<int>(
                    stream: narration.currentSentenceIndex,
                    builder: (_, snap) => body(snap.data),
                  ),
                if (story.translationEn != null) ...[
                  const SizedBox(height: 16),
                  TextButton(
                    onPressed: () =>
                        setState(() => _showTranslation = !_showTranslation),
                    child: Text(
                      _showTranslation
                          ? 'Hide translation'
                          : 'Show translation',
                    ),
                  ),
                  if (_showTranslation)
                    Text(story.translationEn!, style: text.bodyLarge),
                ],
                const SizedBox(height: 28),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    key: const ValueKey('story-done'),
                    onPressed: _done,
                    child: const Text('Done'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Cover extends StatelessWidget {
  const _Cover({required this.url, required this.palette});

  final String? url;
  final RegionPalette palette;

  @override
  Widget build(BuildContext context) {
    final fallback = Container(
      color: palette.accent,
      alignment: Alignment.center,
      child: Icon(
        Icons.landscape_outlined,
        size: 56,
        color: palette.onAccent.withValues(alpha: .7),
      ),
    );
    return AspectRatio(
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
    );
  }
}

class _NarrationBar extends StatelessWidget {
  const _NarrationBar({
    required this.playing,
    required this.speed,
    required this.palette,
    required this.onToggle,
    required this.onSpeed,
  });

  final bool playing;
  final double speed;
  final RegionPalette palette;
  final VoidCallback onToggle;
  final VoidCallback onSpeed;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('narration-player'),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: palette.accentSoft,
        borderRadius: BorderRadius.circular(30),
      ),
      child: Row(
        children: [
          IconButton(
            key: const ValueKey('narration-play'),
            tooltip: playing ? 'Pause' : 'Listen',
            onPressed: onToggle,
            icon: Icon(
              playing ? Icons.pause_circle : Icons.play_circle,
              size: 36,
              color: palette.accent,
            ),
          ),
          const Expanded(child: Text('Listen to the story')),
          TextButton(
            key: const ValueKey('narration-speed'),
            onPressed: onSpeed,
            child: Text(speed == 1.0 ? '1x' : '0.75x'),
          ),
        ],
      ),
    );
  }
}
