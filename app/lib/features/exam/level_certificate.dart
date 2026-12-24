import 'package:material_ui/material_ui.dart';

import '../../domain/assessment/skill.dart';
import '../../domain/curriculum/cefr.dart';

const _months = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

/// "24 December 2026".
String certificateDate(DateTime d) =>
    '${d.day} ${_months[d.month - 1]} ${d.year}';

/// The "level complete" certificate: shown in the app (sharing needs a
/// package the owner has not approved yet).
class LevelCertificate extends StatelessWidget {
  const LevelCertificate({
    super.key,
    required this.name,
    required this.level,
    required this.date,
    required this.scores,
  });

  final String name;
  final Cefr level;
  final DateTime date;
  final Map<Skill, double> scores;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return Container(
      key: const ValueKey('level-certificate'),
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: scheme.primary, width: 2),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('Certificate', style: text.labelLarge),
          const SizedBox(height: 8),
          Text(
            '$name completed ${level.label}',
            style: text.headlineSmall,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 4),
          Text(certificateDate(date), style: text.bodyMedium),
          const SizedBox(height: 16),
          Wrap(
            spacing: 16,
            runSpacing: 4,
            alignment: WrapAlignment.center,
            children: [
              for (final s in Skill.values)
                if (scores[s] != null)
                  Text('${s.label} ${(scores[s]! * 100).round()}%'),
            ],
          ),
        ],
      ),
    );
  }
}
