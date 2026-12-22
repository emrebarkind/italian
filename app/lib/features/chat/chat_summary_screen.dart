import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../giulia/giulia_avatar.dart';
import 'chat_api.dart';

/// After a conversation: the words the learner used and Giulia's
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
            GiuliaAvatar(mood: GiuliaMood.thinking, size: 120),
            SizedBox(height: 16),
            Text('Giulia is writing your summary…'),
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
          const GiuliaAvatar(mood: GiuliaMood.happy, size: 120, animate: false),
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
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const Center(child: GiuliaAvatar(mood: GiuliaMood.happy, size: 96)),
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
        const SizedBox(height: 24),
        Text('Corrections', style: text.titleLarge),
        const SizedBox(height: 8),
        if (summary.corrections.isEmpty)
          const Text('No corrections. Bravissimo!')
        else
          for (final c in summary.corrections)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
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
                        Expanded(
                          child: Text(
                            c.better,
                            style: text.bodyLarge?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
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
      ],
    );
  }
}
