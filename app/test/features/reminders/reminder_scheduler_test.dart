import 'package:material_ui/material_ui.dart' show TimeOfDay;
import 'package:flutter_test/flutter_test.dart';
import 'package:viaggio/features/reminders/reminder_scheduler.dart';

class FakeBackend implements ReminderBackend {
  final calls = <String>[];
  bool granted = true;

  @override
  Future<bool> requestPermission() async {
    calls.add('permission');
    return granted;
  }

  @override
  Future<void> cancel(int id) async => calls.add('cancel:$id');

  @override
  Future<void> scheduleDaily({
    required int id,
    required TimeOfDay time,
    required String body,
    required String timezone,
  }) async => calls.add('schedule:$id:${time.hour}:${time.minute}:$body');

  @override
  Future<String> localTimezone() async => 'Europe/Istanbul';
}

void main() {
  test(
    'schedule cancels the previous notification before scheduling',
    () async {
      final backend = FakeBackend();
      final s = LocalReminderScheduler(backend);
      await s.schedule(const TimeOfDay(hour: 8, minute: 0), 'one');
      await s.schedule(const TimeOfDay(hour: 20, minute: 30), 'two');
      final id = reminderNotificationId;
      expect(backend.calls, [
        'permission',
        'cancel:$id',
        'schedule:$id:8:0:one',
        'permission',
        'cancel:$id',
        'schedule:$id:20:30:two',
      ]);
    },
  );

  test('does not schedule when permission is denied', () async {
    final backend = FakeBackend()..granted = false;
    final s = LocalReminderScheduler(backend);
    final ok = await s.schedule(const TimeOfDay(hour: 8, minute: 0), 'x');
    expect(ok, isFalse);
    expect(backend.calls.where((c) => c.startsWith('schedule')), isEmpty);
  });

  test('localTimezone is an IANA name from the backend', () async {
    expect(
      await LocalReminderScheduler(FakeBackend()).localTimezone(),
      'Europe/Istanbul',
    );
  });

  test('seven Giulia lines rotate by day of year', () {
    expect(giuliaReminderLines, hasLength(7));
    final a = reminderLineFor(DateTime(2026, 1, 1));
    final b = reminderLineFor(DateTime(2026, 1, 2));
    final c = reminderLineFor(DateTime(2026, 1, 8));
    expect(a, isNot(b));
    expect(a, c);
  });

  test('parseReminderTime reads HH:mm', () {
    expect(parseReminderTime('08:05'), const TimeOfDay(hour: 8, minute: 5));
    expect(formatReminderTime(const TimeOfDay(hour: 8, minute: 5)), '08:05');
  });
}
