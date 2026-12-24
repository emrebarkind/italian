import 'package:material_ui/material_ui.dart';

import '../gatto/gatto_avatar.dart';
import 'onboarding_script.dart';

/// The end of the onboarding first-words scene: a win, the phrases the learner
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
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 32, 24, 16),
      children: [
        const Center(child: GattoAvatar(mood: GattoMood.happy, size: 140)),
        const SizedBox(height: 16),
        Text(_headline, textAlign: TextAlign.center, style: text.headlineSmall),
        if (phrases.isNotEmpty) ...[
          const SizedBox(height: 24),
          Text('Phrases you used', style: text.titleMedium),
          const SizedBox(height: 8),
          for (final p in phrases)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.check_circle_outline),
              title: Text(p),
            ),
        ],
        const SizedBox(height: 24),
        FilledButton(
          key: const ValueKey('win-continue'),
          onPressed: busy ? null : onContinue,
          child: const Text('Continue'),
        ),
      ],
    );
  }
}
