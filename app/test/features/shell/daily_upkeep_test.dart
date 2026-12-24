import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:viaggio/app/app.dart';
import 'package:viaggio/app/providers.dart';
import 'package:viaggio/data/user_repository.dart';
import 'package:viaggio/domain/user/user_profile.dart';
import 'package:viaggio/features/shell/daily_upkeep.dart';

import '../../support/fakes.dart';

/// Counts profile writes.
class _CountingRepo extends UserRepository {
  _CountingRepo(FakeFirebaseFirestore db) : super(firestore: db, uid: 'u1');
  int saves = 0;

  @override
  Future<void> saveProfile(UserProfile profile) {
    saves++;
    return super.saveProfile(profile);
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
