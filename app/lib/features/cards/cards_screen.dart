import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/region_palette.dart';
import '../../data/user_repository.dart';
import '../../domain/cards/card_schedule.dart';

final _cardsProvider = StreamProvider<List<StoredCard>>(
  (ref) => ref.watch(userRepositoryProvider).watchCards(),
);

/// The Cards tab: a review button and the list of every word learned.
class CardsScreen extends ConsumerWidget {
  const CardsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cards = ref.watch(_cardsProvider);
    final words = ref.watch(wordsByIdProvider).value?.words ?? const {};
    final now = ref.watch(nowProvider)();
    final text = Theme.of(context).textTheme;

    final Widget body = cards.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (_, _) => const Center(child: Text("Can't load your cards.")),
      data: (all) {
        if (all.isEmpty) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(32),
              child: Text(
                'No cards yet. Words you learn in your lessons land here.',
                textAlign: TextAlign.center,
              ),
            ),
          );
        }
        final due = dueToday([for (final c in all) c.schedule], now).length;
        final shown = [
          for (final c in all)
            if (words[c.schedule.cardId] != null) c,
        ]..sort((a, b) => a.schedule.due.compareTo(b.schedule.due));
        return ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: RegionPalette.rome.accentSoft,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text('$due due today', style: text.titleLarge),
                  ),
                  FilledButton(
                    key: const ValueKey('start-review'),
                    onPressed: due == 0 ? null : () => context.push('/review'),
                    child: const Text('Review'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            for (final c in shown)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(words[c.schedule.cardId]!.italian),
                subtitle: Text(words[c.schedule.cardId]!.english),
              ),
          ],
        );
      },
    );

    return Scaffold(
      key: const ValueKey('screen-cards'),
      appBar: AppBar(title: const Text('Cards')),
      body: body,
    );
  }
}
