import 'package:material_ui/material_ui.dart';

import '../../domain/assessment/skill.dart';

/// The four-skill panel: each skill's level, the weakest one highlighted.
class SkillPanel extends StatelessWidget {
  const SkillPanel({super.key, required this.levels});

  final Map<Skill, double?> levels;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final weakest = weakestSkill(levels);
    return Column(
      key: const ValueKey('skill-panel'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final s in Skill.values)
          Builder(
            builder: (context) {
              final level = levels[s];
              final isWeakest = s == weakest;
              return Container(
                key: ValueKey(
                  isWeakest ? 'skill-${s.name}-weakest' : 'skill-${s.name}',
                ),
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: isWeakest ? scheme.primary : scheme.outlineVariant,
                    width: isWeakest ? 2 : 1,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(child: Text(s.label, style: text.titleSmall)),
                        if (isWeakest) ...[
                          Text('Focus here', style: text.labelSmall),
                          const SizedBox(width: 8),
                        ],
                        Text(
                          level == null
                              ? 'Not measured yet'
                              : '${(level * 100).round()}%',
                          style: text.bodyMedium,
                        ),
                      ],
                    ),
                    if (level != null) ...[
                      const SizedBox(height: 6),
                      LinearProgressIndicator(value: level),
                    ],
                  ],
                ),
              );
            },
          ),
      ],
    );
  }
}
