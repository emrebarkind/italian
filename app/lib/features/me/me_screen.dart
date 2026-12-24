import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/region_palette.dart';
import '../../domain/progress/region_progress.dart';
import 'memories_screen.dart';
import '../../domain/assessment/level_exam.dart';
import '../../domain/curriculum/cefr.dart';
import '../exam/level_certificate.dart';
import 'region_stamp.dart';
import 'skill_panel.dart';

/// The profile: name, streak, Rome progress, stamps, memories.
class MeScreen extends ConsumerWidget {
  const MeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(profileProvider).value;
    final days = ref.watch(daysProgressProvider).value ?? const {};
    final text = Theme.of(context).textTheme;
    final done = [
      for (var n = 1; n <= daysPerRegion; n++)
        if (days[dayIdFor('rome', n)]?.completedAtLocal != null) n,
    ].length;
    final streak = profile?.streak;

    Widget stat(Key key, String value, String label) => Expanded(
      child: Column(
        key: key,
        children: [
          Text(value, style: text.headlineMedium),
          Text(label, style: text.bodySmall),
        ],
      ),
    );

    return Scaffold(
      key: const ValueKey('screen-me'),
      appBar: AppBar(
        leading: IconButton(
          key: const ValueKey('me-back'),
          tooltip: 'Back',
          icon: const Icon(CupertinoIcons.back),
          onPressed: () =>
              context.canPop() ? context.pop() : context.go('/course'),
        ),
        title: const Text('Me'),
        actions: [
          IconButton(
            key: const ValueKey('open-settings'),
            tooltip: 'Settings',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => context.push('/me/settings'),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          Text(profile?.name ?? '', style: text.headlineLarge),
          const SizedBox(height: 16),
          Row(
            children: [
              stat(
                const ValueKey('me-streak'),
                '${streak?.current ?? 0}',
                'Day streak',
              ),
              stat(
                const ValueKey('me-longest'),
                '${streak?.longest ?? 0}',
                'Longest',
              ),
              stat(
                const ValueKey('me-freezes'),
                '${streak?.freezes ?? 0}',
                'Freezes',
              ),
            ],
          ),
          const SizedBox(height: 24),
          Text('Your skills', style: text.titleLarge),
          const SizedBox(height: 8),
          SkillPanel(levels: ref.watch(skillLevelsProvider)),
          const SizedBox(height: 24),
          Text('Rome', style: text.titleLarge),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: LinearProgressIndicator(
                  value: done / daysPerRegion,
                  color: RegionPalette.rome.accent,
                  backgroundColor: RegionPalette.rome.accentSoft,
                ),
              ),
              const SizedBox(width: 12),
              Text('$done/$daysPerRegion', style: text.titleMedium),
            ],
          ),
          const SizedBox(height: 24),
          Text('Stamps', style: text.titleLarge),
          const SizedBox(height: 12),
          Wrap(
            spacing: 20,
            runSpacing: 16,
            children: [
              RegionStamp(
                regionId: 'rome',
                label: 'Rome',
                // Earned by passing the unit exam (spec §4).
                earned:
                    ref.watch(examResultsProvider).value?['rome']?.passed ??
                    false,
              ),
              const RegionStamp(
                regionId: 'tuscany',
                label: 'Tuscany',
                earned: false,
              ),
            ],
          ),
          for (final level in Cefr.values)
            if (ref.watch(examResultsProvider).value?[levelExamId(level)]
                case final r? when r.passed) ...[
              const SizedBox(height: 24),
              LevelCertificate(
                name: profile?.name ?? '',
                level: level,
                date: (r.takenAt ?? ref.read(nowProvider)().toUtc()).toLocal(),
                scores: r.scores,
              ),
            ],
          const SizedBox(height: 24),
          Text('What Gatto remembers', style: text.titleLarge),
          const SizedBox(height: 8),
          const MemoriesList(),
        ],
      ),
    );
  }
}
