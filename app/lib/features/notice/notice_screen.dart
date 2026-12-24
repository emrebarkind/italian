import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/progress_retry.dart';
import '../../app/providers.dart';
import '../../domain/content/models.dart';
import '../../domain/content/notice_examples.dart';
import '../../domain/progress/daily_flow.dart';
import '../journey/journey_progress.dart';

/// The Notice step: a question about the story, a few example sentences
/// from it, and the rule behind a button.
class NoticeScreen extends ConsumerWidget {
  const NoticeScreen({super.key, required this.dayId});

  final String dayId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final key = parseDayId(dayId);
    return Scaffold(
      key: const ValueKey('screen-notice'),
      appBar: AppBar(title: const Text('Notice')),
      body: key == null
          ? const Center(child: Text('This lesson does not exist.'))
          : ref
                .watch(dayContentProvider(key))
                .when(
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (_, _) => ProgressRetry(
                    onRetry: () => ref.invalidate(dayContentProvider(key)),
                  ),
                  data: (day) {
                    final notice = day.notice;
                    if (notice == null) {
                      return const Center(
                        child: Text('Nothing to notice today.'),
                      );
                    }
                    return _NoticeView(dayId: dayId, day: day, notice: notice);
                  },
                ),
    );
  }
}

class _NoticeView extends ConsumerStatefulWidget {
  const _NoticeView({
    required this.dayId,
    required this.day,
    required this.notice,
  });

  final String dayId;
  final Day day;
  final Notice notice;

  @override
  ConsumerState<_NoticeView> createState() => _NoticeViewState();
}

class _NoticeViewState extends ConsumerState<_NoticeView> {
  bool _showRule = false;
  bool _finished = false;

  void _done() {
    if (_finished) return;
    _finished = true;
    final done =
        ref.read(daysProgressProvider).value?[widget.dayId]?.doneSteps ??
        const <FlowStep>{};
    if (!done.contains(FlowStep.notice)) {
      ref
          .read(flowTrackerProvider)
          .stepCompleted(widget.dayId, FlowStep.notice);
    }
    unawaited(
      ref
          .read(userRepositoryProvider)
          .markStepDone(widget.dayId, FlowStep.notice),
    );
    context.go('/today');
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final examples = noticeExamples(widget.day.story?.body ?? '');
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
      children: [
        if (widget.day.grammarFocus != null) ...[
          Text(widget.day.grammarFocus!, style: text.labelLarge),
          const SizedBox(height: 8),
        ],
        Text(widget.notice.question, style: text.titleLarge),
        const SizedBox(height: 16),
        for (final (i, e) in examples.indexed)
          Card(
            key: ValueKey('notice-example-$i'),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Text(e, style: text.bodyLarge),
            ),
          ),
        const SizedBox(height: 20),
        if (_showRule)
          Card(
            key: const ValueKey('notice-rule'),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Text(widget.notice.rule, style: text.bodyLarge),
            ),
          )
        else
          OutlinedButton(
            onPressed: () => setState(() => _showRule = true),
            child: const Text('Show the rule'),
          ),
        const SizedBox(height: 12),
        FilledButton(
          key: const ValueKey('notice-done'),
          onPressed: _done,
          child: const Text('Got it'),
        ),
      ],
    );
  }
}
