import 'dart:async';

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
import 'package:viaggio/ui/gatto_state_view.dart';

import '../../support/fakes.dart';

/// Cards from the test's own stream.
class _CardsStream extends UserRepository {
  _CardsStream(this.cards)
    : super(firestore: FakeFirebaseFirestore(), uid: 'u1');

  final Stream<List<StoredCard>> Function() cards;

  @override
  Stream<List<StoredCard>> watchCards() => cards();
}

void main() {
  Widget screen(UserRepository repo) => ProviderScope(
    overrides: [
      userRepositoryProvider.overrideWithValue(repo),
      contentRepositoryProvider.overrideWithValue(FakeContentRepository()),
      nowProvider.overrideWithValue(() => DateTime(2026, 12, 22, 9)),
    ],
    child: MaterialApp(
      theme: buildTheme(RegionPalette.rome),
      home: const CardsScreen(),
    ),
  );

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
    await t.pumpWidget(
      screen(UserRepository(firestore: FakeFirebaseFirestore(), uid: 'u1')),
    );
    await t.pumpAndSettle();
    expect(find.byType(GattoStateView), findsOneWidget);
    expect(find.text('Nothing to review yet'), findsOneWidget);
    expect(
      find.text("Finish today's lesson and I'll save the good ones here."),
      findsOneWidget,
    );
  });

  testWidgets('loading: Gatto asks for a moment', (t) async {
    await t.pumpWidget(screen(_CardsStream(() => const Stream.empty())));
    await t.pump();
    expect(find.byType(GattoStateView), findsOneWidget);
    expect(find.text('One moment…'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('error: Gatto says so, and Try again loads the cards', (t) async {
    var offline = true;
    final answer = Completer<List<StoredCard>>();
    await t.pumpWidget(
      screen(
        _CardsStream(
          () => offline
              ? Stream.error(Exception('offline'))
              : Stream.fromFuture(answer.future),
        ),
      ),
    );
    // Past the automatic retries.
    for (var i = 0; i < 60; i++) {
      await t.pump(const Duration(seconds: 1));
    }
    expect(find.byType(GattoStateView), findsOneWidget);
    expect(find.text('I lost your cards for a second'), findsOneWidget);
    expect(find.text('Check your connection and try again.'), findsOneWidget);

    offline = false;
    await t.tap(find.byKey(const ValueKey('cards-retry')));
    await t.pump();
    await t.pump();
    expect(find.text('One moment…'), findsOneWidget);
    answer.complete([]);
    await t.pumpAndSettle();
    expect(find.text('Nothing to review yet'), findsOneWidget);
  });

  testWidgets('with large text Try again scrolls clear of the tab bar', (
    t,
  ) async {
    await t.binding.setSurfaceSize(const Size(320, 568));
    addTearDown(() => t.binding.setSurfaceSize(null));
    const tabBar = 83.0;
    await t.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(
          size: Size(320, 568),
          padding: EdgeInsets.only(bottom: tabBar),
          textScaler: TextScaler.linear(1.6),
        ),
        child: ProviderScope(
          overrides: [
            userRepositoryProvider.overrideWithValue(
              _CardsStream(() => Stream.error(Exception('offline'))),
            ),
            contentRepositoryProvider.overrideWithValue(
              FakeContentRepository(),
            ),
          ],
          child: MaterialApp(
            theme: buildTheme(RegionPalette.rome),
            home: const CardsScreen(),
          ),
        ),
      ),
    );
    for (var i = 0; i < 60; i++) {
      await t.pump(const Duration(seconds: 1));
    }
    await t.drag(find.byType(GattoStateView), const Offset(0, -2000));
    await t.pumpAndSettle();
    expect(
      t.getBottomLeft(find.byKey(const ValueKey('cards-retry'))).dy,
      lessThanOrEqualTo(568 - tabBar),
    );
  });
}
