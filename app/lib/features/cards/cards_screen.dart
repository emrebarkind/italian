import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/region_palette.dart';
import '../../data/user_repository.dart';
import '../../domain/cards/card_schedule.dart';
import '../../ui/gatto_state_view.dart';

final _cardsProvider = StreamProvider<List<StoredCard>>(
  (ref) => ref.watch(userRepositoryProvider).watchCards(),
);

/// The Keep tab: a review button and the list of every word learned.
class CardsScreen extends ConsumerWidget {
  const CardsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cards = ref.watch(_cardsProvider);
    final words = ref.watch(wordsByIdProvider).value?.words ?? const {};
    final now = ref.watch(nowProvider)();
    final text = Theme.of(context).textTheme;

    final Widget body;
    if (cards.value case final all?) {
      if (all.isEmpty) {
        body = const _State(
          GattoStateView(
            title: 'Nothing to review yet',
            message: "Finish today's lesson and I'll save the good ones here.",
          ),
        );
      } else {
        final due = dueToday([for (final c in all) c.schedule], now).length;
        final shown = [
          for (final c in all)
            if (words[c.schedule.cardId] != null) c,
        ]..sort((a, b) => a.schedule.due.compareTo(b.schedule.due));
        body = ListView(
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
      }
    } else if (cards.hasError && !cards.isLoading) {
      // While a retry is loading, the loading view shows.
      body = _State(
        GattoStateView(
          title: 'I lost your cards for a second',
          message: 'Check your connection and try again.',
          actionLabel: 'Try again',
          actionKey: const ValueKey('cards-retry'),
          onAction: () => ref.invalidate(_cardsProvider),
        ),
      );
    } else {
      body = const _State(GattoStateView.loading());
    }

    return Scaffold(
      key: const ValueKey('screen-cards'),
      appBar: AppBar(title: const Text('Keep')),
      body: body,
    );
  }
}

/// A state of the whole screen. It ends above the tab bar, which the screen
/// runs under.
class _State extends StatelessWidget {
  const _State(this.view);
  final GattoStateView view;

  @override
  Widget build(BuildContext context) => SafeArea(top: false, child: view);
}
