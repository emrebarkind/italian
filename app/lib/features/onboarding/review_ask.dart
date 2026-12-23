import 'package:material_ui/material_ui.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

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
    final theme = ShadTheme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(OnboardingSpace.md),
              child: Column(
                children: [
                  const GattoAvatar(mood: GattoMood.happy, size: 112),
                  const SizedBox(height: OnboardingSpace.lg),
                  Text(
                    'Enjoying Gatto so far?',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.h2.copyWith(fontSize: 28),
                  ),
                  const SizedBox(height: OnboardingSpace.xs),
                  Text(
                    'A quick rating helps other travellers find us.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.muted.copyWith(
                      fontSize: 16,
                      color: theme.colorScheme.mutedForeground,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        PinnedActions(
          children: [
            OnboardingButton(
              label: 'Yes, love it',
              onPressed: busy ? null : () => onAnswer('yes'),
            ),
            const SizedBox(height: OnboardingSpace.xs),
            OnboardingButton(
              label: 'Not yet',
              primary: false,
              onPressed: busy ? null : () => onAnswer('not_yet'),
            ),
          ],
        ),
      ],
    );
  }
}
