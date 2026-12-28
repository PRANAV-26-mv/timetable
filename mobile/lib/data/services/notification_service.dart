import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../models/timetable_models.dart';
import 'android_system_service.dart';
import 'local_cache_service.dart';

/// Manages exact-time Android local notifications using AlarmManager
/// (`AndroidScheduleMode.exactAllowWhileIdle`) with `Asia/Kolkata` timezone awareness.
///
/// Works when the app is open, backgrounded, completely closed, screen-locked,
/// and restores alarms automatically after device reboot via
/// `ScheduledNotificationBootReceiver`.
class NotificationService {
  NotificationService._();
  static final NotificationService instance = NotificationService._();

  static const String _dailyChannelId = 'daily_schedule_ist';
  static const String _dailyChannelName = 'Daily Morning Schedule';
  static const String _reminderChannelId = 'class_reminders_ist';
  static const String _reminderChannelName = 'Upcoming Class Reminders';
  static const String _tzName = 'Asia/Kolkata';

  static const int _dailyBaseId = 1000;
  static const int _firstClassBaseId = 3000;
  static const int _classReminderBaseId = 4000;
  static const int _classStartBaseId = 5000;
  static const int _testNotificationId = 9999;

  final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
  final AndroidSystemService _androidSystem = AndroidSystemService();
  bool _initialized = false;

  Future<void> init() async {
    if (_initialized) return;
    tz_data.initializeTimeZones();
    tz.setLocalLocation(tz.getLocation(_tzName));

    const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
    const initSettings = InitializationSettings(android: androidInit);
    await _plugin.initialize(settings: initSettings);

    final androidPlugin = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    if (androidPlugin != null) {
      await androidPlugin.createNotificationChannel(
        const AndroidNotificationChannel(
          _dailyChannelId,
          _dailyChannelName,
          description: 'Morning summary of your complete daily college timetable in IST.',
          importance: Importance.max,
          playSound: true,
          enableVibration: true,
        ),
      );
      await androidPlugin.createNotificationChannel(
        const AndroidNotificationChannel(
          _reminderChannelId,
          _reminderChannelName,
          description: 'Alerts before your first class and individual lectures/labs.',
          importance: Importance.high,
          playSound: true,
          enableVibration: true,
        ),
      );
    }

    _initialized = true;
  }

  NotificationDetails _dailyDetails(String body) => NotificationDetails(
        android: AndroidNotificationDetails(
          _dailyChannelId,
          _dailyChannelName,
          channelDescription: 'Morning summary of your complete daily college timetable in IST.',
          importance: Importance.max,
          priority: Priority.max,
          visibility: NotificationVisibility.public,
          styleInformation: BigTextStyleInformation(body),
          category: AndroidNotificationCategory.alarm,
          playSound: true,
          enableVibration: true,
        ),
      );

  NotificationDetails _reminderDetails(String body) => NotificationDetails(
        android: AndroidNotificationDetails(
          _reminderChannelId,
          _reminderChannelName,
          channelDescription: 'Alerts before individual classes.',
          importance: Importance.high,
          priority: Priority.high,
          visibility: NotificationVisibility.public,
          styleInformation: BigTextStyleInformation(body),
          category: AndroidNotificationCategory.reminder,
          playSound: true,
          enableVibration: true,
        ),
      );

  String _weekdayName(int weekday) {
    const names = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
    return names[(weekday - 1).clamp(0, 6)];
  }

  String _buildDailyBody(String dayName, List<ClassSession> classes) {
    final active = classes.where((c) => !c.isFree && c.classType != 'break').toList();
    if (active.isEmpty) {
      return 'You have no scheduled classes today ($dayName). Enjoy your day!';
    }
    final lines = <String>['$dayName · ${active.length} class${active.length == 1 ? '' : 'es'}:'];
    for (final c in active) {
      final room = c.classroom.isNotEmpty ? c.classroom : 'As assigned';
      lines.add('${c.startDisplay}–${c.endDisplay} · ${c.subject} ($room)');
    }
    return lines.join('\n');
  }

  Future<void> cancelAllScheduled() async {
    await init();
    await _plugin.cancelAll();
  }

  /// Deterministically cancels & reschedules the next 7 days of exact IST alarms:
  /// - Daily morning complete timetable notification (default 7:00 AM IST)
  /// - Optional 30-min reminder before first class
  /// - Optional per-class reminders (`perClassReminderMinutes` before each class)
  ///
  /// Uses exact AlarmManager (`exactAllowWhileIdle`) when permitted; gracefully falls
  /// back to `inexactAllowWhileIdle` only if Android exact alarm permission is denied.
  Future<int> rescheduleFromDashboard({
    required DashboardData dashboard,
    required NotificationSettingsModel settings,
    LocalCacheService? cache,
  }) async {
    await init();
    await _plugin.cancelAll();

    if (!settings.androidNotificationsEnabled) {
      return 0;
    }

    final hasNotifPerm = await _androidSystem.isNotificationPermissionGranted();
    if (!hasNotifPerm) {
      return 0;
    }

    final exactAllowed = await _androidSystem.canScheduleExactAlarms();
    final mode = exactAllowed
        ? AndroidScheduleMode.exactAllowWhileIdle
        : AndroidScheduleMode.inexactAllowWhileIdle;

    final location = tz.getLocation(_tzName);
    final now = tz.TZDateTime.now(location);

    final timeParts = settings.notificationTime.split(':');
    final notifHour = int.tryParse(timeParts.isNotEmpty ? timeParts[0] : '7') ?? 7;
    final notifMin = int.tryParse(timeParts.length > 1 ? timeParts[1] : '0') ?? 0;

    final scheduledKeys = <String>{};
    int count = 0;

    for (var dayOffset = 0; dayOffset < 7; dayOffset++) {
      final targetDate = DateTime(now.year, now.month, now.day).add(Duration(days: dayOffset));
      final dayName = _weekdayName(targetDate.weekday);

      // Prefer resolved `today` / `tomorrow` schedules (includes holidays & overrides)
      List<ClassSession> dayClasses;
      bool isHoliday = false;
      String holidayTitle = '';
      if (dayOffset == 0 && dashboard.today.dayName == dayName) {
        dayClasses = dashboard.today.classes;
        isHoliday = dashboard.today.isHoliday && !dashboard.today.isSpecialWorkingDay;
        holidayTitle = dashboard.today.holidayTitle;
      } else if (dayOffset == 1 && dashboard.tomorrow.dayName == dayName) {
        dayClasses = dashboard.tomorrow.classes;
        isHoliday = dashboard.tomorrow.isHoliday && !dashboard.tomorrow.isSpecialWorkingDay;
        holidayTitle = dashboard.tomorrow.holidayTitle;
      } else {
        dayClasses = dashboard.weekly[dayName] ?? [];
      }

      final realClasses = dayClasses
          .where((c) => !c.isFree && c.classType != 'break')
          .toList()
        ..sort((a, b) => a.startTime.compareTo(b.startTime));

      // 1. Daily morning complete schedule notification
      final morningTime = tz.TZDateTime(
        location,
        targetDate.year,
        targetDate.month,
        targetDate.day,
        notifHour,
        notifMin,
      );
      if (morningTime.isAfter(now.add(const Duration(seconds: 5)))) {
        final dedupeKey = 'daily:${targetDate.toIso8601String().substring(0, 10)}';
        if (scheduledKeys.add(dedupeKey)) {
          final body = isHoliday
              ? 'Today ($dayName) is a holiday${holidayTitle.isNotEmpty ? ': $holidayTitle' : ''}. No scheduled classes.'
              : _buildDailyBody(dayName, realClasses);
          final title = isHoliday
              ? 'Holiday Today — No Classes'
              : realClasses.isEmpty
                  ? 'Good Morning! No Classes Today'
                  : 'Good Morning! Today’s Schedule ($dayName)';
          await _plugin.zonedSchedule(
            id: _dailyBaseId + dayOffset,
            title: title,
            body: body,
            scheduledDate: morningTime,
            notificationDetails: _dailyDetails(body),
            androidScheduleMode: mode,
            payload: dedupeKey,
          );
          count++;
        }
      }

      if (isHoliday || realClasses.isEmpty) continue;

      // 2. First-class 30-min reminder
      if (settings.firstClassReminderEnabled) {
        final first = realClasses.first;
        final parts = first.startTime.split(':');
        if (parts.length == 2) {
          final sh = int.tryParse(parts[0]) ?? 0;
          final sm = int.tryParse(parts[1]) ?? 0;
          final alertTime = tz.TZDateTime(
            location,
            targetDate.year,
            targetDate.month,
            targetDate.day,
            sh,
            sm,
          ).subtract(const Duration(minutes: 30));
          if (alertTime.isAfter(now.add(const Duration(seconds: 5)))) {
            final room = first.classroom.isNotEmpty ? first.classroom : 'As assigned';
            final body = '${first.subject} starts at ${first.startDisplay} · Room: $room';
            await _plugin.zonedSchedule(
              id: _firstClassBaseId + dayOffset,
              title: 'First Class in 30 min',
              body: body,
              scheduledDate: alertTime,
              notificationDetails: _reminderDetails(body),
              androidScheduleMode: mode,
              payload: 'first:${targetDate.toIso8601String().substring(0, 10)}',
            );
            count++;
          }
        }
      }

      // 3. Individual class reminders (advance alert when enabled)
      if (settings.perClassReminderEnabled) {
        final lead = settings.perClassReminderMinutes.clamp(5, 60);
        for (var idx = 0; idx < realClasses.length && idx < 20; idx++) {
          final cls = realClasses[idx];
          final parts = cls.startTime.split(':');
          if (parts.length != 2) continue;
          final sh = int.tryParse(parts[0]) ?? 0;
          final sm = int.tryParse(parts[1]) ?? 0;
          final alertTime = tz.TZDateTime(
            location,
            targetDate.year,
            targetDate.month,
            targetDate.day,
            sh,
            sm,
          ).subtract(Duration(minutes: lead));
          if (alertTime.isAfter(now.add(const Duration(seconds: 5)))) {
            final room = cls.classroom.isNotEmpty ? cls.classroom : 'As assigned';
            final body = '${cls.startDisplay}–${cls.endDisplay} · Room: $room';
            await _plugin.zonedSchedule(
              id: _classReminderBaseId + (dayOffset * 100) + idx,
              title: '${cls.subject} in $lead min',
              body: body,
              scheduledDate: alertTime,
              notificationDetails: _reminderDetails(body),
              androidScheduleMode: mode,
              payload: 'cls:${cls.id}:${targetDate.toIso8601String().substring(0, 10)}',
            );
            count++;
          }
        }
      }

      // 4. Exact "Class Starting Now" notification for each class (always active when Android notifications are ON)
      for (var idx = 0; idx < realClasses.length && idx < 20; idx++) {
        final cls = realClasses[idx];
        final parts = cls.startTime.split(':');
        if (parts.length != 2) continue;
        final sh = int.tryParse(parts[0]) ?? 0;
        final sm = int.tryParse(parts[1]) ?? 0;
        final startDt = tz.TZDateTime(
          location,
          targetDate.year,
          targetDate.month,
          targetDate.day,
          sh,
          sm,
        );
        if (startDt.isAfter(now.add(const Duration(seconds: 5)))) {
          final room = cls.classroom.isNotEmpty ? cls.classroom : 'As assigned';
          final fac = cls.faculty.isNotEmpty ? '\nFaculty: ${cls.faculty}' : '';
          final body = '${cls.startDisplay}–${cls.endDisplay} · Room: $room$fac';
          await _plugin.zonedSchedule(
            id: _classStartBaseId + (dayOffset * 100) + idx,
            title: 'Class Starting Now: ${cls.subject}',
            body: body,
            scheduledDate: startDt,
            notificationDetails: _reminderDetails(body),
            androidScheduleMode: mode,
            payload: 'start:${cls.id}:${targetDate.toIso8601String().substring(0, 10)}',
          );
          count++;
        }
      }
    }

    if (cache != null) {
      await cache.setLastScheduleHash(
        '${dashboard.timetableVersion}|${settings.notificationTime}|${settings.androidNotificationsEnabled}|${settings.firstClassReminderEnabled}|${settings.perClassReminderEnabled}|${settings.perClassReminderMinutes}|${dashboard.weeklyClasses}',
      );
    }

    return count;
  }

  Future<void> showInstantTestNotification(DashboardData? dashboard) async {
    await init();
    final body = dashboard != null
        ? _buildDailyBody(dashboard.today.dayName, dashboard.today.classes)
        : 'Smart Timetable AI local notification test succeeded. Exact alarms are ready!';
    await _plugin.show(
      id: _testNotificationId,
      title: 'Smart Timetable AI · Test Alert',
      body: body,
      notificationDetails: _dailyDetails(body),
      payload: 'test_local',
    );
  }

  Future<int> pendingCount() async {
    await init();
    final list = await _plugin.pendingNotificationRequests();
    return list.length;
  }
}
