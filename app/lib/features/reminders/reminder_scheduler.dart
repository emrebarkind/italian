import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:material_ui/material_ui.dart' show TimeOfDay;
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

/// Seven Giulia lines; one is chosen per day of the year.
const List<String> giuliaReminderLines = [
  "Allora! Your espresso — and today's chapter — are waiting.",
  'Ciao, bella! Rome has a few new words saved just for you.',
  'Psst. Five minutes of Italian now, gelato guilt-free later.',
  "Buongiorno! Giulia here. I've kept your seat warm at the caffè.",
  "Don't leave me chatting to the pigeons — come and practise!",
  'Andiamo! A tiny lesson today keeps the streak (and me) happy.',
  'Eccomi! Your cards are ready and I promise they are gentle today.',
];

int _dayOfYear(DateTime d) =>
    DateTime.utc(
      d.year,
      d.month,
      d.day,
    ).difference(DateTime.utc(d.year, 1, 1)).inDays +
    1;

/// The reminder text for [date], rotating through [giuliaReminderLines].
String reminderLineFor(DateTime date) =>
    giuliaReminderLines[_dayOfYear(date) % giuliaReminderLines.length];

/// Parses "HH:mm".
TimeOfDay parseReminderTime(String hhmm) {
  final parts = hhmm.split(':');
  return TimeOfDay(hour: int.parse(parts[0]), minute: int.parse(parts[1]));
}

String formatReminderTime(TimeOfDay t) =>
    '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

/// Daily repeating local reminder.
abstract class ReminderScheduler {
  /// Asks for notification permission, cancels the previous reminder and
  /// schedules a new daily one. Returns false (and schedules nothing) when
  /// permission is denied.
  Future<bool> schedule(TimeOfDay time, String giuliaLine);

  Future<void> cancel();

  /// IANA name of the device timezone, e.g. "Europe/Rome".
  Future<String> localTimezone();
}

const int reminderNotificationId = 4101;

/// The platform calls [LocalReminderScheduler] needs; faked in tests.
abstract class ReminderBackend {
  Future<bool> requestPermission();
  Future<void> cancel(int id);
  Future<void> scheduleDaily({
    required int id,
    required TimeOfDay time,
    required String body,
    required String timezone,
  });
  Future<String> localTimezone();
}

class LocalReminderScheduler implements ReminderScheduler {
  LocalReminderScheduler([ReminderBackend? backend])
    : _backend = backend ?? PluginReminderBackend();

  final ReminderBackend _backend;

  @override
  Future<bool> schedule(TimeOfDay time, String giuliaLine) async {
    final granted = await _backend.requestPermission();
    if (!granted) return false;
    await _backend.cancel(reminderNotificationId);
    await _backend.scheduleDaily(
      id: reminderNotificationId,
      time: time,
      body: giuliaLine,
      timezone: await _backend.localTimezone(),
    );
    return true;
  }

  @override
  Future<void> cancel() => _backend.cancel(reminderNotificationId);

  @override
  Future<String> localTimezone() => _backend.localTimezone();
}

class PluginReminderBackend implements ReminderBackend {
  PluginReminderBackend([FlutterLocalNotificationsPlugin? plugin])
    : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;
  bool _initialised = false;

  Future<void> _init() async {
    if (_initialised) return;
    tzdata.initializeTimeZones();
    await _plugin.initialize(
      settings: const InitializationSettings(
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
    );
    _initialised = true;
  }

  @override
  Future<String> localTimezone() async =>
      (await FlutterTimezone.getLocalTimezone()).identifier;

  @override
  Future<bool> requestPermission() async {
    await _init();
    final ios = _plugin
        .resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin
        >();
    final granted = await ios?.requestPermissions(alert: true, sound: true);
    return granted ?? false;
  }

  @override
  Future<void> cancel(int id) async {
    await _init();
    await _plugin.cancel(id: id);
  }

  @override
  Future<void> scheduleDaily({
    required int id,
    required TimeOfDay time,
    required String body,
    required String timezone,
  }) async {
    await _init();
    final location = tz.getLocation(timezone);
    final now = tz.TZDateTime.now(location);
    var first = tz.TZDateTime(
      location,
      now.year,
      now.month,
      now.day,
      time.hour,
      time.minute,
    );
    if (!first.isAfter(now)) {
      first = tz.TZDateTime(
        location,
        now.year,
        now.month,
        now.day + 1,
        time.hour,
        time.minute,
      );
    }
    await _plugin.zonedSchedule(
      id: id,
      title: 'Giulia',
      body: body,
      scheduledDate: first,
      notificationDetails: const NotificationDetails(
        iOS: DarwinNotificationDetails(),
      ),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      matchDateTimeComponents: DateTimeComponents.time,
    );
  }
}
