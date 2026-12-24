import 'package:material_ui/material_ui.dart';

import '../../domain/user/your_plan.dart';

/// "Your plan": starting level, first unit, the level's can-do goals and
/// the daily time, with one way forward.
class YourPlanCard extends StatelessWidget {
  const YourPlanCard({
    super.key,
    required this.plan,
    required this.onContinue,
    this.busy = false,
  });

  final YourPlan plan;
  final VoidCallback onContinue;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final level = plan.level.label;
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 32, 24, 16),
      children: [
        Text('Your plan', style: text.headlineSmall),
        const SizedBox(height: 16),
        Text('Starting level: $level', style: text.titleMedium),
        const SizedBox(height: 4),
        Text('First unit: ${plan.firstUnit.name}', style: text.titleMedium),
        if (plan.aheadOfContent) ...[
          const SizedBox(height: 4),
          Text(
            'Further units are coming soon — you can breeze through '
            '${plan.firstUnit.name}.',
            style: text.bodyMedium,
          ),
        ],
        const SizedBox(height: 20),
        Text('By the end of $level you can:', style: text.titleMedium),
        const SizedBox(height: 4),
        for (final goal in plan.canDo)
          ListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            leading: const Icon(Icons.check_circle_outline),
            title: Text(goal),
          ),
        const SizedBox(height: 12),
        Text('${plan.dailyMinutes} min a day', style: text.bodyLarge),
        const SizedBox(height: 24),
        FilledButton(
          key: const ValueKey('plan-continue'),
          onPressed: busy ? null : onContinue,
          child: const Text('Continue'),
        ),
      ],
    );
  }
}
