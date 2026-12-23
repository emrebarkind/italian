import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:viaggio/app/app.dart';
import 'package:viaggio/app/providers.dart';
import 'package:viaggio/data/user_repository.dart';
import 'package:viaggio/domain/user/user_profile.dart';
import 'package:viaggio/features/giulia/giulia_avatar.dart';
import 'package:viaggio/features/onboarding/level_test.dart';
import 'package:viaggio/features/onboarding/onboarding_script.dart';

import '../../support/fakes.dart';

Future<void> tapText(WidgetTester t, String text) async {
  final f = find.text(text);
  await t.ensureVisible(f);
  await t.tap(f);
  await t.pumpAndSettle();
}

/// saveProfile fails for the first [failures] calls.
class _FailingSaveRepo extends UserRepository {
  _FailingSaveRepo(FakeFirebaseFirestore db) : super(firestore: db, uid: 'u1');
  int failures = 1;

  @override
  Future<void> saveOnboarding(UserProfile p) {
    if (failures > 0) {
      failures--;
      return Future.error(Exception('offline'));
    }
    return super.saveOnboarding(p);
  }
}

void main() {
  late FakeFirebaseFirestore db;
  late FakeReminderScheduler scheduler;
  setUp(() {
    db = FakeFirebaseFirestore();
    scheduler = FakeReminderScheduler();
  });

  Future<void> pumpApp(
    WidgetTester t, {
    FakeReminderScheduler? sched,
    UserRepository? repo,
  }) async {
    if (sched != null) scheduler = sched;
    await t.binding.setSurfaceSize(const Size(430, 1200));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          userRepositoryProvider.overrideWithValue(
            repo ?? UserRepository(firestore: db, uid: 'u1'),
          ),
          reminderSchedulerProvider.overrideWithValue(scheduler),
        ],
        child: const ViaggioApp(),
      ),
    );
    await t.pumpAndSettle();
  }

  testWidgets('no saved profile redirects to onboarding', (t) async {
    await pumpApp(t);
    expect(find.byKey(const ValueKey('screen-onboarding')), findsOneWidget);
  });

  testWidgets('saved profile skips onboarding', (t) async {
    await db.collection('users').doc('u1').set({
      'name': 'A',
      'reason': 'food',
      'interests': <String>[],
      'measuredLevel': 'a0',
      'dailyMinutes': 5,
      'reminderTime': '08:00',
      'timezone': 'UTC',
    });
    await pumpApp(t);
    expect(find.byKey(const ValueKey('screen-today')), findsOneWidget);
  });

  testWidgets('only the latest Giulia bubble has an animated avatar', (
    t,
  ) async {
    await pumpApp(t);
    await t.enterText(find.byType(TextField), 'Emre');
    await tapText(t, 'Send');
    final avatars = t
        .widgetList<GiuliaAvatar>(find.byType(GiuliaAvatar))
        .toList();
    expect(avatars.length, greaterThan(1));
    expect(avatars.where((a) => a.animate).length, 1);
    expect(avatars.last.animate, isTrue);
  });

  testWidgets('full flow saves profile once and goes to /today', (t) async {
    await pumpApp(t);
    await t.enterText(find.byType(TextField), 'Emre');
    await tapText(t, 'Send');
    expect(find.text('Emre'), findsWidgets);
    await tapText(t, 'Travel');
    await tapText(t, 'Food');
    await tapText(t, 'Art');
    await tapText(t, 'Done');
    // Level test: know all real words, reject pseudo words.
    for (final w in levelTestWords) {
      await tapText(t, w.isPseudo ? 'Not sure' : 'I know it');
    }
    expect(find.text(levelResult(Cefr.b1).text), findsOneWidget);
    await tapText(t, '10 min');
    await tapText(t, '19:00');
    expect(find.text('We start in Rome.'), findsOneWidget);
    expect(
      find.text(
        'Further regions are coming soon — you can breeze through Rome.',
      ),
      findsOneWidget,
    );
    await tapText(t, "Let's go");

    final snap = await db.collection('users').doc('u1').get();
    final d = snap.data()!;
    expect(d['name'], 'Emre');
    expect(d['reason'], 'travel');
    expect(d['interests'], ['food', 'art']);
    expect(d['measuredLevel'], 'b1');
    expect(d['dailyMinutes'], 10);
    expect(d['reminderTime'], '19:00');
    expect(d['timezone'], 'Europe/Rome');
    expect(scheduler.scheduled.first, '19:00');
    expect(find.byKey(const ValueKey('screen-today')), findsOneWidget);
  });

  testWidgets('A0 learner gets no skip-ahead message', (t) async {
    await pumpApp(t);
    await t.enterText(find.byType(TextField), 'Emre');
    await tapText(t, 'Send');
    await tapText(t, 'Travel');
    await tapText(t, 'Food');
    await tapText(t, 'Done');
    for (var i = 0; i < levelTestWords.length; i++) {
      await tapText(t, 'Not sure');
    }
    expect(find.text(levelResult(Cefr.a0).text), findsOneWidget);
    await tapText(t, '5 min');
    await tapText(t, '08:00');
    expect(find.text('We start in Rome.'), findsOneWidget);
    expect(find.textContaining('Further regions'), findsNothing);
  });

  Future<void> runA0Flow(WidgetTester t) async {
    await t.enterText(find.byType(TextField), 'Emre');
    await tapText(t, 'Send');
    await tapText(t, 'Travel');
    await tapText(t, 'Food');
    await tapText(t, 'Done');
    for (var i = 0; i < levelTestWords.length; i++) {
      await tapText(t, 'Not sure');
    }
    await tapText(t, '5 min');
    await tapText(t, '08:00');
    await tapText(t, "Let's go");
  }

  testWidgets('permission denied: no crash, time still saved', (t) async {
    await pumpApp(t, sched: FakeReminderScheduler(grant: false));
    await runA0Flow(t);
    final d = (await db.doc('users/u1').get()).data()!;
    expect(d['reminderTime'], '08:00');
    expect(d['timezone'], 'Europe/Rome');
    expect(find.byKey(const ValueKey('screen-today')), findsOneWidget);
  });

  testWidgets('scheduler failure: no crash, profile still saved', (t) async {
    await pumpApp(t, sched: FakeReminderScheduler(throws: true));
    await runA0Flow(t);
    final d = (await db.doc('users/u1').get()).data()!;
    expect(d['reminderTime'], '08:00');
    expect(find.byKey(const ValueKey('screen-today')), findsOneWidget);
  });

  testWidgets('a failed save shows an error and lets the learner retry', (
    t,
  ) async {
    await pumpApp(t, repo: _FailingSaveRepo(db));
    await runA0Flow(t);
    expect(find.byKey(const ValueKey('screen-onboarding')), findsOneWidget);
    expect(find.textContaining("couldn't save"), findsOneWidget);
    expect((await db.doc('users/u1').get()).exists, isFalse);

    await tapText(t, "Let's go");
    expect((await db.doc('users/u1').get()).exists, isTrue);
    expect(find.byKey(const ValueKey('screen-today')), findsOneWidget);
  });

  testWidgets('interests are limited to four', (t) async {
    await pumpApp(t);
    await t.enterText(find.byType(TextField), 'Emre');
    await tapText(t, 'Send');
    await tapText(t, 'Travel');
    for (final i in ['Food', 'Art', 'History', 'Music', 'Nature']) {
      await tapText(t, i);
    }
    final chips = t.widgetList<FilterChip>(find.byType(FilterChip));
    expect(chips.where((c) => c.selected), hasLength(4));
  });
}
