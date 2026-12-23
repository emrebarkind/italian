import 'package:material_ui/material_ui.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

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
                  const GattoOnStage(),
                  const SizedBox(height: OnboardingSpace.lg),
                  Text(
                    'Enjoying Gatto so far?',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 30,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.5,
                    ),
                  ),
                  const SizedBox(height: OnboardingSpace.xs),
                  Text(
                    'A quick rating helps other travellers find us.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w500,
                      color: theme.colorScheme.foreground.withValues(
                        alpha: 0.75,
                      ),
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
              kind: OnboardingButtonKind.dark,
              onPressed: busy ? null : () => onAnswer('yes'),
            ),
            const SizedBox(height: OnboardingSpace.xs),
            OnboardingButton(
              label: 'Not yet',
              kind: OnboardingButtonKind.ghost,
              onPressed: busy ? null : () => onAnswer('not_yet'),
            ),
          ],
        ),
      ],
    );
  }
}
