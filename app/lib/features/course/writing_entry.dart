import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/gatto_colors.dart';
import '../../app/providers.dart';
import '../../domain/progress/writing_schedule.dart';
import '../../ui/gatto_button.dart';

/// "Weekly writing", shown only when it is due.
class WritingEntry extends ConsumerWidget {
  const WritingEntry({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final last = ref.watch(lastWritingProvider);
    if (!last.hasValue ||
        !isWritingDue(last.value, ref.watch(currentDateProvider))) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(top: GattoSpace.md),
      child: GattoButton(
        key: const ValueKey('weekly-writing-entry'),
        label: 'Weekly writing',
        icon: CupertinoIcons.pencil,
        kind: GattoButtonKind.quiet,
        maxLines: 2,
        onPressed: () => context.push('/writing'),
      ),
    );
  }
}
