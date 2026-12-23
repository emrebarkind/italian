import 'package:material_ui/material_ui.dart';

import '../../app/region_palette.dart';
import '../gatto/gatto_avatar.dart';
import 'onboarding_kit.dart';

/// A warm question before the native App Store review prompt. Answers with
/// `yes` or `not_yet`; only `yes` leads to the native prompt.
class ReviewAsk extends StatelessWidget {
  const ReviewAsk({super.key, required this.onAnswer, this.busy = false});

  final ValueChanged<String> onAnswer;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(OnboardingSpace.md),
              child: Column(
                children: [
                  const GattoAvatar(mood: GattoMood.happy, size: 128),
                  const SizedBox(height: OnboardingSpace.lg),
                  Text(
                    'Enjoying Gatto so far?',
                    textAlign: TextAlign.center,
                    style: text.headlineMedium?.copyWith(
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: OnboardingSpace.xs),
                  Text(
                    'A quick rating helps other travellers find us.',
                    textAlign: TextAlign.center,
                    style: text.bodyLarge?.copyWith(color: AppColors.inkMuted),
                  ),
                ],
              ),
            ),
          ),
        ),
        PinnedActions(
          children: [
            FilledButton(
              onPressed: busy ? null : () => onAnswer('yes'),
              child: const Text('Yes, love it'),
            ),
            const SizedBox(height: OnboardingSpace.xs),
            TextButton(
              onPressed: busy ? null : () => onAnswer('not_yet'),
              child: const Text('Not yet'),
            ),
          ],
        ),
      ],
    );
  }
}
