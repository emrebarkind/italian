import 'dart:async';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:viaggio/app/app.dart';
import 'package:viaggio/app/providers.dart';
import 'package:viaggio/data/user_repository.dart';
import 'package:viaggio/domain/curriculum/cefr.dart';
import 'package:viaggio/domain/user/user_profile.dart';
import 'package:viaggio/features/shell/daily_upkeep.dart';

import '../../support/fakes.dart';

/// Counts profile writes and level raises.
class _CountingRepo extends UserRepository {
  _CountingRepo(FakeFirebaseFirestore db) : super(firestore: db, uid: 'u1');
  int saves = 0;
  int raises = 0;
  bool failRaise = false;

  /// Holds back every profile save until it completes.
  Future<void>? beforeSave;

  @override
  Future<void> saveProfile(UserProfile profile) async {
    saves++;
    await beforeSave;
    return super.saveProfile(profile);
  }

  @override
  Future<void> raiseLevel(Cefr passed) {
    raises++;
    if (failRaise) return Future.error(Exception('offline'));
    return super.raiseLevel(passed);
  }
}

void main() {
  late FakeFirebaseFirestore db;
  late _CountingRepo repo;
  late FakeReminderScheduler scheduler;
  late DateTime clock;

  setUp(() {
    db = FakeFirebaseFirestore();
    repo = _CountingRepo(db);
    scheduler = FakeReminderScheduler();
    clock = DateTime(2026, 12, 22, 9);
  });

  /// Last active two days ago, with one freeze.
  Future<void> saveProfile({String timezone = 'Europe/Rome'}) =>
      db.doc('users/u1').set({
        'name': 'Emre',
        'reason': 'travel',
        'interests': <String>[],
        'measuredLevel': 'a0',
        'dailyMinutes': 10,
        'reminderTime': '08:00',
        'timezone': timezone,
        'streak': {
          'current': 3,
          'longest': 3,
          'freezes': 1,
          'lastActiveDate': '2026-12-20',
        },
      });

  Future<Map<String, dynamic>> profile() async =>
      (await db.doc('users/u1').get()).data()!;

  Widget scope(Widget child) => ProviderScope(
    overrides: [
      userRepositoryProvider.overrideWithValue(repo),
      contentRepositoryProvider.overrideWithValue(FakeContentRepository()),
      nowProvider.overrideWithValue(() => clock),
      reminderSchedulerProvider.overrideWithValue(scheduler),
    ],
    child: child,
  );

  Widget upkeep() =>
      scope(const MaterialApp(home: DailyUpkeep(child: Text('child'))));

  testWidgets('covers a missed day with the freeze, once per day', (t) async {
    await saveProfile();
    await t.pumpWidget(upkeep());
    await settle(t);
    expect(find.text('child'), findsOneWidget);
    final s = (await profile())['streak'] as Map;
    expect(s['freezes'], 0);
    expect(s['current'], 3);
    expect(s['lastActiveDate'], '2026-12-21');
    expect(repo.saves, 1);

    // The same day again: a rebuild and a resume change nothing.
    await t.pumpWidget(upkeep());
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      t.binding.handleAppLifecycleStateChanged(state);
    }
    await settle(t);
    expect(repo.saves, 1);
    expect(scheduler.scheduled, ['08:00']);
  });

  testWidgets('runs again on a new calendar day', (t) async {
    await saveProfile();
    await t.pumpWidget(upkeep());
    await settle(t);
    clock = DateTime(2026, 12, 23, 9);
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      t.binding.handleAppLifecycleStateChanged(state);
    }
    await settle(t);
    expect(scheduler.scheduled, ['08:00', '08:00']);
  });

  testWidgets('re-applies the reminder once on load and stores IANA tz', (
    t,
  ) async {
    await saveProfile(timezone: 'UTC');
    await t.pumpWidget(upkeep());
    await settle(t);
    expect(scheduler.scheduled, ['08:00']);
    expect((await profile())['timezone'], 'Europe/Rome');
  });

  group('the level', () {
    Future<void> passLevel(String level, {bool passed = true}) =>
        db.doc('users/u1/exams/level-$level').set({
          'scores': {'listening': .8},
          'passed': passed,
        });

    /// Saves a profile at [level] that needs no streak or timezone write.
    Future<void> saveAt(String level) async {
      await saveProfile();
      await db.doc('users/u1').update({
        'measuredLevel': level,
        'streak': {
          'current': 3,
          'longest': 5,
          'freezes': 1,
          'lastActiveDate': '2026-12-21',
        },
      });
    }

    testWidgets('a stored pass raises it at start, and nothing else', (
      t,
    ) async {
      await saveAt('a0');
      await passLevel('a0');
      final before = await profile();
      await t.pumpWidget(upkeep());
      await settle(t);
      final after = await profile();
      expect(after['measuredLevel'], 'a1');
      expect(after['streak'], before['streak']);
      expect(repo.saves, 0);
    });

    testWidgets('a pass stored while the app is open raises it too', (t) async {
      await saveAt('a0');
      await t.pumpWidget(upkeep());
      await settle(t);
      await passLevel('a0');
      await settle(t);
      expect((await profile())['measuredLevel'], 'a1');
    });

    testWidgets('the highest passed level counts', (t) async {
      await saveAt('a0');
      await passLevel('a1');
      await passLevel('a0');
      await t.pumpWidget(upkeep());
      await settle(t);
      expect((await profile())['measuredLevel'], 'a2');
    });

    testWidgets('is never lowered', (t) async {
      await saveAt('b1');
      await passLevel('a0');
      final before = await profile();
      await t.pumpWidget(upkeep());
      await settle(t);
      expect(await profile(), before);
      expect(repo.raises, 0);
    });

    testWidgets('stays without a pass', (t) async {
      await saveAt('a0');
      await passLevel('a0', passed: false);
      // A unit exam is not a level exam.
      await db.doc('users/u1/exams/rome').set({
        'scores': {'listening': .8},
        'passed': true,
      });
      final before = await profile();
      await t.pumpWidget(upkeep());
      await settle(t);
      expect(await profile(), before);
      expect(repo.raises, 0);
    });

    testWidgets('survives the streak repair of the same start', (t) async {
      await saveProfile();
      await passLevel('a0');
      await t.pumpWidget(upkeep());
      await settle(t);
      expect((await profile())['measuredLevel'], 'a1');
      expect(((await profile())['streak'] as Map)['freezes'], 0);
    });

    testWidgets('waits for the streak save, which carries the old level', (
      t,
    ) async {
      await saveProfile();
      await passLevel('a0');
      final held = Completer<void>();
      repo.beforeSave = held.future;
      await t.pumpWidget(upkeep());
      await settle(t);
      expect(repo.raises, 0);
      held.complete();
      await settle(t);
      expect((await profile())['measuredLevel'], 'a1');
    });

    testWidgets('a failed raise breaks nothing', (t) async {
      await saveAt('a0');
      await passLevel('a0');
      repo.failRaise = true;
      final printed = <String?>[];
      final print = debugPrint;
      debugPrint = (message, {wrapWidth}) => printed.add(message);
      try {
        await t.pumpWidget(upkeep());
        await settle(t);
      } finally {
        // The framework checks this is restored before the test ends.
        debugPrint = print;
      }
      expect(printed.single, contains('Level repair failed'));
      expect(repo.raises, greaterThan(0));
      expect(find.text('child'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  });

  testWidgets('also runs when the app opens on the Keep tab', (t) async {
    t.binding.platformDispatcher.defaultRouteNameTestValue = '/keep';
    addTearDown(t.binding.platformDispatcher.clearDefaultRouteNameTestValue);
    await saveProfile();
    await t.pumpWidget(scope(const GattoApp(skipOnboarding: true)));
    await settle(t);
    expect(find.byKey(const ValueKey('screen-cards')), findsOneWidget);
    expect(((await profile())['streak'] as Map)['freezes'], 0);
    expect(scheduler.scheduled, ['08:00']);
  });
}
