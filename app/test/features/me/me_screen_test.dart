import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:viaggio/app/providers.dart';
import 'package:viaggio/app/region_palette.dart';
import 'package:viaggio/app/theme.dart';
import 'package:viaggio/data/user_repository.dart';
import 'package:viaggio/domain/assessment/skill.dart';
import 'package:viaggio/features/me/me_screen.dart';

void main() {
  testWidgets('shows name, streak, freezes, progress and stamps', (t) async {
    await t.binding.setSurfaceSize(const Size(430, 1800));
    addTearDown(() => t.binding.setSurfaceSize(null));
    final db = FakeFirebaseFirestore();
    final repo = UserRepository(firestore: db, uid: 'u1');
    await db.doc('users/u1').set({
      'name': 'Emre',
      'reason': 'travel',
      'interests': <String>[],
      'measuredLevel': 'a0',
      'dailyMinutes': 10,
      'reminderTime': '08:00',
      'timezone': 'UTC',
      'streak': {'current': 4, 'longest': 9, 'freezes': 2},
    });
    for (var n = 1; n <= 3; n++) {
      await repo.completeDay('rome-$n', DateTime(2026, 12, 18 + n));
    }
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          userRepositoryProvider.overrideWithValue(repo),
          nowProvider.overrideWithValue(() => DateTime(2026, 12, 22, 9)),
        ],
        child: MaterialApp(
          theme: buildTheme(RegionPalette.rome),
          home: const MeScreen(),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('Emre'), findsOneWidget);
    expect(find.byKey(const ValueKey('me-streak')), findsOneWidget);
    expect(find.text('4'), findsOneWidget);
    expect(find.text('9'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(find.text('3/7'), findsOneWidget);
    expect(find.byKey(const ValueKey('rome-stamp')), findsNothing);
    expect(find.byKey(const ValueKey('stamp-locked-rome')), findsOneWidget);
    expect(find.text('What Gatto remembers'), findsOneWidget);
  });

  testWidgets('earned Rome stamp after passing the Rome exam', (t) async {
    await t.binding.setSurfaceSize(const Size(430, 1800));
    addTearDown(() => t.binding.setSurfaceSize(null));
    final db = FakeFirebaseFirestore();
    final repo = UserRepository(firestore: db, uid: 'u1');
    await db.doc('users/u1').set({
      'name': 'Emre',
      'reason': 'travel',
      'interests': <String>[],
      'measuredLevel': 'a0',
      'dailyMinutes': 10,
      'reminderTime': '08:00',
      'timezone': 'UTC',
      'streak': {'current': 7, 'longest': 7, 'freezes': 1},
    });
    for (var n = 1; n <= 7; n++) {
      await repo.completeDay('rome-$n', DateTime(2026, 12, 10 + n));
    }
    // Seven days alone do not earn the stamp; the exam does.
    await db.doc('users/u1/exams/rome').set({
      'scores': {'listening': .8, 'reading': .8, 'speaking': .8, 'writing': .8},
      'passed': true,
      'weakTopics': <String>[],
    });
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          userRepositoryProvider.overrideWithValue(repo),
          nowProvider.overrideWithValue(() => DateTime(2026, 12, 22, 9)),
        ],
        child: MaterialApp(
          theme: buildTheme(RegionPalette.rome),
          home: const MeScreen(),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('rome-stamp')), findsOneWidget);
    expect(find.text('7/7'), findsOneWidget);
  });

  testWidgets('no chat button; a 44 pt back button; settings open', (t) async {
    await t.binding.setSurfaceSize(const Size(430, 1800));
    addTearDown(() => t.binding.setSurfaceSize(null));
    final router = GoRouter(
      initialLocation: '/course',
      routes: [
        GoRoute(path: '/course', builder: (_, _) => const Text('at /course')),
        GoRoute(path: '/me', builder: (_, _) => const MeScreen()),
        GoRoute(
          path: '/me/settings',
          builder: (_, _) => const Text('at /me/settings'),
        ),
      ],
    );
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          userRepositoryProvider.overrideWithValue(
            UserRepository(firestore: FakeFirebaseFirestore(), uid: 'u1'),
          ),
        ],
        child: MaterialApp.router(
          theme: buildTheme(RegionPalette.rome),
          routerConfig: router,
        ),
      ),
    );
    router.push('/me');
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('me-free-chat')), findsNothing);
    expect(find.text('Chat with Gatto'), findsNothing);
    expect(find.text('What Gatto remembers'), findsOneWidget);

    await t.tap(find.byKey(const ValueKey('open-settings')));
    await t.pumpAndSettle();
    expect(find.text('at /me/settings'), findsOneWidget);
    router.pop();
    await t.pumpAndSettle();

    final back = find.byKey(const ValueKey('me-back'));
    expect(t.getSize(back).width, greaterThanOrEqualTo(44));
    expect(t.getSize(back).height, greaterThanOrEqualTo(44));
    await t.tap(back);
    await t.pumpAndSettle();
    expect(find.text('at /course'), findsOneWidget);

    // Opened without history, back still leads to Course.
    router.go('/me');
    await t.pumpAndSettle();
    await t.tap(back);
    await t.pumpAndSettle();
    expect(find.text('at /course'), findsOneWidget);
  });

  testWidgets('shows the four-skill panel from stored evidence', (t) async {
    await t.binding.setSurfaceSize(const Size(430, 2400));
    addTearDown(() => t.binding.setSurfaceSize(null));
    final db = FakeFirebaseFirestore();
    final repo = UserRepository(firestore: db, uid: 'u1');
    await repo.addSkillEvidence(
      SkillEvidence(
        skill: Skill.speaking,
        score: .6,
        at: DateTime.utc(2026, 12, 22),
        source: 'chat:s1',
      ),
    );
    await t.pumpWidget(
      ProviderScope(
        overrides: [userRepositoryProvider.overrideWithValue(repo)],
        child: MaterialApp(
          theme: buildTheme(RegionPalette.rome),
          home: const MeScreen(),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('Your skills'), findsOneWidget);
    expect(find.text('60%'), findsOneWidget);
    expect(find.text('Not measured yet'), findsNWidgets(3));
    expect(
      find.byKey(const ValueKey('skill-speaking-weakest')),
      findsOneWidget,
    );
  });

  testWidgets('a passed level exam shows the certificate', (t) async {
    await t.binding.setSurfaceSize(const Size(430, 2600));
    addTearDown(() => t.binding.setSurfaceSize(null));
    final db = FakeFirebaseFirestore();
    final repo = UserRepository(firestore: db, uid: 'u1');
    await db.doc('users/u1').set({
      'name': 'Emre',
      'interests': <String>[],
      'measuredLevel': 'a0',
      'dailyMinutes': 10,
      'reminderTime': '08:00',
      'timezone': 'UTC',
      'streak': {'current': 1, 'longest': 1, 'freezes': 1},
    });
    await db.doc('users/u1/exams/level-a0').set({
      'scores': {'listening': .9, 'reading': .8, 'speaking': .8, 'writing': .7},
      'passed': true,
      'takenAt': Timestamp.fromDate(DateTime.utc(2027, 1, 10, 12)),
    });
    await t.pumpWidget(
      ProviderScope(
        overrides: [userRepositoryProvider.overrideWithValue(repo)],
        child: MaterialApp(
          theme: buildTheme(RegionPalette.rome),
          home: const MeScreen(),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('Emre completed A0'), findsOneWidget);
    expect(find.text('10 January 2027'), findsOneWidget);
  });
}
