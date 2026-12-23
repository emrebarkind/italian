import 'package:material_ui/material_ui.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../gatto/gatto_avatar.dart';
import 'onboarding_kit.dart';
import 'onboarding_script.dart';

/// The end of the onboarding café scene: a win, the phrases the learner
/// used, and one way forward. [onContinue] is the hook the paywall will
/// take over; today onboarding saves the profile and opens Today.
class InstantWin extends StatelessWidget {
  const InstantWin({
    super.key,
    required this.phrases,
    required this.onContinue,
    this.completed = true,
    this.busy = false,
  });

  final List<String> phrases;
  final VoidCallback onContinue;

  /// False when the time ran out before the last turn.
  final bool completed;

  /// Disables Continue, e.g. while the profile is saving.
  final bool busy;

  String get _headline {
    if (phrases.isNotEmpty) {
      final hero = phrases.last.replaceFirst(RegExp(r'[.!?]+$'), '');
      return 'You said "$hero" — in Italian!';
    }
    if (completed) return winLine.text;
    return "Time's up! You'll nail it next time.";
  }

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(
              OnboardingSpace.md,
              OnboardingSpace.xl,
              OnboardingSpace.md,
              OnboardingSpace.md,
            ),
            children: [
              const Center(
                child: GattoAvatar(mood: GattoMood.happy, size: 128),
              ),
              const SizedBox(height: OnboardingSpace.md),
              Center(child: StepBadge(phrases.isEmpty ? 'Nice try' : 'Bravo')),
              const SizedBox(height: OnboardingSpace.sm),
              Text(
                _headline,
                textAlign: TextAlign.center,
                style: theme.textTheme.h2.copyWith(fontSize: 28, height: 1.2),
              ),
              if (phrases.isNotEmpty) ...[
                const SizedBox(height: OnboardingSpace.lg),
                ShadCard(
                  title: Text(
                    'Phrases you used',
                    style: theme.textTheme.small.copyWith(
                      color: theme.colorScheme.mutedForeground,
                    ),
                  ),
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                  child: Column(
                    children: [
                      const SizedBox(height: 4),
                      for (var i = 0; i < phrases.length; i++) ...[
                        if (i > 0)
                          const ShadSeparator.horizontal(
                            margin: EdgeInsets.zero,
                          ),
                        _PhraseRow(phrases[i]),
                      ],
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        PinnedActions(
          children: [
            OnboardingButton(
              key: const ValueKey('win-continue'),
              label: 'Continue',
              onPressed: busy ? null : onContinue,
            ),
          ],
        ),
      ],
    );
  }
}

class _PhraseRow extends StatelessWidget {
  const _PhraseRow(this.phrase);

  final String phrase;

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          Icon(
            LucideIcons.circleCheck,
            size: 20,
            color: theme.colorScheme.foreground,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              phrase,
              style: theme.textTheme.p.copyWith(
                fontSize: 16,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
