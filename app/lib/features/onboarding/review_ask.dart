import 'package:material_ui/material_ui.dart';

/// A warm question before the native App Store review prompt. Answers with
/// `yes` or `not_yet`; only `yes` leads to the native prompt.
class ReviewAsk extends StatelessWidget {
  const ReviewAsk({super.key, required this.onAnswer, this.busy = false});

  final ValueChanged<String> onAnswer;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 48, 24, 16),
      children: [
        Text(
          'Enjoying Gatto so far?',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 24),
        FilledButton(
          onPressed: busy ? null : () => onAnswer('yes'),
          child: const Text('Yes, love it'),
        ),
        const SizedBox(height: 8),
        OutlinedButton(
          onPressed: busy ? null : () => onAnswer('not_yet'),
          child: const Text('Not yet'),
        ),
      ],
    );
  }
}
