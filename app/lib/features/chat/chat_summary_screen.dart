import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../domain/assessment/skill.dart';
import '../gatto/gatto_avatar.dart';
import 'chat_api.dart';

/// After a conversation: the words the learner used and Gatto's
/// corrections, read from the session document once the server writes them.
class ChatSummaryScreen extends ConsumerStatefulWidget {
  const ChatSummaryScreen({
    super.key,
    required this.sessionId,
    this.timeout = const Duration(seconds: 20),
  });

  final String sessionId;
  final Duration timeout;

  @override
  ConsumerState<ChatSummaryScreen> createState() => _ChatSummaryScreenState();
}

class _ChatSummaryScreenState extends ConsumerState<ChatSummaryScreen> {
  StreamSubscription<ChatSessionDoc?>? _sub;
  Timer? _timer;
  ChatSessionDoc? _doc;
  bool _timedOut = false;
  bool _evidenceRecorded = false;

  /// A scored summary is speaking evidence (score / 100), recorded once.
  void _recordSpeaking(ChatSessionDoc doc) {
    final score = doc.summary?.score;
    if (_evidenceRecorded || !doc.summaryWritten || score == null) return;
    _evidenceRecorded = true;
    unawaited(
      recordSkillEvidence(
        ref,
        SkillEvidence(
          skill: Skill.speaking,
          score: score / 100,
          at: ref.read(nowProvider)(),
          source: 'chat:${widget.sessionId}',
        ),
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    _sub = ref
        .read(chatApiProvider)
        .watchSession(widget.sessionId)
        .listen(
          (doc) {
            if (!mounted) return;
            setState(() => _doc = doc);
            if (doc != null) _recordSpeaking(doc);
            if (doc?.summaryWritten ?? false) _timer?.cancel();
          },
          onError: (Object _) {
            if (mounted) setState(() => _timedOut = true);
          },
        );
    _timer = Timer(widget.timeout, () {
      if (mounted) setState(() => _timedOut = true);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    unawaited(_sub?.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final doc = _doc;
    final Widget body;
    if (doc != null && doc.summaryWritten) {
      final summary = doc.summary;
      body = summary == null
          ? const _Message(
              key: ValueKey('summary-none'),
              text: 'Grazie for the chat! There is no summary this time.',
            )
          : _SummaryView(summary: summary);
    } else if (_timedOut) {
      body = const _Message(
        key: ValueKey('summary-timeout'),
        text:
            'Your summary is taking longer than usual. '
            'It will be saved, so you can carry on.',
      );
    } else {
      body = const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            GattoAvatar(mood: GattoMood.thinking, size: 120),
            SizedBox(height: 16),
            Text('Gatto is writing your summary…'),
          ],
        ),
      );
    }
    return Scaffold(
      key: const ValueKey('screen-chat-summary'),
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: const Text('Chat summary'),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(child: body),
            Padding(
              padding: const EdgeInsets.all(16),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () => context.go('/today'),
                  child: const Text('Continue'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({super.key, required this.text});
  final String text;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const GattoAvatar(mood: GattoMood.happy, size: 120, animate: false),
          const SizedBox(height: 16),
          Text(text, textAlign: TextAlign.center),
        ],
      ),
    ),
  );
}

class _SummaryView extends StatelessWidget {
  const _SummaryView({required this.summary});
  final ChatSummary summary;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final score = summary.score;
    final mood = switch (score) {
      null || >= 80 => GattoMood.happy,
      >= 50 => GattoMood.idle,
      _ => GattoMood.thinking,
    };
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Center(child: GattoAvatar(mood: mood, size: 96)),
        if (score != null) ...[
          const SizedBox(height: 12),
          Text(
            'Conversation score',
            style: text.titleLarge,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 12),
          Stack(
            alignment: Alignment.center,
            children: [
              SizedBox.square(
                dimension: 80,
                child: CircularProgressIndicator(
                  key: const ValueKey('summary-score'),
                  value: score / 100,
                  backgroundColor: Theme.of(context)
                      .colorScheme
                      .surfaceContainerHighest,
                  strokeWidth: 6,
                ),
              ),
              Text('$score', style: text.headlineMedium),
            ],
          ),
          if (summary.scoreReason case final reason?)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(reason, textAlign: TextAlign.center),
            ),
        ],
        const SizedBox(height: 16),
        Text('Words you used', style: text.titleLarge),
        const SizedBox(height: 8),
        if (summary.usedWords.isEmpty)
          const Text('None of today\'s words yet. Next time!')
        else
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final w in summary.usedWords)
                Chip(
                  label: Text(w.italian),
                  avatar: const Icon(Icons.check, size: 18),
                ),
            ],
          ),
        if (summary.primaryError case final e?) ...[
          const SizedBox(height: 24),
          Card(
            key: const ValueKey('summary-did-you-mean'),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('You said: ${e.span}', style: text.bodyMedium),
                  const SizedBox(height: 6),
                  Text(
                    'Did you mean "${e.didYouMean}"',
                    style: text.titleMedium,
                  ),
                  const SizedBox(height: 6),
                  Text(e.reasonEn, style: text.bodyMedium),
                ],
              ),
            ),
          ),
        ],
        const SizedBox(height: 24),
        Text('Corrections', style: text.titleLarge),
        const SizedBox(height: 8),
        if (summary.corrections.isEmpty)
          const Text('No corrections. Bravissimo!')
        else
          for (final (index, c) in summary.corrections.indexed)
            Card(
              key: ValueKey('summary-correction-$index'),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('You said', style: text.labelMedium),
                    Text(
                      c.said,
                      style: text.bodyLarge?.copyWith(
                        decoration: TextDecoration.lineThrough,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        const Icon(Icons.arrow_forward, size: 18),
                        const SizedBox(width: 6),
                        Text('More natural', style: text.labelMedium),
                      ],
                    ),
                    Text(
                      c.better,
                      style: text.bodyLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        if (summary.corrections.any((c) => c.wordId != null)) ...[
          const SizedBox(height: 12),
          Text(
            'Words you mixed up were added to your cards.',
            style: text.bodySmall,
          ),
        ],
        if (summary.savedPhrases.isNotEmpty) ...[
          const SizedBox(height: 24),
          Text(
            'Phrases to keep',
            key: const ValueKey('summary-phrases'),
            style: text.titleLarge,
          ),
          for (final phrase in summary.savedPhrases)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(phrase, style: text.bodyLarge),
            ),
        ],
      ],
    );
  }
}
