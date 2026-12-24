import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/progress_retry.dart';
import '../../app/providers.dart';
import '../../data/content_repository.dart';
import '../../data/user_repository.dart';
import '../../domain/assessment/level_exam.dart';
import '../../domain/curriculum/cefr.dart';
import '../../domain/curriculum/units.dart';
import 'level_certificate.dart';
import 'unit_exam_screen.dart';

/// The end-of-level exam (`/level/:level/exam`): the unit exam's four parts,
/// mixed from every unit of the level; passing earns the certificate.
class LevelExamScreen extends ConsumerWidget {
  const LevelExamScreen({super.key, required this.level});

  /// `a0`, `a1`, ...
  final String level;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cefr = Cefr.values.where((c) => c.name == level).firstOrNull;
    final label = cefr?.label ?? level.toUpperCase();
    final results = ref.watch(examResultsProvider);
    // Watched so the certificate has the learner's name.
    ref.watch(profileProvider);
    final repo = ref.watch(userRepositoryProvider);
    final Widget body;
    if (cefr == null) {
      body = const _Note(text: 'This level does not exist.');
    } else if (!results.hasValue) {
      body = results.hasError
          ? ProgressRetry(onRetry: () => ref.invalidate(examResultsProvider))
          : const Center(child: CircularProgressIndicator());
    } else if (!levelExamUnlocked(cefr, results.value!, courseUnits)) {
      body = _Note(
        key: const ValueKey('level-exam-locked'),
        text: 'Pass every unit exam of $label to open the level exam.',
      );
    } else {
      body = ref
          .watch(levelExamProvider(cefr))
          .when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => e is ContentNotApproved
                ? _Note(
                    key: const ValueKey('level-exam-coming-soon'),
                    text: 'The $label level exam is coming soon.',
                  )
                : ProgressRetry(
                    onRetry: () => ref.invalidate(levelExamProvider(cefr)),
                  ),
            data: (exam) => ExamFlow(
              examId: levelExamId(cefr),
              title: '$label level exam',
              name: label,
              exam: exam,
              onPassed: (_) => _raiseLevel(repo, cefr),
              passedBadge: (result) => LevelCertificate(
                name: ref.read(profileProvider).value?.name ?? '',
                level: cefr,
                date: ref.read(nowProvider)(),
                scores: result.scores,
              ),
            ),
          );
    }
    return Scaffold(
      key: const ValueKey('screen-level-exam'),
      appBar: AppBar(title: Text('$label level exam')),
      body: body,
    );
  }
}

/// Passing a level exam moves the learner up. Takes the repository rather
/// than a ref, so it still finishes if the screen has been left.
Future<void> _raiseLevel(UserRepository repo, Cefr passed) async {
  final profile = await repo.watchProfile().first;
  if (profile == null) return;
  final level = levelAfterPassing(passed, profile.measuredLevel);
  if (level == profile.measuredLevel.toLowerCase()) return;
  await repo.saveProfile(profile.copyWith(measuredLevel: level));
}

class _Note extends StatelessWidget {
  const _Note({super.key, required this.text});
  final String text;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.titleMedium,
      ),
    ),
  );
}
