import 'package:material_ui/material_ui.dart';

import '../../app/gatto_colors.dart';
import '../../ui/gatto_stage.dart';
import '../gatto/gatto_mood.dart';

/// A warm question before the native App Store review prompt. Answers with
/// `yes` or `not_yet`; only `yes` leads to the native prompt.
class ReviewAsk extends StatelessWidget {
  const ReviewAsk({super.key, required this.onAnswer, this.busy = false});

  final ValueChanged<String> onAnswer;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final c = GattoColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Expanded(child: GattoStage(mood: GattoMood.happy, scrim: false)),
        Padding(
          padding: EdgeInsets.fromLTRB(
            GattoSpace.page,
            GattoSpace.xl,
            GattoSpace.page,
            GattoSpace.lg + MediaQuery.paddingOf(context).bottom,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Enjoying Gatto so far?', style: text.headlineMedium),
              const SizedBox(height: GattoSpace.xs),
              Text(
                'A quick rating helps other learners find us.',
                style: text.bodyLarge?.copyWith(color: c.textMuted),
              ),
              const SizedBox(height: GattoSpace.xl),
              FilledButton(
                onPressed: busy ? null : () => onAnswer('yes'),
                child: const Text('Yes, love it'),
              ),
              const SizedBox(height: GattoSpace.sm),
              OutlinedButton(
                onPressed: busy ? null : () => onAnswer('not_yet'),
                child: const Text('Not yet'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
