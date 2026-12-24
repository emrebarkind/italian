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
  Future<void> scheduleWeekly({
    required int id,
    required int weekday,
    required TimeOfDay time,
    required String body,
    required String timezone,
  }) async =>
      calls.add('schedule:$id:$weekday:${time.hour}:${time.minute}:$body');

  @override
  Future<String> localTimezone() async => 'Europe/Istanbul';
}

void main() {
  test('schedules seven weekly reminders with distinct lines', () async {
    final backend = FakeBackend();
    await LocalReminderScheduler(backend)
        .schedule(const TimeOfDay(hour: 8, minute: 0));
    final scheduled = backend.calls.where((c) => c.startsWith('schedule'));
    expect(scheduled, hasLength(7));
    final weekdays = scheduled.map((c) => c.split(':')[2]).toList();
    expect(weekdays, ['1', '2', '3', '4', '5', '6', '7']);
    final bodies = scheduled.map((c) => c.split(':').skip(5).join(':')).toSet();
    expect(bodies, hasLength(7));
    expect(bodies, gattoReminderLines.toSet());
  });

  test('cancels all previous reminders before scheduling again', () async {
    final backend = FakeBackend();
    final s = LocalReminderScheduler(backend);
    await s.schedule(const TimeOfDay(hour: 8, minute: 0));
    backend.calls.clear();
    await s.schedule(const TimeOfDay(hour: 20, minute: 30));
    final firstSchedule = backend.calls.indexWhere(
      (c) => c.startsWith('schedule'),
    );
    final cancels = backend.calls.take(firstSchedule).toList();
    expect(cancels.where((c) => c.startsWith('cancel')), hasLength(7));
    expect(
      backend.calls.where((c) => c.startsWith('schedule')),
      everyElement(contains(':20:30:')),
    );
  });

  test('does not schedule when permission is denied', () async {
    final backend = FakeBackend()..granted = false;
    final ok = await LocalReminderScheduler(backend)
        .schedule(const TimeOfDay(hour: 8, minute: 0));
    expect(ok, isFalse);
    expect(backend.calls.where((c) => c.startsWith('schedule')), isEmpty);
  });

  test('localTimezone is an IANA name from the backend', () async {
    expect(
      await LocalReminderScheduler(FakeBackend()).localTimezone(),
      'Europe/Istanbul',
    );
  });

  test('seven Gatto lines', () => expect(gattoReminderLines, hasLength(7)));

  test('parseReminderTime reads HH:mm', () {
    expect(parseReminderTime('08:05'), const TimeOfDay(hour: 8, minute: 5));
    expect(formatReminderTime(const TimeOfDay(hour: 8, minute: 5)), '08:05');
  });

  group('progressReminderLines', () {
    test('with nothing due, the usual seven lines', () {
      expect(progressReminderLines(const []), gattoReminderLines);
    });

    test('names the concepts due for review on the first days', () {
      final lines = progressReminderLines(const ['Essere', 'Articles']);
      expect(lines, hasLength(7));
      expect(lines[0], contains('Essere'));
      expect(lines[1], contains('Articles'));
      expect(lines.sublist(2), gattoReminderLines.sublist(2));
    });
  });
}
