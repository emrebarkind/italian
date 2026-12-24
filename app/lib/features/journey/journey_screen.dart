import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/region_palette.dart';
import '../../data/content_repository.dart';
import '../../domain/assessment/level_exam.dart';
import '../../domain/curriculum/cefr.dart';
import '../../domain/curriculum/units.dart';
import '../../domain/content/models.dart';
import '../../domain/progress/day_unlock_policy.dart';
import 'journey_progress.dart';

typedef _StaticRegion = ({String id, String name, String area});

/// Journey order; shown even when the CMS has not published a region yet.
const List<_StaticRegion> _staticRegions = [
  (id: 'rome', name: 'Rome', area: 'Lazio'),
  (id: 'tuscany', name: 'Tuscany', area: 'Tuscany'),
  (id: 'milan', name: 'Milan', area: 'Lombardy'),
  (id: 'venice', name: 'Venice', area: 'Veneto'),
  (id: 'naples', name: 'Naples', area: 'Campania'),
  (id: 'puglia', name: 'Puglia', area: 'Puglia'),
  (id: 'sicily', name: 'Sicily', area: 'Sicily'),
  (id: 'sardinia', name: 'Sardinia', area: 'Sardinia'),
];

class JourneyScreen extends ConsumerWidget {
  const JourneyScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // A content outage must not hide the map: fall back to the static list.
    final fetched = ref.watch(regionsProvider).value ?? const <Region>[];
    final progress = ref.watch(daysProgressProvider).value ?? const {};
    final now = ref.watch(currentDateProvider);
    final byId = {for (final r in fetched) r.id: r};

    final romeDays = regionAvailability(
      regionId: 'rome',
      progress: progress,
      now: now,
    );
    final romeFinished = romeDays.values.every(
      (a) => a == DayAvailability.completed,
    );

    return Scaffold(
      key: const ValueKey('screen-journey'),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
          children: [
            Text(
              'Your course',
              style: Theme.of(context).textTheme.headlineLarge,
            ),
            const SizedBox(height: 4),
            Text(
              'Eight regions, one postcard at a time.',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 20),
            for (final s in _staticRegions) ...[
              _RegionCard(
                id: s.id,
                name: byId[s.id]?.name ?? s.name,
                area: s.area,
                cefr: byId[s.id]?.cefr,
                open: byId[s.id]?.isOpen ?? s.id == 'rome',
                days: s.id == 'rome' ? romeDays : null,
              ),
              if (s.id == 'rome')
                _ExamEntry(
                  unitId: 'rome',
                  name: 'Rome',
                  unlocked: romeFinished,
                ),
              if (s.id == 'rome') const _LevelExamEntry(level: Cefr.a0),
              if (s.id == 'rome' && romeFinished) const _ComingSoonCard(),
              const SizedBox(height: 14),
            ],
          ],
        ),
      ),
    );
  }
}

class _RegionCard extends StatelessWidget {
  const _RegionCard({
    required this.id,
    required this.name,
    required this.area,
    required this.cefr,
    required this.open,
    required this.days,
  });

  final String id;
  final String name;
  final String area;
  final String? cefr;
  final bool open;
  final Map<int, DayAvailability>? days;

  @override
  Widget build(BuildContext context) {
    final palette = RegionPalette.of(id);
    final text = Theme.of(context).textTheme;
    final showDays = open && days != null;
    // Sanity names may already include the area ("Rome (Lazio)").
    final subtitle = [if (!name.contains(area)) area, ?cefr].join(' · ');
    return Semantics(
      container: true,
      label: open ? name : '$name, locked',
      child: Container(
        key: ValueKey('region-$id'),
        decoration: BoxDecoration(
          color: open ? palette.accentSoft : Colors.white.withValues(alpha: .5),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: open ? palette.accent : AppColors.ink.withValues(alpha: .18),
            width: open ? 2 : 1,
          ),
        ),
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 20,
                  backgroundColor: open
                      ? palette.accent
                      : palette.accent.withValues(alpha: .35),
                  foregroundColor: palette.onAccent,
                  child: open
                      ? Text(
                          name[0],
                          style: text.titleLarge?.copyWith(
                            color: palette.onAccent,
                          ),
                        )
                      : Icon(
                          Icons.lock_outline,
                          key: ValueKey('region-lock-$id'),
                          size: 18,
                        ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Opacity(
                    opacity: open ? 1 : .6,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(name, style: text.titleLarge),
                        if (subtitle.isNotEmpty)
                          Text(subtitle, style: text.bodySmall),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            if (showDays) ...[
              const SizedBox(height: 14),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final e in days!.entries)
                    _DayStop(
                      regionId: id,
                      number: e.key,
                      availability: e.value,
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _DayStop extends StatelessWidget {
  const _DayStop({
    required this.regionId,
    required this.number,
    required this.availability,
  });

  final String regionId;
  final int number;
  final DayAvailability availability;

  @override
  Widget build(BuildContext context) {
    final palette = RegionPalette.of(regionId);
    final current =
        availability == DayAvailability.available ||
        availability == DayAvailability.inProgress;
    final done = availability == DayAvailability.completed;
    final Widget icon = switch (availability) {
      DayAvailability.completed => const Icon(Icons.check, size: 18),
      DayAvailability.locked => const Icon(Icons.lock_outline, size: 16),
      DayAvailability.comingTomorrow => const Icon(Icons.schedule, size: 16),
      _ => Text('$number', style: const TextStyle(fontWeight: FontWeight.w700)),
    };
    return Semantics(
      button: current,
      label: 'Day $number',
      child: InkWell(
        key: ValueKey('stop-$regionId-$number'),
        customBorder: const CircleBorder(),
        onTap: current ? () => context.go('/course') : null,
        child: Container(
          width: 44,
          height: 44,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: done || current ? palette.accent : Colors.transparent,
            border: Border.all(
              color: palette.accent.withValues(alpha: done || current ? 1 : .4),
              width: 2,
            ),
          ),
          child: IconTheme(
            data: IconThemeData(
              color: done || current ? palette.onAccent : AppColors.ink,
            ),
            child: DefaultTextStyle.merge(
              style: TextStyle(
                color: done || current ? palette.onAccent : AppColors.ink,
              ),
              child: icon,
            ),
          ),
        ),
      ),
    );
  }
}

/// The unit exam on the course map: locked until every day is done, "coming
/// soon" until an exam is approved, then open (and marked once passed).
class _ExamEntry extends ConsumerWidget {
  const _ExamEntry({
    required this.unitId,
    required this.name,
    required this.unlocked,
  });

  final String unitId;
  final String name;
  final bool unlocked;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final passed =
        ref.watch(examResultsProvider).value?[unitId]?.passed ?? false;
    Widget tile(
      String key,
      IconData icon,
      String title,
      String subtitle, {
      VoidCallback? onTap,
    }) => Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Card(
        child: ListTile(
          key: ValueKey(key),
          leading: Icon(icon),
          title: Text(title),
          subtitle: Text(subtitle),
          enabled: onTap != null,
          onTap: onTap,
        ),
      ),
    );
    if (!unlocked) {
      return tile(
        'exam-entry-locked',
        Icons.lock_outline,
        '$name exam',
        'Finish all seven days to unlock it.',
      );
    }
    final exam = ref.watch(unitExamProvider(unitId));
    if (exam.hasError && exam.error is ContentNotApproved) {
      return tile(
        'exam-entry-soon',
        Icons.hourglass_empty,
        '$name exam',
        'Coming soon.',
      );
    }
    if (!exam.hasValue) return const SizedBox.shrink();
    return tile(
      'exam-entry',
      passed ? Icons.verified : Icons.assignment_outlined,
      passed ? '$name exam passed' : 'Take the $name exam',
      passed
          ? 'Your $name stamp is earned. You can retake it any time.'
          : 'Listening, reading, speaking and writing.',
      onTap: () => context.push('/unit/$unitId/exam'),
    );
  }
}

/// The level exam on the course map: open once every unit exam of the
/// level is passed.
class _LevelExamEntry extends ConsumerWidget {
  const _LevelExamEntry({required this.level});

  final Cefr level;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final results = ref.watch(examResultsProvider).value ?? const {};
    final open = levelExamUnlocked(level, results, courseUnits);
    final passed = results[levelExamId(level)]?.passed ?? false;
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Card(
        child: ListTile(
          key: ValueKey(open ? 'level-exam-entry' : 'level-exam-entry-locked'),
          leading: Icon(
            passed
                ? Icons.workspace_premium
                : open
                ? Icons.school_outlined
                : Icons.lock_outline,
          ),
          title: Text(
            passed ? '${level.label} complete' : '${level.label} level exam',
          ),
          subtitle: Text(
            open
                ? 'Every unit of ${level.label}, mixed. Pass it for your certificate.'
                : 'Pass every unit exam of ${level.label} to unlock it.',
          ),
          enabled: open,
          onTap: open ? () => context.push('/level/${level.name}/exam') : null,
        ),
      ),
    );
  }
}

class _ComingSoonCard extends StatelessWidget {
  const _ComingSoonCard();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.ink,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Text(
          'Tuscany is coming soon',
          style: Theme.of(context).textTheme.titleLarge
              ?.copyWith(color: AppColors.paper),
        ),
      ),
    );
  }
}
