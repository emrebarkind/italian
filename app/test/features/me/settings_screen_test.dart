import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:viaggio/app/providers.dart';
import 'package:viaggio/app/region_palette.dart';
import 'package:viaggio/app/theme.dart';
import 'package:viaggio/data/user_repository.dart';
import 'package:viaggio/features/me/settings_screen.dart';
import 'package:viaggio/features/reminders/reminder_scheduler.dart';

import '../../support/fakes.dart';

class FakeScheduler implements ReminderScheduler {
  final calls = <String>[];
  bool grant = true;

  @override
  Future<bool> schedule(TimeOfDay time, String giuliaLine) async {
    calls.add('cancel');
    if (!grant) return false;
    calls.add('schedule:${time.hour}:${time.minute}:$giuliaLine');
    return true;
  }

  @override
  Future<void> cancel() async => calls.add('cancel-only');

  @override
  Future<String> localTimezone() async => 'Europe/Rome';
}

void main() {
  late FakeFirebaseFirestore db;
  late FakeScheduler scheduler;

  Future<void> pump(WidgetTester t) async {
    db = FakeFirebaseFirestore();
    scheduler = FakeScheduler();
    await db.doc('users/u1').set({
      'name': 'Emre',
      'reason': 'travel',
      'interests': <String>[],
      'measuredLevel': 'a0',
      'dailyMinutes': 10,
      'reminderTime': '08:00',
      'timezone': 'CET',
      'streak': {'current': 1, 'longest': 1, 'freezes': 1},
    });
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          userRepositoryProvider.overrideWithValue(
            UserRepository(firestore: db, uid: 'u1'),
          ),
          reminderSchedulerProvider.overrideWithValue(scheduler),
          nowProvider.overrideWithValue(() => DateTime(2026, 12, 22, 9)),
          timePickerProvider.overrideWithValue(
            (context, initial) async => const TimeOfDay(hour: 19, minute: 45),
          ),
        ],
        child: MaterialApp(
          theme: buildTheme(RegionPalette.rome),
          home: const SettingsScreen(),
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  testWidgets('changing the reminder time reschedules and stores IANA tz', (
    t,
  ) async {
    await pump(t);
    expect(find.text('08:00'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('reminder-time')));
    await settle(t);
    expect(scheduler.calls, [
      'cancel',
      'schedule:19:45:${reminderLineFor(DateTime(2026, 12, 22, 9))}',
    ]);
    final data = (await db.doc('users/u1').get()).data()!;
    expect(data['reminderTime'], '19:45');
    expect(data['timezone'], 'Europe/Rome');
    expect(find.text('19:45'), findsOneWidget);
  });

  testWidgets('denied permission keeps the old time and says so', (t) async {
    await pump(t);
    scheduler.grant = false;
    await t.tap(find.byKey(const ValueKey('reminder-time')));
    await settle(t);
    expect((await db.doc('users/u1').get()).data()!['reminderTime'], '08:00');
    expect(find.textContaining('notifications'), findsWidgets);
  });
}
