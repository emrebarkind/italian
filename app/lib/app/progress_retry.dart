import 'package:material_ui/material_ui.dart';

/// Shown when the learner's progress could not be loaded, instead of an
/// endless spinner.
class ProgressRetry extends StatelessWidget {
  const ProgressRetry({super.key, required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            "We couldn't load your progress. Check your connection.",
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 12),
          FilledButton(
            key: const ValueKey('progress-retry'),
            onPressed: onRetry,
            child: const Text('Try again'),
          ),
        ],
      ),
    ),
  );
}
