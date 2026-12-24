import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/gatto_colors.dart';
import '../../app/providers.dart';
import '../../domain/content/models.dart';
import '../../domain/content/notice_examples.dart';
import '../../domain/progress/daily_flow.dart';
import '../../ui/gatto_bubble.dart';
import '../../ui/gatto_button.dart';
import '../../ui/gatto_card.dart';
import '../../ui/gatto_stage.dart';
import '../../ui/gatto_state_view.dart';
import '../../domain/progress/region_progress.dart';

/// The Notice step: a question about the story, a few example sentences
/// from it, and the rule behind a button.
class NoticeScreen extends ConsumerWidget {
  const NoticeScreen({super.key, required this.dayId});

  final String dayId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final key = parseDayId(dayId);
    void toCourse() => context.go('/course');
    return Scaffold(
      key: const ValueKey('screen-notice'),
      appBar: AppBar(title: const Text('Notice')),
      body: key == null
          ? GattoStateView(
              title: 'This lesson does not exist.',
              actionLabel: 'Back to Course',
              onAction: toCourse,
            )
          : ref
                .watch(dayContentProvider(key))
                .when(
                  loading: GattoStateView.loading,
                  error: (_, _) => GattoStateView(
                    title: 'I could not load this lesson.',
                    message: 'Check your connection and try again.',
                    actionLabel: 'Try again',
                    actionKey: const ValueKey('progress-retry'),
                    onAction: () => ref.invalidate(dayContentProvider(key)),
                  ),
                  data: (day) {
                    final notice = day.notice;
                    if (notice == null) {
                      return GattoStateView(
                        title: 'Nothing to notice today.',
                        actionLabel: 'Back to Course',
                        onAction: toCourse,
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
    final replay =
        ref
            .read(daysProgressProvider)
            .value?[widget.dayId]
            ?.isReplay(FlowStep.notice) ??
        false;
    if (!replay) {
      ref
          .read(flowTrackerProvider)
          .stepCompleted(widget.dayId, FlowStep.notice);
      unawaited(
        ref
            .read(userRepositoryProvider)
            .markStepDone(widget.dayId, FlowStep.notice),
      );
    }
    context.go('/course');
  }

  @override
  Widget build(BuildContext context) {
    // Keeps the progress loaded for _done.
    ref.watch(daysProgressProvider);
    final c = GattoColors.of(context);
    final text = Theme.of(context).textTheme;
    final examples = noticeExamples(widget.day.story?.body ?? '');
    final bridge = widget.day.bridge;
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(
              GattoSpace.page,
              GattoSpace.lg,
              GattoSpace.page,
              GattoSpace.xl,
            ),
            children: [
              if (bridge != null) ...[
                _Bridge(text: bridge),
                const SizedBox(height: GattoSpace.xl),
              ],
              if (widget.day.grammarFocus != null) ...[
                Text(
                  widget.day.grammarFocus!,
                  style: text.labelLarge?.copyWith(color: c.textMuted),
                ),
                const SizedBox(height: GattoSpace.sm),
              ],
              Text(widget.notice.question, style: text.headlineSmall),
              const SizedBox(height: GattoSpace.lg),
              for (final (i, e) in examples.indexed) ...[
                GattoCard(
                  key: ValueKey('notice-example-$i'),
                  padding: const EdgeInsets.all(GattoSpace.lg),
                  child: Text(e, style: text.bodyLarge),
                ),
                const SizedBox(height: GattoSpace.sm),
              ],
              const SizedBox(height: GattoSpace.md),
              if (_showRule)
                GattoCard(
                  key: const ValueKey('notice-rule'),
                  padding: const EdgeInsets.all(GattoSpace.lg),
                  child: Text(widget.notice.rule, style: text.bodyLarge),
                )
              else
                GattoButton(
                  label: 'Show the rule',
                  kind: GattoButtonKind.quiet,
                  onPressed: () => setState(() => _showRule = true),
                ),
            ],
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
            key: const ValueKey('notice-done'),
            label: 'Got it',
            onPressed: _done,
          ),
        ),
      ],
    );
  }
}

/// Gatto, as the speaker, links today's grammar to English.
class _Bridge extends StatelessWidget {
  const _Bridge({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) => Row(
    key: const ValueKey('notice-bridge'),
    crossAxisAlignment: CrossAxisAlignment.end,
    children: [
      const GattoPortrait(size: 48, ring: true),
      const SizedBox(width: GattoSpace.sm),
      Expanded(child: GattoBubble.text(text, fontSize: 16)),
    ],
  );
}
