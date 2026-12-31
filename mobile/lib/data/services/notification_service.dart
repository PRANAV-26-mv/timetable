import 'dart:ui';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../models/notification_studio_models.dart';
import '../models/timetable_models.dart';
import 'android_system_service.dart';
import 'local_cache_service.dart';

/// Manages exact-time Android local notifications using AlarmManager
/// (`AndroidScheduleMode.exactAllowWhileIdle`) with `Asia/Kolkata` timezone awareness.
///
/// Uses rich native Android layouts:
/// - `InboxStyleInformation` for the daily morning schedule (one clean row per class)
/// - `BigTextStyleInformation` with structured metadata for class-start & advance alerts
/// - Brand sapphire accent color, subText pills, and organized group keys
class NotificationService {
  NotificationService._();
  static final NotificationService instance = NotificationService._();

  static const String _dailyChannelId = 'daily_schedule_ist';
  static const String _dailyChannelName = 'Daily Morning Schedule';
  static const String _reminderChannelId = 'class_reminders_ist';
  static const String _reminderChannelName = 'Upcoming Class Reminders';
  static const String _tzName = 'Asia/Kolkata';
  static const String _groupDaily = 'com.daymark.DAILY';
  static const String _groupReminders = 'com.daymark.REMINDERS';
  static const Color _brandColor = Color(0xFF5942D4);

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
          description: 'Alerts before your first class and right as each class starts.',
          importance: Importance.high,
          playSound: true,
          enableVibration: true,
        ),
      );
    }

    _initialized = true;
  }

  /// Compact room/faculty text so multi-section strings stay neatly aligned in notifications.
  String _compactRoom(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return 'As assigned';
    final parts = trimmed.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
    if (parts.length <= 2) return parts.join(', ');
    return '${parts.take(2).join(', ')} +${parts.length - 2}';
  }

  String _compactTime(String start, String end) =>
      '${start.replaceAll(':00 ', ' ').trim()}–${end.replaceAll(':00 ', ' ').trim()}';

  List<String> _buildDailyLines(List<ClassSession> classes) {
    final active = classes.where((c) => !c.isFree && c.classType != 'break').toList()
      ..sort((a, b) => a.startTime.compareTo(b.startTime));
    if (active.isEmpty) {
      return ['No scheduled classes today — enjoy your day!'];
    }
    return active.map((c) {
      final time = _compactTime(c.startDisplay, c.endDisplay);
      final room = _compactRoom(c.classroom);
      final tag = c.classType.toLowerCase() == 'lab' ? ' [Lab]' : '';
      return '$time  •  ${c.subject}$tag  ($room)';
    }).toList();
  }

  NotificationDetails _dailyInboxDetails({
    required String title,
    required String subText,
    required List<String> lines,
    required String summaryText,
  }) {
    return NotificationDetails(
      android: AndroidNotificationDetails(
        _dailyChannelId,
        _dailyChannelName,
        channelDescription: 'Morning summary of your complete daily college timetable in IST.',
        importance: Importance.max,
        priority: Priority.max,
        visibility: NotificationVisibility.public,
        category: AndroidNotificationCategory.alarm,
        color: _brandColor,
        colorized: false,
        ongoing: false,
        autoCancel: true,
        ticker: title,
        subText: subText,
        groupKey: _groupDaily,
        showWhen: true,
        playSound: true,
        enableVibration: true,
        styleInformation: InboxStyleInformation(
          lines,
          contentTitle: title,
          summaryText: summaryText,
        ),
      ),
    );
  }

  NotificationDetails _classAlertDetails({
    required String title,
    required String subText,
    required String body,
    required String summaryText,
  }) {
    return NotificationDetails(
      android: AndroidNotificationDetails(
        _reminderChannelId,
        _reminderChannelName,
        channelDescription: 'Alerts before individual classes and when each class starts.',
        importance: Importance.high,
        priority: Priority.high,
        visibility: NotificationVisibility.public,
        category: AndroidNotificationCategory.reminder,
        color: _brandColor,
        ongoing: false,
        autoCancel: true,
        ticker: title,
        subText: subText,
        groupKey: _groupReminders,
        showWhen: true,
        playSound: true,
        enableVibration: true,
        styleInformation: BigTextStyleInformation(
          body,
          contentTitle: title,
          summaryText: summaryText,
        ),
      ),
    );
  }

  String _buildClassBody(ClassSession cls) {
    final room = _compactRoom(cls.classroom);
    final lines = <String>[
      'Time: ${cls.startDisplay} – ${cls.endDisplay}',
      'Room: $room',
      if (cls.subjectCode.isNotEmpty) 'Code: ${cls.subjectCode}',
      if (cls.faculty.isNotEmpty) 'Faculty: ${cls.faculty}',
    ];
    return lines.join('\n');
  }

  String _weekdayName(int weekday) {
    const names = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
    return names[(weekday - 1).clamp(0, 6)];
  }

  Future<void> cancelAllScheduled() async {
    await init();
    await _plugin.cancelAll();
  }

  /// Deterministically cancels & reschedules the next 7 days of exact IST alarms:
  /// - Daily morning InboxStyle timetable (one neatly aligned row per class)
  /// - Optional 30-min reminder before first class
  /// - Optional N-min advance reminder before each class
  /// - Exact "Class Starting Now" alert for every class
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
    final studioPrefs = await NotificationStudioPrefs.load();
    final privacyVis = studioPrefs.lockScreenPrivacy == 'private'
        ? NotificationVisibility.private
        : NotificationVisibility.public;

    final timeParts = settings.notificationTime.split(':');
    final notifHour = int.tryParse(timeParts.isNotEmpty ? timeParts[0] : '7') ?? 7;
    final notifMin = int.tryParse(timeParts.length > 1 ? timeParts[1] : '0') ?? 0;

    final scheduledKeys = <String>{};
    int count = 0;

    for (var dayOffset = 0; dayOffset < 7; dayOffset++) {
      final targetDate = DateTime(now.year, now.month, now.day).add(Duration(days: dayOffset));
      final dayName = _weekdayName(targetDate.weekday);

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

      // 1. Daily morning complete schedule (rich InboxStyle layout)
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
          final lines = isHoliday
              ? ['Holiday${holidayTitle.isNotEmpty ? ': $holidayTitle' : ''} — no classes today.']
              : _buildDailyLines(realClasses);
          final title = isHoliday
              ? 'Holiday Today · $dayName'
              : realClasses.isEmpty
                  ? 'Good Morning · No Classes'
                  : 'Good Morning · ${realClasses.length} Class${realClasses.length == 1 ? '' : 'es'}';
          final summaryText = isHoliday
              ? 'Daymark · IST'
              : realClasses.isEmpty
                  ? '$dayName · Free Day'
                  : 'Daymark · First ${realClasses.first.startDisplay}';
          final shortBody = isHoliday || realClasses.isEmpty
              ? lines.first
              : 'First: ${realClasses.first.subject} at ${realClasses.first.startDisplay} (expand for all)';

          await _plugin.zonedSchedule(
            id: _dailyBaseId + dayOffset,
            title: title,
            body: shortBody,
            scheduledDate: morningTime,
            notificationDetails: _dailyInboxDetails(
              title: title,
              subText: '$dayName · IST',
              lines: lines,
              summaryText: summaryText,
            ),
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
            final title = 'First Class in 30 min';
            final body = '${first.subject}\n${_buildClassBody(first)}';
            await _plugin.zonedSchedule(
              id: _firstClassBaseId + dayOffset,
              title: title,
              body: body,
              scheduledDate: alertTime,
              notificationDetails: _classAlertDetails(
                title: title,
                subText: first.startDisplay,
                body: body,
                summaryText: '$dayName · First Class',
              ),
              androidScheduleMode: mode,
              payload: 'first:${targetDate.toIso8601String().substring(0, 10)}',
            );
            count++;
          }
        }
      }

      // 3. Individual class advance reminders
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
          if (alertTime.isAfter(now.add(const Duration(seconds: 5))) && !studioPrefs.isInQuietHours(alertTime)) {
            final title = 'In $lead min · ${cls.subject}';
            final body = _buildClassBody(cls);
            await _plugin.zonedSchedule(
              id: _classReminderBaseId + (dayOffset * 100) + idx,
              title: title,
              body: body,
              scheduledDate: alertTime,
              notificationDetails: NotificationDetails(
                android: AndroidNotificationDetails(
                  _reminderChannelId,
                  _reminderChannelName,
                  channelDescription: 'Alerts before individual classes and when each class starts.',
                  importance: Importance.high,
                  priority: Priority.high,
                  visibility: privacyVis,
                  category: AndroidNotificationCategory.reminder,
                  color: studioPrefs.accentColor,
                  subText: 'Upcoming · $dayName',
                  groupKey: _groupReminders,
                  autoCancel: true,
                  timeoutAfter: studioPrefs.autoRemoveCompleted ? lead * 60 * 1000 : null,
                  playSound: studioPrefs.soundProfile != 'silent',
                  enableVibration: studioPrefs.vibrationPattern != 'off',
                  styleInformation: BigTextStyleInformation(
                    body,
                    contentTitle: title,
                    summaryText: 'Room ${_compactRoom(cls.classroom)}',
                  ),
                ),
              ),
              androidScheduleMode: mode,
              payload: 'cls:${cls.id}:${targetDate.toIso8601String().substring(0, 10)}',
            );
            count++;
          }
        }
      }

      // 4. Exact "Class Starting Now" notification for every class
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
        if (startDt.isAfter(now.add(const Duration(seconds: 5))) && !studioPrefs.isInQuietHours(startDt)) {
          final ep = cls.endTime.split(':');
          final endDt = ep.length == 2
              ? tz.TZDateTime(
                  location,
                  targetDate.year,
                  targetDate.month,
                  targetDate.day,
                  int.tryParse(ep[0]) ?? 0,
                  int.tryParse(ep[1]) ?? 0,
                )
              : startDt.add(const Duration(minutes: 60));
          final durationMs = endDt.difference(startDt).inMilliseconds.clamp(5 * 60 * 1000, 4 * 3600 * 1000);
          final title = 'Starting Now · ${cls.subject}';
          final body = _buildClassBody(cls);
          await _plugin.zonedSchedule(
            id: _classStartBaseId + (dayOffset * 100) + idx,
            title: title,
            body: body,
            scheduledDate: startDt,
            notificationDetails: NotificationDetails(
              android: AndroidNotificationDetails(
                _reminderChannelId,
                _reminderChannelName,
                channelDescription: 'Alerts when each class starts and auto-removes when done.',
                importance: Importance.high,
                priority: Priority.high,
                visibility: privacyVis,
                category: AndroidNotificationCategory.event,
                color: studioPrefs.accentColor,
                subText: 'Live · ${cls.classType.toUpperCase()}',
                groupKey: _groupReminders,
                autoCancel: true,
                timeoutAfter: studioPrefs.autoRemoveCompleted ? durationMs : null,
                playSound: studioPrefs.soundProfile != 'silent',
                enableVibration: studioPrefs.vibrationPattern != 'off',
                styleInformation: BigTextStyleInformation(
                  body,
                  contentTitle: title,
                  summaryText: 'Room ${_compactRoom(cls.classroom)}',
                ),
              ),
            ),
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
    final dayName = dashboard?.today.dayName.isNotEmpty == true ? dashboard!.today.dayName : 'Today';
    final lines = dashboard != null && dashboard.today.classes.isNotEmpty
        ? _buildDailyLines(dashboard.today.classes)
        : [
            '8:45 AM–10:25 AM  •  Mathematics  (Room 204)',
            '10:40 AM–12:40 PM  •  Data Structures II [Lab]  (IT Lab 1)',
            '1:40 PM–3:10 PM  •  Web Technology  (ME301)',
          ];
    final realCount = dashboard != null && dashboard.today.classes.isNotEmpty
        ? dashboard.today.classes.where((c) => !c.isFree && c.classType != 'break').length
        : lines.length;
    final title = 'Good Morning · $realCount Class${realCount == 1 ? '' : 'es'}';
    final shortBody = 'Previewing rich schedule layout (expand to view all)';

    await _plugin.show(
      id: _testNotificationId,
      title: title,
      body: shortBody,
      notificationDetails: _dailyInboxDetails(
        title: title,
        subText: '$dayName · Test',
        lines: lines,
        summaryText: '$dayName · Smart Timetable AI',
      ),
      payload: 'test_local',
    );
  }

  Future<int> scheduleCustomReminders(List<CustomReminderItem> reminders) async {
    await init();
    // Clear previous custom reminder slots (ID range 6000..6999)
    final pending = await _plugin.pendingNotificationRequests();
    for (final req in pending) {
      if (req.id >= 6000 && req.id < 7000) {
        await _plugin.cancel(id: req.id);
      }
    }

    final exactAllowed = await _androidSystem.canScheduleExactAlarms();
    final mode = exactAllowed
        ? AndroidScheduleMode.exactAllowWhileIdle
        : AndroidScheduleMode.inexactAllowWhileIdle;
    final loc = tz.getLocation(_tzName);
    final now = tz.TZDateTime.now(loc);

    int scheduled = 0;
    const wdMap = {
      'monday': DateTime.monday,
      'tuesday': DateTime.tuesday,
      'wednesday': DateTime.wednesday,
      'thursday': DateTime.thursday,
      'friday': DateTime.friday,
      'saturday': DateTime.saturday,
      'sunday': DateTime.sunday,
    };

    for (final rem in reminders.where((r) => r.isActive)) {
      final parts = rem.reminderTime.split(':');
      if (parts.length != 2) continue;
      final rh = int.tryParse(parts[0]) ?? 9;
      final rm = int.tryParse(parts[1]) ?? 0;
      final baseMinutes = rh * 60 + rm - rem.leadMinutes;
      final fireH = ((baseMinutes ~/ 60) % 24 + 24) % 24;
      final fireM = ((baseMinutes % 60) + 60) % 60;

      final catLabel = rem.category.replaceAll('_', ' ').toUpperCase();
      final title = '$catLabel · ${rem.title}';
      final body = [
        if (rem.leadMinutes > 0) 'Starts in ${rem.leadMinutes} min (${rem.reminderTime})' else 'Scheduled for ${rem.reminderTime}',
        if (rem.note.isNotEmpty) rem.note,
      ].join('\n');

      final baseId = 6000 + ((rem.id % 120) * 8);

      if (rem.repeatMode == 'daily') {
        var next = tz.TZDateTime(loc, now.year, now.month, now.day, fireH, fireM);
        if (!next.isAfter(now)) next = next.add(const Duration(days: 1));
        await _plugin.zonedSchedule(
          id: baseId,
          title: title,
          body: body,
          scheduledDate: next,
          notificationDetails: _classAlertDetails(
            title: title,
            subText: 'Daily Reminder',
            body: body,
            summaryText: 'Smart Timetable AI',
          ),
          androidScheduleMode: mode,
          matchDateTimeComponents: DateTimeComponents.time,
          payload: 'custom_reminder:${rem.id}',
        );
        scheduled++;
      } else if (rem.repeatMode == 'weekly') {
        final days = rem.weekdays.split(',').map((e) => e.trim().toLowerCase()).where((e) => wdMap.containsKey(e)).toList();
        for (int i = 0; i < days.length && i < 7; i++) {
          final targetWd = wdMap[days[i]]!;
          var next = tz.TZDateTime(loc, now.year, now.month, now.day, fireH, fireM);
          while (next.weekday != targetWd || !next.isAfter(now)) {
            next = next.add(const Duration(days: 1));
          }
          await _plugin.zonedSchedule(
            id: baseId + i,
            title: title,
            body: body,
            scheduledDate: next,
            notificationDetails: _classAlertDetails(
              title: title,
              subText: 'Weekly Reminder',
              body: body,
              summaryText: 'Smart Timetable AI',
            ),
            androidScheduleMode: mode,
            matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
            payload: 'custom_reminder:${rem.id}',
          );
          scheduled++;
        }
      } else {
        // Specific date (once)
        final dp = rem.reminderDate.split('-');
        if (dp.length != 3) continue;
        final dy = int.tryParse(dp[0]);
        final dm = int.tryParse(dp[1]);
        final dd = int.tryParse(dp[2]);
        if (dy == null || dm == null || dd == null) continue;
        final target = tz.TZDateTime(loc, dy, dm, dd, rh, rm).subtract(Duration(minutes: rem.leadMinutes));
        if (target.isAfter(now.add(const Duration(seconds: 5)))) {
          await _plugin.zonedSchedule(
            id: baseId,
            title: title,
            body: body,
            scheduledDate: target,
            notificationDetails: _classAlertDetails(
              title: title,
              subText: rem.reminderDate,
              body: body,
              summaryText: 'Smart Timetable AI',
            ),
            androidScheduleMode: mode,
            payload: 'custom_reminder:${rem.id}',
          );
          scheduled++;
        }
      }
    }
    return scheduled;
  }

  Future<void> showBroadcastNotification({
    required int id,
    required String title,
    required String body,
    String notificationType = 'announcement',
  }) async {
    await init();
    final prefs = await NotificationStudioPrefs.load();
    final nowIst = DateTime.now().toUtc().add(const Duration(hours: 5, minutes: 30));
    final isEmergency = notificationType == 'emergency_alert';
    if (!isEmergency && prefs.isInQuietHours(nowIst)) {
      return; // Respect user quiet hours for non-emergency broadcasts
    }
    await _androidSystem.showRichNotification(
      id: 7000 + (id % 500),
      title: title,
      timingRoom: body,
      faculty: 'From Daymark Admin',
      countdown: isEmergency ? 'URGENT' : 'NOW',
      progress: -1,
      notifType: notificationType,
      theme: prefs.themeId,
      accentHex: prefs.accentHex,
      soundProfile: isEmergency ? 'urgent' : prefs.soundProfile,
      vibrationPattern: isEmergency ? 'pulse' : prefs.vibrationPattern,
      privacy: prefs.lockScreenPrivacy,
      itemKey: 'broadcast_$id',
    );
  }

  /// Sends a live native Kotlin RemoteViews card previewing any of the 10 card designs
  /// directly onto the Android notification shade & lock screen.
  Future<bool> showRichPreview({
    required NotificationStudioPrefs prefs,
    required NotifCardType type,
    DashboardData? dashboard,
  }) async {
    await init();
    final sampleCls = dashboard?.nextClass ?? (dashboard?.today.classes.isNotEmpty == true ? dashboard!.today.classes.first : null);
    final subject = sampleCls?.subject ?? 'Data Structures & Algorithms';
    final timingRoom = sampleCls != null
        ? '${sampleCls.startDisplay} – ${sampleCls.endDisplay}  ·  ${sampleCls.classroom.isNotEmpty ? sampleCls.classroom : "Room IT-204"}'
        : '8:45 AM – 10:25 AM  ·  Room IT-204';
    final faculty = sampleCls?.faculty.isNotEmpty == true ? 'Faculty: ${sampleCls!.faculty}' : 'Faculty: Dr. Arun Kumar';

    final (title, sub, extra, countdown, prog, nextTxt) = switch (type) {
      NotifCardType.upcomingClass => (subject, timingRoom, faculty, 'in 10m', -1, 'Next: Python Programming · 10:40 AM'),
      NotifCardType.ongoingClass => (subject, timingRoom, faculty, '24m left', 62, 'Next: Web Technology · 10:40 AM'),
      NotifCardType.exam => ('Mid-Sem Exam · $subject', '9:30 AM – 12:30 PM  ·  Hall B-12', 'Bring ID Card & Hall Ticket', 'Tomorrow', -1, 'Seat No: IT-42'),
      NotifCardType.assignment => ('Lab Record Submission', 'Due 5:00 PM Today  ·  CS304', 'Submit PDF on portal', '3h left', 75, 'Unit 3 · Trees & Graphs'),
      NotifCardType.messMenu => ('Lunch Menu · Special', '12:30 PM – 2:00 PM  ·  Hostel Mess', 'Saffron Rice, Paneer Butter Masala, Roti, Raita', 'Lunch', -1, 'Dinner starts 7:30 PM'),
      NotifCardType.holiday => ('Holiday Declared', 'No scheduled classes today', 'Campus closed · Enjoy your free day', 'Free Day', -1, 'Classes resume tomorrow'),
      NotifCardType.cancellation => ('Cancelled · $subject', '1:40 PM – 3:10 PM slot cancelled', 'Faculty on conference duty', 'Off', -1, 'Next: Software Engg · 3:25 PM'),
      NotifCardType.personalReminder => ('Extra Class Reminder', '4:30 PM – 5:30 PM  ·  Lab 2', 'Bring laptop & notebook', 'in 30m', -1, 'Daily reminder active'),
      NotifCardType.announcement => ('Seminar Today at 3 PM', 'Auditorium Block A', 'Attendance mandatory for 3rd year', 'NEW', -1, 'Posted by Super Admin'),
      NotifCardType.emergencyAlert => ('Campus Weather Alert', 'Afternoon classes shifted online', 'Heavy rain advisory issued', 'URGENT', -1, 'Stay safe & check dashboard'),
    };

    return _androidSystem.showRichNotification(
      id: 8900 + type.index,
      title: title,
      timingRoom: sub,
      faculty: extra,
      countdown: prefs.showCountdown ? countdown : '',
      progress: prefs.showProgressBar ? prog : -1,
      nextClass: prefs.showNextClass ? nextTxt : '',
      notifType: type.id,
      theme: prefs.themeId,
      accentHex: prefs.accentHex,
      soundProfile: type == NotifCardType.emergencyAlert ? 'urgent' : prefs.soundProfile,
      vibrationPattern: type == NotifCardType.emergencyAlert ? 'pulse' : prefs.vibrationPattern,
      privacy: prefs.lockScreenPrivacy,
      autoTimeoutMs: (type == NotifCardType.ongoingClass && prefs.autoRemoveCompleted) ? 1000 * 60 * 45 : 0,
      itemKey: 'preview_${type.id}',
    );
  }

  Future<void> cancelBroadcastNotification(int id) async {
    await init();
    await _plugin.cancel(id: 7000 + (id % 500));
  }

  Future<int> pendingCount() async {
    await init();
    final list = await _plugin.pendingNotificationRequests();
    return list.length;
  }
}
