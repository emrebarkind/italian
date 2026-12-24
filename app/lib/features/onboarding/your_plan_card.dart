import 'package:material_ui/material_ui.dart';

import '../../app/gatto_colors.dart';
import '../../ui/gatto_stage.dart';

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
    final c = GattoColors.of(context);
    final level = plan.level.label;
    Widget fact(String label, String value) => Expanded(
      child: Container(
        padding: const EdgeInsets.all(GattoSpace.lg),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(GattoRadius.control),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: text.bodySmall),
            const SizedBox(height: 2),
            Text(value, style: text.titleMedium),
          ],
        ),
      ),
    );
    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(
          GattoSpace.page,
          GattoSpace.xl,
          GattoSpace.page,
          GattoSpace.lg,
        ),
        children: [
          const Align(
            alignment: Alignment.centerLeft,
            child: GattoPortrait(size: 96, ring: true),
          ),
          const SizedBox(height: GattoSpace.xl),
          Text('Your plan', style: text.headlineMedium),
          const SizedBox(height: GattoSpace.lg),
          Row(
            children: [
              fact('Level', 'Starting level: $level'),
              const SizedBox(width: GattoSpace.sm),
              fact('Daily', '${plan.dailyMinutes} min a day'),
            ],
          ),
          const SizedBox(height: GattoSpace.sm),
          Row(children: [fact('Unit', 'First unit: ${plan.firstUnit.name}')]),
          if (plan.aheadOfContent) ...[
            const SizedBox(height: GattoSpace.md),
            Text(
              'Further units are coming soon — you can breeze through '
              '${plan.firstUnit.name}.',
              style: text.bodyMedium?.copyWith(color: c.textMuted),
            ),
          ],
          const SizedBox(height: GattoSpace.xl),
          Text('By the end of $level you can:', style: text.titleMedium),
          const SizedBox(height: GattoSpace.sm),
          for (final goal in plan.canDo)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 22,
                    height: 22,
                    margin: const EdgeInsets.only(top: 1),
                    decoration: BoxDecoration(
                      color: c.accent,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.check_rounded,
                      size: 15,
                      color: c.onAccent,
                    ),
                  ),
                  const SizedBox(width: GattoSpace.md),
                  Expanded(child: Text(goal, style: text.bodyLarge)),
                ],
              ),
            ),
          const SizedBox(height: GattoSpace.xl),
          FilledButton(
            key: const ValueKey('plan-continue'),
            onPressed: busy ? null : onContinue,
            child: const Text('Continue'),
          ),
        ],
      ),
    );
  }
}
