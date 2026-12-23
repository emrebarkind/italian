import 'package:material_ui/material_ui.dart';

import '../../domain/user/readiness_plan.dart';

/// The post-win plan: one headline, one focus line, one way forward.
class ReadinessPlanCard extends StatelessWidget {
  const ReadinessPlanCard({
    super.key,
    required this.plan,
    required this.onContinue,
    this.busy = false,
  });

  final ReadinessPlan plan;
  final VoidCallback onContinue;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 32, 24, 16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(plan.headline, style: text.titleLarge),
                const SizedBox(height: 8),
                Text(plan.focus, style: text.bodyLarge),
              ],
            ),
          ),
        ),
        const SizedBox(height: 24),
        FilledButton(
          key: const ValueKey('readiness-continue'),
          onPressed: busy ? null : onContinue,
          child: const Text('Continue'),
        ),
      ],
    );
  }
}
