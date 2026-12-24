import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:viaggio/app/app.dart';
import 'package:viaggio/features/shell/app_shell.dart';
import 'package:viaggio/app/providers.dart';
import 'package:viaggio/data/user_repository.dart';
import 'package:viaggio/domain/user/user_profile.dart';
import 'package:go_router/go_router.dart';

/// Profile stream that errors for the first [failures] subscriptions.
class _FlakyProfileRepo extends UserRepository {
  _FlakyProfileRepo(FakeFirebaseFirestore db) : super(firestore: db, uid: 'u1');
  int failures = 1 << 20;

  @override
  Stream<UserProfile?> watchProfile() {
    if (failures > 0) {
      failures--;
      return Stream.error(Exception('offline'));
    }
    return super.watchProfile();
  }
}

void main() {
  testWidgets('shell shows four tabs in order', (t) async {
    await t.pumpWidget(
      const ProviderScope(child: GattoApp(skipOnboarding: true)),
    );
    await t.pumpAndSettle();
    expect(find.text('Course'), findsWidgets);
    expect(find.text('Today'), findsWidgets);
    expect(find.text('Cards'), findsWidgets);
    expect(find.text('Me'), findsWidgets);
    final labels = t
        .widget<GattoTabBar>(find.byType(GattoTabBar))
        .tabs
        .map((d) => d.label)
        .toList();
    expect(labels, ['Course', 'Today', 'Cards', 'Me']);
  });

  testWidgets('skipOnboarding true lands on Today', (t) async {
    await t.pumpWidget(
      const ProviderScope(child: GattoApp(skipOnboarding: true)),
    );
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('screen-today')), findsOneWidget);
  });

  testWidgets('no saved profile starts at onboarding', (t) async {
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          userRepositoryProvider.overrideWithValue(
            UserRepository(firestore: FakeFirebaseFirestore(), uid: 'u1'),
          ),
        ],
        child: const GattoApp(),
      ),
    );
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('screen-onboarding')), findsOneWidget);
    expect(find.byType(GattoTabBar), findsNothing);
  });

  testWidgets(
    'a profile load error is not "no profile": Retry, no onboarding',
    (t) async {
      final db = FakeFirebaseFirestore();
      await db.doc('users/u1').set({
        'name': 'A',
        'reason': 'food',
        'interests': <String>[],
        'measuredLevel': 'a0',
        'dailyMinutes': 5,
        'reminderTime': '08:00',
        'timezone': 'UTC',
      });
      final repo = _FlakyProfileRepo(db);
      await t.pumpWidget(
        ProviderScope(
          overrides: [userRepositoryProvider.overrideWithValue(repo)],
          child: const GattoApp(),
        ),
      );
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('screen-onboarding')), findsNothing);
      expect(find.byKey(const ValueKey('start-retry')), findsOneWidget);

      repo.failures = 0;
      await t.tap(find.byKey(const ValueKey('start-retry')));
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('screen-today')), findsOneWidget);
    },
  );

  testWidgets('tapping Cards switches branch', (t) async {
    await t.pumpWidget(
      const ProviderScope(child: GattoApp(skipOnboarding: true)),
    );
    await t.pumpAndSettle();
    await t.tap(
      find.descendant(
        of: find.byType(GattoTabBar),
        matching: find.text('Cards'),
      ),
    );
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('screen-cards')), findsOneWidget);
  });

  testWidgets('/italy-now is not a route', (t) async {
    await t.pumpWidget(
      const ProviderScope(child: GattoApp(skipOnboarding: true)),
    );
    await t.pumpAndSettle();
    GoRouter.of(t.element(find.byKey(const ValueKey('screen-today'))))
        .go('/italy-now');
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('screen-italy-now')), findsNothing);
  });
}
