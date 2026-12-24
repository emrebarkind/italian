import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/progress_retry.dart';
import '../../app/providers.dart';
import '../../data/content_repository.dart';
import '../../domain/assessment/skill.dart';
import '../../domain/assessment/unit_exam.dart';
import '../../domain/progress/writing_schedule.dart';
import '../../domain/speech/phrase_match.dart';
import '../me/region_stamp.dart';
import '../onboarding/first_words_scene.dart';
import '../story/narration_controller.dart';
import '../writing/writing_screen.dart' show writingLevel;

/// Speaking score: the share of [phrases] found in what the learner said.
/// With no target phrases, saying anything counts.
double speakingScore(String said, List<String> phrases) {
  if (said.trim().isEmpty) return 0;
  if (phrases.isEmpty) return 1;
  return phrases.where((p) => phraseMatches(said, p)).length / phrases.length;
}

String _unitName(String unitId) => unitId.isEmpty
    ? unitId
    : '${unitId[0].toUpperCase()}${unitId.substring(1)}';

/// The end-of-unit exam (`/unit/:unitId/exam`): listening, reading,
/// speaking and writing in turn, then the result.
class UnitExamScreen extends ConsumerWidget {
  const UnitExamScreen({super.key, required this.unitId});

  final String unitId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final name = _unitName(unitId);
    final days = ref.watch(daysProgressProvider);
    final Widget body;
    if (!days.hasValue) {
      body = days.hasError
          ? ProgressRetry(onRetry: () => ref.invalidate(daysProgressProvider))
          : const Center(child: CircularProgressIndicator());
    } else if (!unitExamUnlocked(unitId, days.value!)) {
      body = _Note(
        key: const ValueKey('exam-locked'),
        text: 'Finish all seven days of $name to open its exam.',
      );
    } else {
      body = ref
          .watch(unitExamProvider(unitId))
          .when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => e is ContentNotApproved
                ? _Note(
                    key: const ValueKey('exam-coming-soon'),
                    text: 'The $name exam is coming soon.',
                  )
                : ProgressRetry(
                    onRetry: () => ref.invalidate(unitExamProvider(unitId)),
                  ),
            data: (exam) => ExamFlow(
              examId: unitId,
              title: '$name unit exam',
              name: name,
              exam: exam,
              passedBadge: (_) => RegionStamp(
                regionId: unitId,
                label: name,
                earned: true,
                size: 120,
              ),
            ),
          );
    }
    return Scaffold(
      key: const ValueKey('screen-unit-exam'),
      appBar: AppBar(title: Text('$name exam')),
      body: body,
    );
  }
}

class _Note extends StatelessWidget {
  const _Note({super.key, required this.text});
  final String text;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.titleMedium,
      ),
    ),
  );
}

enum _Part { intro, listening, reading, speaking, writing, result }

/// The four exam parts and the result, for a unit exam or a level exam.
class ExamFlow extends ConsumerStatefulWidget {
  const ExamFlow({
    super.key,
    required this.examId,
    required this.title,
    required this.name,
    required this.exam,
    required this.passedBadge,
    this.onPassed,
  });

  /// Where the result is stored (`users/{uid}/exams/{examId}`) and the
  /// evidence source (`exam:{examId}`).
  final String examId;
  final String title;

  /// What was passed, as in "You passed the Rome exam!".
  final String name;
  final UnitExam exam;

  /// Shown above the result when the exam is passed (stamp, certificate).
  final Widget Function(ExamResult result) passedBadge;

  /// Runs once for each passed attempt, after its result is stored. The
  /// result screen does not wait for it, and it may outlive the screen.
  final Future<void> Function(ExamResult result)? onPassed;

  @override
  ConsumerState<ExamFlow> createState() => _ExamFlowState();
}

class _ExamFlowState extends ConsumerState<ExamFlow> {
  _Part _part = _Part.intro;
  final _listening = <int, int>{};
  final _reading = <int, int>{};
  final _scores = <Skill, double>{};
  final _speakingCtrl = TextEditingController();
  final _writingCtrl = TextEditingController();
  NarrationPlayer? _player;
  SceneVoice? _voice;
  bool _recording = false;
  bool _sending = false;
  bool _writingFailed = false;
  ExamResult? _result;

  @override
  void initState() {
    super.initState();
    _speakingCtrl.addListener(() => setState(() {}));
    _writingCtrl.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _speakingCtrl.dispose();
    _writingCtrl.dispose();
    _player?.dispose();
    _voice?.dispose();
    super.dispose();
  }

  Future<void> _play() async {
    try {
      final p = _player ??= ref.read(audioPlayerFactoryProvider)();
      await p.load(widget.exam.audioUrl);
      await p.play();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Audio unavailable right now.')),
      );
    }
  }

  Future<void> _toggleMic() async {
    final voice = _voice;
    if (voice == null) return;
    if (!_recording) {
      setState(() => _recording = true);
      await voice.startListening();
      return;
    }
    final heard = await voice.stopListening();
    if (!mounted) return;
    setState(() {
      _recording = false;
      if (heard != null && heard.trim().isNotEmpty) {
        final sep = _speakingCtrl.text.trim().isEmpty ? '' : '\n';
        _speakingCtrl.text = '${_speakingCtrl.text.trim()}$sep${heard.trim()}';
      }
    });
  }

  void _next() {
    final exam = widget.exam;
    setState(() {
      switch (_part) {
        case _Part.intro:
          _part = _Part.listening;
        case _Part.listening:
          _scores[Skill.listening] = questionScore(
            exam.listeningQuestions,
            _listening,
          );
          unawaited(_player?.pause());
          _part = _Part.reading;
        case _Part.reading:
          _scores[Skill.reading] = questionScore(
            exam.readingQuestions,
            _reading,
          );
          _voice = ref.read(sceneVoiceFactoryProvider)();
          _part = _Part.speaking;
        case _Part.speaking:
          _scores[Skill.speaking] = speakingScore(
            _speakingCtrl.text,
            exam.speakingPhrases,
          );
          _part = _Part.writing;
        case _Part.writing:
        case _Part.result:
          break;
      }
    });
  }

  Future<void> _submitWriting() async {
    setState(() {
      _sending = true;
      _writingFailed = false;
    });
    try {
      final feedback = await ref
          .read(writingApiProvider)
          .submit(
            text: _writingCtrl.text.trim(),
            prompt: widget.exam.writingPrompt,
            cefr: writingLevel(ref.read(profileProvider).value?.measuredLevel),
          );
      _scores[Skill.writing] = feedback.score01;
      await _finish();
    } on Object {
      if (mounted) setState(() => _writingFailed = true);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _finish() async {
    final result = gradeUnitExam(
      _scores,
      topicsBySkill: widget.exam.topicsBySkill,
    );
    final repo = ref.read(userRepositoryProvider);
    final now = ref.read(nowProvider)();
    // The exam is skill evidence whatever the outcome.
    for (final e in result.scores.entries) {
      unawaited(
        recordSkillEvidence(
          ref,
          SkillEvidence(
            skill: e.key,
            score: e.value,
            at: now,
            source: 'exam:${widget.examId}',
          ),
        ),
      );
    }
    await repo.saveExamResult(widget.examId, result, now);
    if (result.passed) {
      unawaited(_afterPass(result));
    } else {
      await repo.queueReviewPack(result.weakTopics, now);
    }
    if (!mounted) return;
    setState(() {
      _result = result;
      _part = _Part.result;
    });
  }

  Future<void> _afterPass(ExamResult result) async {
    try {
      await widget.onPassed?.call(result);
    } on Object catch (e) {
      debugPrint('Exam ${widget.examId}: onPassed failed: $e');
    }
  }

  Widget _questions(List<ExamQuestion> qs, Map<int, int> answers) {
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, q) in qs.indexed) ...[
          const SizedBox(height: 16),
          Text('${i + 1}. ${q.prompt}', style: text.titleSmall),
          for (final (o, option) in q.options.indexed)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: answers[i] == o
                  ? FilledButton(
                      key: ValueKey('exam-q-$i-$o'),
                      onPressed: () => setState(() => answers[i] = o),
                      child: Text(option),
                    )
                  : OutlinedButton(
                      key: ValueKey('exam-q-$i-$o'),
                      onPressed: () => setState(() => answers[i] = o),
                      child: Text(option),
                    ),
            ),
        ],
      ],
    );
  }

  Widget _nextButton({required bool enabled}) => Padding(
    padding: const EdgeInsets.only(top: 24),
    child: FilledButton(
      key: const ValueKey('exam-next'),
      onPressed: enabled ? _next : null,
      child: const Text('Next'),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final exam = widget.exam;
    Widget section(String key, int n, String title, List<Widget> children) =>
        ListView(
          key: ValueKey('exam-section-$key'),
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
          children: [
            Text('Part $n of 4', style: text.labelLarge),
            Text(title, style: text.headlineSmall),
            ...children,
          ],
        );

    switch (_part) {
      case _Part.intro:
        return ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Text(widget.title, style: text.headlineMedium),
            const SizedBox(height: 8),
            const Text(
              'Four parts: listening, reading, speaking and writing. '
              'Nothing new, only what you have practised. '
              'Pass with 70% overall and at least 50% in each part.',
            ),
            const SizedBox(height: 24),
            FilledButton(
              key: const ValueKey('exam-start'),
              onPressed: _next,
              child: const Text('Start the exam'),
            ),
          ],
        );
      case _Part.listening:
        return section('listening', 1, 'Listening', [
          const SizedBox(height: 8),
          Text('Listen to "${exam.storyTitle}", then answer.'),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            key: const ValueKey('exam-play'),
            onPressed: _play,
            icon: const Icon(Icons.play_arrow),
            label: const Text('Play'),
          ),
          _questions(exam.listeningQuestions, _listening),
          _nextButton(
            enabled: _listening.length == exam.listeningQuestions.length,
          ),
        ]);
      case _Part.reading:
        return section('reading', 2, 'Reading', [
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Text(exam.readingText, style: text.bodyLarge),
            ),
          ),
          _questions(exam.readingQuestions, _reading),
          _nextButton(enabled: _reading.length == exam.readingQuestions.length),
        ]);
      case _Part.speaking:
        final canTalk = _voice != null;
        return section('speaking', 3, 'Speaking', [
          const SizedBox(height: 8),
          Text(exam.speakingTask, style: text.titleMedium),
          const SizedBox(height: 8),
          Text(
            canTalk
                ? 'Tap the microphone and say it in Italian to Gatto.'
                : 'Write what you would say to Gatto, in Italian.',
          ),
          const SizedBox(height: 12),
          if (canTalk)
            OutlinedButton.icon(
              key: const ValueKey('exam-mic'),
              onPressed: _toggleMic,
              icon: Icon(_recording ? Icons.stop : Icons.mic_none),
              label: Text(_recording ? 'Stop' : 'Speak'),
            ),
          const SizedBox(height: 8),
          TextField(
            key: const ValueKey('exam-speaking-input'),
            controller: _speakingCtrl,
            maxLines: 4,
            decoration: const InputDecoration(
              border: OutlineInputBorder(),
              hintText: 'What you said',
            ),
          ),
          _nextButton(enabled: _speakingCtrl.text.trim().isNotEmpty),
        ]);
      case _Part.writing:
        final n = countSentences(_writingCtrl.text);
        final valid =
            n >= minWritingSentences &&
            n <= maxWritingSentences &&
            _writingCtrl.text.trim().length <= maxWritingChars;
        return section('writing', 4, 'Writing', [
          const SizedBox(height: 8),
          Text(exam.writingPrompt, style: text.titleMedium),
          const Text('Write 3 to 5 sentences in Italian.'),
          const SizedBox(height: 12),
          TextField(
            key: const ValueKey('exam-writing-input'),
            controller: _writingCtrl,
            enabled: !_sending,
            maxLines: 6,
            maxLength: maxWritingChars,
            decoration: InputDecoration(
              border: const OutlineInputBorder(),
              helperText: '$n sentences',
            ),
          ),
          if (_writingFailed)
            Text(
              'Gatto could not read it right now. Try again in a moment.',
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          const SizedBox(height: 12),
          FilledButton(
            key: const ValueKey('exam-writing-submit'),
            onPressed: valid && !_sending ? _submitWriting : null,
            child: Text(_sending ? 'Gatto is reading…' : 'Finish the exam'),
          ),
        ]);
      case _Part.result:
        return _ResultView(
          name: widget.name,
          result: _result!,
          badge: widget.passedBadge(_result!),
        );
    }
  }
}

class _ResultView extends StatelessWidget {
  const _ResultView({
    required this.name,
    required this.result,
    required this.badge,
  });

  final String name;
  final ExamResult result;
  final Widget badge;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return ListView(
      key: const ValueKey('exam-result'),
      padding: const EdgeInsets.all(24),
      children: [
        if (result.passed) ...[
          Center(child: badge),
          const SizedBox(height: 16),
          Text(
            'You passed the $name exam!',
            style: text.headlineSmall,
            textAlign: TextAlign.center,
          ),
        ] else ...[
          Text(
            'Not yet. Review a little, then try again.',
            style: text.headlineSmall,
          ),
        ],
        const SizedBox(height: 16),
        for (final s in Skill.values)
          Text('${s.label}: ${((result.scores[s] ?? 0) * 100).round()}%'),
        if (!result.passed) ...[
          const SizedBox(height: 20),
          Text('Review pack ready', style: text.titleMedium),
          const SizedBox(height: 4),
          for (final t in result.weakTopics) Text(t),
          const SizedBox(height: 12),
          FilledButton(
            key: const ValueKey('exam-review'),
            onPressed: () => context.push('/review'),
            child: const Text('Review now'),
          ),
        ],
        const SizedBox(height: 12),
        OutlinedButton(
          onPressed: () => context.go('/course'),
          child: const Text('Back to Course'),
        ),
      ],
    );
  }
}
