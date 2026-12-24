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

import '../features/chat/chat_fakes.dart';
import '../support/fakes.dart';

const _profile = {
  'name': 'A',
  'reason': 'food',
  'interests': <String>[],
  'measuredLevel': 'a0',
  'dailyMinutes': 5,
  'reminderTime': '08:00',
  'timezone': 'UTC',
};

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
  Future<void> pumpSkipping(WidgetTester t) async {
    await t.pumpWidget(
      const ProviderScope(child: GattoApp(skipOnboarding: true)),
    );
    await t.pumpAndSettle();
  }

  GoRouter routerOf(WidgetTester t) =>
      GoRouter.of(t.element(find.byType(GattoTabBar)));

  Finder inTabBar(String label) =>
      find.descendant(of: find.byType(GattoTabBar), matching: find.text(label));

  testWidgets('shell shows Course, Speak and Keep in order', (t) async {
    await pumpSkipping(t);
    final labels = t
        .widget<GattoTabBar>(find.byType(GattoTabBar))
        .tabs
        .map((d) => d.label)
        .toList();
    expect(labels, ['Course', 'Speak', 'Keep']);
    expect(inTabBar('Today'), findsNothing);
    expect(inTabBar('Me'), findsNothing);
  });

  testWidgets('skipOnboarding true lands on Course', (t) async {
    await pumpSkipping(t);
    expect(find.byKey(const ValueKey('screen-course')), findsOneWidget);
  });

  testWidgets('tapping Speak and Keep switches branch', (t) async {
    await pumpSkipping(t);
    await t.tap(inTabBar('Speak'));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('screen-speak')), findsOneWidget);
    await t.tap(inTabBar('Keep'));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('screen-cards')), findsOneWidget);
  });

  for (final (old, path, screen) in [
    ('/today', '/course', 'screen-course'),
    ('/journey', '/course', 'screen-course'),
    ('/cards', '/keep', 'screen-cards'),
  ]) {
    testWidgets('$old opens $path', (t) async {
      await pumpSkipping(t);
      // Start somewhere else, so the redirect has to move.
      routerOf(t).go(path == '/keep' ? '/course' : '/keep');
      await t.pumpAndSettle();
      routerOf(t).go(old);
      await t.pumpAndSettle();
      expect(routerOf(t).state.uri.path, path);
      expect(find.byKey(ValueKey(screen)), findsOneWidget);
    });
  }

  testWidgets('/me opens over the tabs and goes back to Course', (t) async {
    final db = FakeFirebaseFirestore();
    await db.doc('users/u1').set(_profile);
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          userRepositoryProvider.overrideWithValue(
            UserRepository(firestore: db, uid: 'u1'),
          ),
          contentRepositoryProvider.overrideWithValue(FakeContentRepository()),
          reminderSchedulerProvider.overrideWithValue(FakeReminderScheduler()),
        ],
        child: const GattoApp(),
      ),
    );
    await settle(t);
    await t.tap(find.byKey(const ValueKey('open-profile')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('screen-me')), findsOneWidget);
    expect(find.byType(GattoTabBar), findsNothing);
    await t.tap(find.byKey(const ValueKey('me-back')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('screen-course')), findsOneWidget);
    expect(find.byKey(const ValueKey('screen-me')), findsNothing);
  });

  testWidgets('a conversation and its summary close back to Speak', (t) async {
    final db = FakeFirebaseFirestore();
    await db.doc('users/u1').set(_profile);
    final api = FakeChatApi();
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          userRepositoryProvider.overrideWithValue(
            UserRepository(firestore: db, uid: 'u1'),
          ),
          contentRepositoryProvider.overrideWithValue(FakeContentRepository()),
          reminderSchedulerProvider.overrideWithValue(FakeReminderScheduler()),
          chatApiProvider.overrideWithValue(api),
          chatTransportFactoryProvider.overrideWithValue(FakeChatTransport.new),
          micPermissionProvider.overrideWithValue(
            FakeMicPermission(granted: true),
          ),
        ],
        child: const GattoApp(),
      ),
    );
    await settle(t);
    await t.tap(inTabBar('Speak'));
    await t.pumpAndSettle();

    void expectSpeakTab() {
      expect(find.byKey(const ValueKey('screen-speak')), findsOneWidget);
      expect(find.byType(GattoTabBar), findsOneWidget);
      expect(routerOf(t).canPop(), isFalse);
    }

    for (final end in [false, true]) {
      await t.tap(find.byKey(const ValueKey('talk-with-gatto')));
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('screen-chat')), findsOneWidget);
      if (end) {
        await t.tap(find.byKey(const ValueKey('chat-end')));
        await t.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('screen-chat-summary')),
          findsOneWidget,
        );
        await t.tap(find.text('Continue'));
      } else {
        await t.tap(find.byKey(const ValueKey('chat-close')));
      }
      await t.pumpAndSettle();
      expectSpeakTab();
    }
  });

  testWidgets('an old path without a profile still lands on onboarding', (
    t,
  ) async {
    t.binding.platformDispatcher.defaultRouteNameTestValue = '/today';
    addTearDown(t.binding.platformDispatcher.clearDefaultRouteNameTestValue);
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
  });

  testWidgets('an old path with an unknown profile waits on start', (t) async {
    t.binding.platformDispatcher.defaultRouteNameTestValue = '/today';
    addTearDown(t.binding.platformDispatcher.clearDefaultRouteNameTestValue);
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          userRepositoryProvider.overrideWithValue(
            _FlakyProfileRepo(FakeFirebaseFirestore()),
          ),
        ],
        child: const GattoApp(),
      ),
    );
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('screen-start')), findsOneWidget);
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
      await db.doc('users/u1').set(_profile);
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
      expect(find.byKey(const ValueKey('screen-course')), findsOneWidget);
    },
  );

  testWidgets('/italy-now is not a route', (t) async {
    await t.pumpWidget(
      const ProviderScope(child: GattoApp(skipOnboarding: true)),
    );
    await t.pumpAndSettle();
    GoRouter.of(t.element(find.byKey(const ValueKey('screen-course'))))
        .go('/italy-now');
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('screen-italy-now')), findsNothing);
  });
}
