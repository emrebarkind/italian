import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:material_ui/material_ui.dart' show TimeOfDay;
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

/// Seven Gatto lines, one per weekday (Monday first).
const List<String> gattoReminderLines = [
  "Allora! Your espresso — and today's chapter — are waiting.",
  'Ciao! Rome has a few new words saved just for you.',
  'Psst. Five minutes of Italian now, gelato guilt-free later.',
  "Buongiorno! Gatto here. I've kept your seat warm at the caffè.",
  "Don't leave me chatting to the pigeons — come and practise!",
  'Andiamo! A tiny lesson today keeps the streak (and me) happy.',
  'Eccomi! Your cards are ready and I promise they are gentle today.',
];

/// The weekly lines with the learner's progress first: concepts due for
/// review (weakest first) replace the first days' generic lines.
List<String> progressReminderLines(List<String> dueConcepts) {
  final lines = [...gattoReminderLines];
  final named = dueConcepts.take(2).toList();
  for (var i = 0; i < named.length; i++) {
    lines[i] = i == 0
        ? 'Gatto saved ${named[i]} for you: two minutes today and it sticks.'
        : "${named[i]} is due for a quick review. Ready when you are!";
  }
  return lines;
}

/// Parses "HH:mm".
TimeOfDay parseReminderTime(String hhmm) {
  final parts = hhmm.split(':');
  return TimeOfDay(hour: int.parse(parts[0]), minute: int.parse(parts[1]));
}

String formatReminderTime(TimeOfDay t) =>
    '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

/// Weekly-repeating local reminders, one Gatto line per weekday (Monday
/// first), so the text rotates instead of repeating one fixed body.
abstract class ReminderScheduler {
  /// Asks for notification permission, cancels every previous reminder and
  /// schedules seven weekly ones at [time]. Returns false (and schedules
  /// nothing) when permission is denied.
  Future<bool> schedule(
    TimeOfDay time, {
    List<String> lines = gattoReminderLines,
  });

  Future<void> cancel();

  /// IANA name of the device timezone, e.g. "Europe/Rome".
  Future<String> localTimezone();
}

/// Notification ids are [reminderNotificationId] + weekday (1 = Monday).
const int reminderNotificationId = 4100;

/// The platform calls [LocalReminderScheduler] needs; faked in tests.
abstract class ReminderBackend {
  Future<bool> requestPermission();
  Future<void> cancel(int id);

  /// Repeats every week on [weekday] (DateTime.monday..sunday) at [time].
  Future<void> scheduleWeekly({
    required int id,
    required int weekday,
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
  Future<bool> schedule(
    TimeOfDay time, {
    List<String> lines = gattoReminderLines,
  }) async {
    final granted = await _backend.requestPermission();
    if (!granted) return false;
    await cancel();
    final timezone = await _backend.localTimezone();
    for (var weekday = DateTime.monday; weekday <= DateTime.sunday; weekday++) {
      await _backend.scheduleWeekly(
        id: reminderNotificationId + weekday,
        weekday: weekday,
        time: time,
        body: lines[(weekday - 1) % lines.length],
        timezone: timezone,
      );
    }
    return true;
  }

  @override
  Future<void> cancel() async {
    for (var weekday = DateTime.monday; weekday <= DateTime.sunday; weekday++) {
      await _backend.cancel(reminderNotificationId + weekday);
    }
  }

  @override
  Future<String> localTimezone() => _backend.localTimezone();
}

/// Schedules the reminder and reads the IANA timezone without ever throwing:
/// a platform failure or denied permission just reports `granted: false` (and
/// a null timezone when it cannot be read).
Future<({bool granted, String? timezone})> applyReminder(
  ReminderScheduler scheduler,
  String hhmm, {
  List<String> lines = gattoReminderLines,
}) async {
  var granted = false;
  String? timezone;
  try {
    granted = await scheduler.schedule(parseReminderTime(hhmm), lines: lines);
  } catch (_) {}
  try {
    timezone = await scheduler.localTimezone();
  } catch (_) {}
  return (granted: granted, timezone: timezone);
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
  Future<void> scheduleWeekly({
    required int id,
    required int weekday,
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
    while (first.weekday != weekday || !first.isAfter(now)) {
      first = tz.TZDateTime(
        location,
        first.year,
        first.month,
        first.day + 1,
        time.hour,
        time.minute,
      );
    }
    await _plugin.zonedSchedule(
      id: id,
      title: 'Gatto',
      body: body,
      scheduledDate: first,
      notificationDetails: const NotificationDetails(
        iOS: DarwinNotificationDetails(),
      ),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
    );
  }
}
