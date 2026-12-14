import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

/// Daily reading reminder via local notifications. No push server, no
/// tracking: the schedule lives entirely on the device.
class ReminderService {
  ReminderService._();
  static final ReminderService instance = ReminderService._();

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  bool _ready = false;

  Future<void> init() async {
    if (_ready || kIsWeb) return;
    try {
      tz_data.initializeTimeZones();
      const settings = InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(),
      );
      await _plugin.initialize(settings);
      _ready = true;
    } catch (_) {
      // Notifications are best-effort; never block the app on them.
    }
  }

  Future<bool> requestPermission() async {
    if (kIsWeb) return false;
    await init();
    try {
      final android = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      final granted = await android?.requestNotificationsPermission();
      final ios = _plugin.resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin>();
      final iosGranted = await ios?.requestPermissions(
        alert: true,
        badge: true,
        sound: true,
      );
      return granted ?? iosGranted ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Schedule (or reschedule) the daily reminder at "HH:mm" local time.
  Future<void> scheduleDaily(String hhmm) async {
    if (kIsWeb) return;
    await init();
    if (!_ready) return;
    final parts = hhmm.split(':');
    final hour = int.tryParse(parts.first) ?? 7;
    final minute = parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0;
    var when = tz.TZDateTime(
      tz.local,
      DateTime.now().year,
      DateTime.now().month,
      DateTime.now().day,
      hour,
      minute,
    );
    if (when.isBefore(tz.TZDateTime.now(tz.local))) {
      when = when.add(const Duration(days: 1));
    }
    try {
      await _plugin.zonedSchedule(
        1001,
        'Time for your verses',
        'A few ayat today keeps your streak alive.',
        when,
        const NotificationDetails(
          android: AndroidNotificationDetails(
            'daily_reminder',
            'Daily reading reminder',
            channelDescription: 'Reminds you to read your daily verses',
            importance: Importance.defaultImportance,
            priority: Priority.defaultPriority,
          ),
          iOS: DarwinNotificationDetails(),
        ),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
        matchDateTimeComponents: DateTimeComponents.time,
      );
    } catch (_) {
      // Exact-alarm restrictions etc. should not crash the app.
    }
  }

  Future<void> cancel() async {
    if (kIsWeb) return;
    await init();
    try {
      await _plugin.cancel(1001);
    } catch (_) {}
  }
}
