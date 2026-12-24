import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:viaggio/app/providers.dart';
import 'package:viaggio/app/region_palette.dart';
import 'package:viaggio/app/theme.dart';
import 'package:viaggio/data/user_repository.dart';
import 'package:viaggio/domain/cards/card_schedule.dart';
import 'package:viaggio/domain/user/user_profile.dart';
import 'package:viaggio/features/cards/cards_screen.dart';

import '../../support/fakes.dart';

void main() {
  testWidgets('lists words with due count and opens the review session', (
    t,
  ) async {
    final db = FakeFirebaseFirestore();
    final repo = UserRepository(firestore: db, uid: 'u1');
    await repo.upsertCard(
      CardSchedule.newCard('w_ciao', DateTime.utc(2026, 12, 21)),
      CardSource.game,
    );
    await repo.upsertCard(
      CardSchedule.newCard('w_grazie', DateTime.utc(2026, 12, 30)),
      CardSource.story,
    );
    late GoRouter router;
    router = GoRouter(
      routes: [
        GoRoute(path: '/', builder: (_, _) => const CardsScreen()),
        GoRoute(path: '/review', builder: (_, _) => const Text('at /review')),
      ],
    );
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          userRepositoryProvider.overrideWithValue(repo),
          contentRepositoryProvider.overrideWithValue(FakeContentRepository()),
          nowProvider.overrideWithValue(() => DateTime(2026, 12, 22, 9)),
        ],
        child: MaterialApp.router(
          theme: buildTheme(RegionPalette.rome),
          routerConfig: router,
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.widgetWithText(AppBar, 'Keep'), findsOneWidget);
    expect(find.text('ciao'), findsOneWidget);
    expect(find.text('grazie'), findsOneWidget);
    expect(find.text('thank you'), findsOneWidget);
    expect(find.text('1 due today'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('start-review')));
    await t.pumpAndSettle();
    expect(router.state.uri.path, '/review');
  });

  testWidgets('no cards: friendly empty state', (t) async {
    final repo = UserRepository(firestore: FakeFirebaseFirestore(), uid: 'u1');
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          userRepositoryProvider.overrideWithValue(repo),
          contentRepositoryProvider.overrideWithValue(FakeContentRepository()),
          nowProvider.overrideWithValue(() => DateTime(2026, 12, 22, 9)),
        ],
        child: MaterialApp(
          theme: buildTheme(RegionPalette.rome),
          home: const CardsScreen(),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.textContaining('No cards yet'), findsOneWidget);
  });
}
