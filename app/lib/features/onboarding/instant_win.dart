import 'package:material_ui/material_ui.dart';

import '../../app/region_palette.dart';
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
    final text = Theme.of(context).textTheme;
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
              Center(
                child: Container(
                  width: 176,
                  height: 176,
                  alignment: Alignment.center,
                  decoration: const BoxDecoration(
                    color: AppColors.gattoYellowSoft,
                    shape: BoxShape.circle,
                  ),
                  child: const GattoAvatar(mood: GattoMood.happy, size: 140),
                ),
              ),
              const SizedBox(height: OnboardingSpace.lg),
              Center(child: Eyebrow(phrases.isEmpty ? 'Nice try' : 'Bravo')),
              const SizedBox(height: OnboardingSpace.xs),
              Text(
                _headline,
                textAlign: TextAlign.center,
                style: text.headlineMedium?.copyWith(
                  height: 1.2,
                  fontWeight: FontWeight.w500,
                ),
              ),
              if (phrases.isNotEmpty) ...[
                const SizedBox(height: OnboardingSpace.xl),
                Text(
                  'Phrases you used',
                  style: text.titleSmall?.copyWith(
                    color: AppColors.inkMuted,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: OnboardingSpace.xs),
                for (var i = 0; i < phrases.length; i++) ...[
                  if (i > 0)
                    const Divider(
                      height: 1,
                      thickness: 1,
                      color: AppColors.stone,
                    ),
                  _PhraseRow(phrases[i]),
                ],
              ],
            ],
          ),
        ),
        PinnedActions(
          children: [
            FilledButton(
              key: const ValueKey('win-continue'),
              onPressed: busy ? null : onContinue,
              child: const Text('Continue'),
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
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 14),
    child: Row(
      children: [
        Container(
          width: 28,
          height: 28,
          decoration: const BoxDecoration(
            color: AppColors.gattoYellow,
            shape: BoxShape.circle,
          ),
          child: const Icon(
            Icons.check,
            size: 18,
            color: AppColors.onGattoYellow,
          ),
        ),
        const SizedBox(width: OnboardingSpace.sm),
        Expanded(
          child: Text(
            phrase,
            style: Theme.of(context).textTheme.bodyLarge
                ?.copyWith(fontSize: 17, fontWeight: FontWeight.w500),
          ),
        ),
      ],
    ),
  );
}
