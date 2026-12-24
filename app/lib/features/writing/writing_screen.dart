import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../domain/assessment/skill.dart';
import '../../domain/progress/writing_schedule.dart';
import '../../domain/time/local_date.dart';
import 'writing_api.dart';

/// Weekly writing prompts, one per week in turn.
const weeklyWritingPrompts = <String>[
  'Tell Gatto about your week.',
  'Describe your favourite meal.',
  'Write about a place you love.',
  'Introduce yourself to Gatto.',
  'Describe your morning routine.',
];

/// The prompt for the week [today] falls in.
String weeklyWritingPrompt(DateTime today) {
  final week =
      DateTime.utc(
        today.year,
        today.month,
        today.day,
      ).difference(DateTime.utc(2026)).inDays ~/
      7;
  return weeklyWritingPrompts[week % weeklyWritingPrompts.length];
}

/// The level the learner writes at: their measured level, A0 to B1.
String writingLevel(String? measuredLevel) {
  final l = (measuredLevel ?? '').trim().toUpperCase();
  return const {'A0', 'A1', 'A2', 'B1'}.contains(l) ? l : 'A0';
}

/// Weekly writing: 3-5 sentences in Italian, then AI feedback.
class WritingScreen extends ConsumerStatefulWidget {
  const WritingScreen({super.key});

  @override
  ConsumerState<WritingScreen> createState() => _WritingScreenState();
}

class _WritingScreenState extends ConsumerState<WritingScreen> {
  final _controller = TextEditingController();
  bool _sending = false;
  bool _failed = false;
  WritingFeedback? _feedback;

  @override
  void initState() {
    super.initState();
    _controller.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  bool get _valid {
    final text = _controller.text.trim();
    final n = countSentences(text);
    return text.length <= maxWritingChars &&
        n >= minWritingSentences &&
        n <= maxWritingSentences;
  }

  Future<void> _submit(String prompt) async {
    setState(() {
      _sending = true;
      _failed = false;
    });
    final now = ref.read(nowProvider)();
    try {
      final feedback = await ref
          .read(writingApiProvider)
          .submit(
            text: _controller.text.trim(),
            prompt: prompt,
            cefr: writingLevel(ref.read(profileProvider).value?.measuredLevel),
          );
      final repo = ref.read(userRepositoryProvider);
      unawaited(repo.recordWriting(now));
      unawaited(
        recordSkillEvidence(
          ref,
          SkillEvidence(
            skill: Skill.writing,
            score: feedback.score01,
            at: now,
            source: 'writing:${dateOnlyString(now)}',
          ),
        ),
      );
      if (!mounted) return;
      setState(() => _feedback = feedback);
    } on Object {
      if (!mounted) return;
      setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final prompt = weeklyWritingPrompt(ref.watch(nowProvider)());
    // Watched so the level is known by the time the learner submits.
    ref.watch(profileProvider);
    final feedback = _feedback;
    final sentences = countSentences(_controller.text);
    return Scaffold(
      key: const ValueKey('screen-writing'),
      appBar: AppBar(title: const Text('Weekly writing')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
        children: [
          Text(prompt, style: text.titleLarge),
          const SizedBox(height: 4),
          Text('Write 3 to 5 sentences in Italian.', style: text.bodyMedium),
          const SizedBox(height: 16),
          TextField(
            key: const ValueKey('writing-input'),
            controller: _controller,
            enabled: feedback == null && !_sending,
            maxLines: 6,
            maxLength: maxWritingChars,
            decoration: InputDecoration(
              border: const OutlineInputBorder(),
              helperText: '$sentences sentences',
            ),
          ),
          const SizedBox(height: 12),
          if (feedback == null)
            FilledButton(
              key: const ValueKey('writing-submit'),
              onPressed: _valid && !_sending ? () => _submit(prompt) : null,
              child: Text(_sending ? 'Gatto is reading…' : 'Get feedback'),
            ),
          if (_failed) ...[
            const SizedBox(height: 12),
            Text(
              'Feedback is unavailable right now. Try again in a moment.',
              key: const ValueKey('writing-error'),
              style: text.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.error,
              ),
            ),
          ],
          if (feedback != null) _FeedbackView(feedback: feedback),
        ],
      ),
    );
  }
}

class _FeedbackView extends StatelessWidget {
  const _FeedbackView({required this.feedback});

  final WritingFeedback feedback;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final s = feedback.scores;
    return Column(
      key: const ValueKey('writing-feedback'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 8),
        Wrap(
          spacing: 16,
          children: [
            Text('Task ${s.task}/4'),
            Text('Grammar ${s.grammar}/4'),
            Text('Vocabulary ${s.vocabulary}/4'),
          ],
        ),
        if (feedback.corrections.isNotEmpty) ...[
          const SizedBox(height: 20),
          Text('Corrections', style: text.titleMedium),
          for (final c in feedback.corrections)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(c.better),
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    c.said,
                    style: const TextStyle(
                      decoration: TextDecoration.lineThrough,
                    ),
                  ),
                  if (c.note.isNotEmpty) Text(c.note),
                ],
              ),
            ),
        ],
        const SizedBox(height: 20),
        Text('Gatto would write', style: text.titleMedium),
        const SizedBox(height: 4),
        Text(feedback.rewrite, style: text.bodyLarge),
      ],
    );
  }
}
