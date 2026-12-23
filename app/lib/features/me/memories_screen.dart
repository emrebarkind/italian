import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../domain/user/memory.dart';

final _memoriesProvider = StreamProvider<List<Memory>>(
  (ref) => ref.watch(userRepositoryProvider).watchMemories(),
);

/// "What Gatto remembers": the facts she keeps about the user, each of which
/// can be deleted after a confirmation.
class MemoriesList extends ConsumerWidget {
  const MemoriesList({super.key});

  Future<void> _confirmDelete(
    BuildContext context,
    WidgetRef ref,
    Memory m,
  ) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Forget this?'),
        content: Text('Gatto will no longer remember: "${m.fact}"'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Keep'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Forget it'),
          ),
        ],
      ),
    );
    if (ok == true) {
      // Not awaited: the write completes once the server acknowledges it, and
      // the local snapshot already reflects the delete.
      ref.read(userRepositoryProvider).deleteMemory(m.id);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final memories = ref.watch(_memoriesProvider);
    return memories.when(
      loading: () => const Padding(
        padding: EdgeInsets.all(16),
        child: Center(child: CircularProgressIndicator()),
      ),
      error: (_, _) => const Padding(
        padding: EdgeInsets.all(16),
        child: Text("Can't load Gatto's memories right now."),
      ),
      data: (list) {
        if (list.isEmpty) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Text(
              'Nothing yet. Chat with Gatto, and the little things you '
              'share will be remembered here.',
            ),
          );
        }
        return Column(
          children: [
            for (final m in list)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(m.fact),
                trailing: IconButton(
                  key: ValueKey('delete-memory-${m.id}'),
                  tooltip: 'Forget this',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () => _confirmDelete(context, ref, m),
                ),
              ),
          ],
        );
      },
    );
  }
}
