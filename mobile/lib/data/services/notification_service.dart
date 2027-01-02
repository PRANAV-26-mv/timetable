import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../models/notification_studio_models.dart';
import '../models/timetable_models.dart';
import 'android_system_service.dart';
import 'local_cache_service.dart';

/// Manages exact-time Android notifications in `Asia/Kolkata` timezone.
/// All scheduled & immediate notifications route through Daymark's native Kotlin
/// `AlarmManager` + `RemoteViews` card engine by default (with automatic reboot
/// restore, quiet hours, privacy mode, custom sound/vibration, and auto-removal).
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

  String _weekdayName(int weekday) {
    const names = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
    return names[(weekday - 1).clamp(0, 6)];
  }

  Future<void> cancelAllScheduled() async {
    await init();
    await _plugin.cancelAll();
    await _androidSystem.cancelAllRichAlarms();
  }

  /// Deterministically cancels & reschedules the next 7 days of exact IST alarms
  /// using **Daymark's native Kotlin RemoteViews cards by default** for:
  /// - Daily morning schedule summary
  /// - Optional 30-min reminder before first class
  /// - Optional N-min advance reminder before each class
  /// - Exact "Live Now" alert for every class (auto-removed when class ends!)
  Future<int> rescheduleFromDashboard({
    required DashboardData dashboard,
    required NotificationSettingsModel settings,
    LocalCacheService? cache,
  }) async {
    await init();
    // Clear both legacy plugin alarms & rich timetable alarm slots (keep custom reminders 6000..6999 untouched here)
    await _plugin.cancelAll();
    await _androidSystem.cancelRichRange(1000, 5999);

    if (!settings.androidNotificationsEnabled) {
      return 0;
    }

    final hasNotifPerm = await _androidSystem.isNotificationPermissionGranted();
    if (!hasNotifPerm) {
      return 0;
    }

    final location = tz.getLocation(_tzName);
    final now = tz.TZDateTime.now(location);
    final studioPrefs = await NotificationStudioPrefs.load();
    final localCache = cache ?? LocalCacheService();
    final mutedSubjects = await localCache.getMutedSubjects();
    final hl = await localCache.getHolidayLeaveState();

    final timeParts = settings.notificationTime.split(':');
    final notifHour = int.tryParse(timeParts.isNotEmpty ? timeParts[0] : '7') ?? 7;
    final notifMin = int.tryParse(timeParts.length > 1 ? timeParts[1] : '0') ?? 0;

    final scheduledKeys = <String>{};
    int count = 0;

    for (var dayOffset = 0; dayOffset < 7; dayOffset++) {
      final targetDate = DateTime(now.year, now.month, now.day).add(Duration(days: dayOffset));
      final dateStr = targetDate.toIso8601String().substring(0, 10);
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

      final localSuppressed = LocalCacheService.isDateSuppressedSync(
        enabled: hl.enabled,
        dates: hl.dates,
        leaveStart: hl.leaveStart,
        leaveEnd: hl.leaveEnd,
        dateIso: dateStr,
      );
      if (localSuppressed) {
        isHoliday = true;
        if (holidayTitle.isEmpty) holidayTitle = 'Holiday / Leave Mode';
      }

      final realClasses = dayClasses
          .where((c) => !c.isFree && c.classType != 'break')
          .toList()
        ..sort((a, b) => a.startTime.compareTo(b.startTime));
      final notifyClasses = realClasses
          .where((c) => !mutedSubjects.contains(c.subject.trim().toLowerCase()))
          .toList();

      // 1. Daily morning complete schedule (native RemoteViews card!)
      final morningTime = tz.TZDateTime(
        location,
        targetDate.year,
        targetDate.month,
        targetDate.day,
        notifHour,
        notifMin,
      );
      if (morningTime.isAfter(now.add(const Duration(seconds: 5)))) {
        final dedupeKey = 'daily:$dateStr';
        if (scheduledKeys.add(dedupeKey)) {
          final lines = _buildDailyLines(realClasses);
          final title = isHoliday
              ? 'Holiday · ${holidayTitle.isNotEmpty ? holidayTitle : dayName}'
              : realClasses.isEmpty
                  ? 'Free Day · $dayName'
                  : '$dayName · ${realClasses.length} Class${realClasses.length == 1 ? '' : 'es'}';
          final timingRoom = isHoliday
              ? 'No scheduled classes today'
              : realClasses.isEmpty
                  ? 'Enjoy your day off!'
                  : 'First: ${realClasses.first.startDisplay} · ${_compactRoom(realClasses.first.classroom)}';
          final summaryBody = isHoliday || realClasses.isEmpty
              ? ''
              : lines.take(4).join('\n');
          final nextLine = realClasses.length > 1
              ? 'Then: ${realClasses[1].subject} · ${realClasses[1].startDisplay}'
              : '';

          await _androidSystem.scheduleRichAlarm(
            id: _dailyBaseId + dayOffset,
            triggerAtMs: morningTime.millisecondsSinceEpoch,
            title: title,
            timingRoom: timingRoom,
            faculty: summaryBody,
            countdown: studioPrefs.showCountdown ? (isHoliday ? 'OFF' : '${realClasses.length} today') : '',
            progress: -1,
            nextClass: studioPrefs.showNextClass ? nextLine : '',
            notifType: isHoliday ? 'holiday' : 'upcoming_class',
            theme: studioPrefs.themeId,
            accentHex: studioPrefs.accentHex,
            soundProfile: studioPrefs.soundProfile,
            vibrationPattern: studioPrefs.vibrationPattern,
            privacy: studioPrefs.lockScreenPrivacy,
            itemKey: dedupeKey,
          );
          count++;
        }
      }

      if (isHoliday || notifyClasses.isEmpty) continue;

      // 2. First-class 30-min reminder (native RemoteViews card!)
      if (settings.firstClassReminderEnabled) {
        final first = notifyClasses.first;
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
          if (alertTime.isAfter(now.add(const Duration(seconds: 5))) && !studioPrefs.isInQuietHours(alertTime)) {
            final nextCls = notifyClasses.length > 1 ? notifyClasses[1] : null;
            await _androidSystem.scheduleRichAlarm(
              id: _firstClassBaseId + dayOffset,
              triggerAtMs: alertTime.millisecondsSinceEpoch,
              title: first.subject,
              timingRoom: '${first.startDisplay} – ${first.endDisplay}  ·  ${_compactRoom(first.classroom)}',
              faculty: first.faculty.isNotEmpty ? 'Faculty: ${first.faculty}' : 'First class of $dayName',
              countdown: studioPrefs.showCountdown ? 'in 30m' : '',
              progress: -1,
              nextClass: (studioPrefs.showNextClass && nextCls != null) ? 'Next: ${nextCls.subject} · ${nextCls.startDisplay}' : '',
              notifType: 'upcoming_class',
              theme: studioPrefs.themeId,
              accentHex: studioPrefs.accentHex,
              soundProfile: studioPrefs.soundProfile,
              vibrationPattern: studioPrefs.vibrationPattern,
              privacy: studioPrefs.lockScreenPrivacy,
              autoTimeoutMs: studioPrefs.autoRemoveCompleted ? 30 * 60 * 1000 : 0,
              itemKey: 'first:$dateStr',
            );
            count++;
          }
        }
      }

      // 3. Individual class advance reminders (native RemoteViews card!)
      if (settings.perClassReminderEnabled) {
        final lead = settings.perClassReminderMinutes.clamp(5, 60);
        for (var idx = 0; idx < notifyClasses.length && idx < 20; idx++) {
          final cls = notifyClasses[idx];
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
            final nextCls = (idx + 1 < notifyClasses.length) ? notifyClasses[idx + 1] : null;
            await _androidSystem.scheduleRichAlarm(
              id: _classReminderBaseId + (dayOffset * 100) + idx,
              triggerAtMs: alertTime.millisecondsSinceEpoch,
              title: cls.subject,
              timingRoom: '${cls.startDisplay} – ${cls.endDisplay}  ·  ${_compactRoom(cls.classroom)}',
              faculty: cls.faculty.isNotEmpty ? 'Faculty: ${cls.faculty}' : (cls.subjectCode.isNotEmpty ? 'Code: ${cls.subjectCode}' : ''),
              countdown: studioPrefs.showCountdown ? 'in ${lead}m' : '',
              progress: -1,
              nextClass: (studioPrefs.showNextClass && nextCls != null) ? 'Next: ${nextCls.subject} · ${nextCls.startDisplay}' : '',
              notifType: 'upcoming_class',
              theme: studioPrefs.themeId,
              accentHex: studioPrefs.accentHex,
              soundProfile: studioPrefs.soundProfile,
              vibrationPattern: studioPrefs.vibrationPattern,
              privacy: studioPrefs.lockScreenPrivacy,
              autoTimeoutMs: studioPrefs.autoRemoveCompleted ? lead * 60 * 1000 : 0,
              itemKey: 'cls:${cls.id}:$dateStr',
            );
            count++;
          }
        }
      }

      // 4. Exact "Live Now" card when each class begins (auto-removed when class ends!)
      for (var idx = 0; idx < notifyClasses.length && idx < 20; idx++) {
        final cls = notifyClasses[idx];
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
          final minsDur = (durationMs / 60000).round();
          final nextCls = (idx + 1 < notifyClasses.length) ? notifyClasses[idx + 1] : null;
          await _androidSystem.scheduleRichAlarm(
            id: _classStartBaseId + (dayOffset * 100) + idx,
            triggerAtMs: startDt.millisecondsSinceEpoch,
            title: cls.subject,
            timingRoom: '${cls.startDisplay} – ${cls.endDisplay}  ·  ${_compactRoom(cls.classroom)}',
            faculty: cls.faculty.isNotEmpty ? 'Faculty: ${cls.faculty}' : cls.classType.toUpperCase(),
            countdown: studioPrefs.showCountdown ? '${minsDur}m' : '',
            progress: studioPrefs.showProgressBar ? 10 : -1,
            nextClass: (studioPrefs.showNextClass && nextCls != null) ? 'Next: ${nextCls.subject} · ${nextCls.startDisplay}' : '',
            notifType: 'ongoing_class',
            theme: studioPrefs.themeId,
            accentHex: studioPrefs.accentHex,
            soundProfile: studioPrefs.soundProfile,
            vibrationPattern: studioPrefs.vibrationPattern,
            privacy: studioPrefs.lockScreenPrivacy,
            autoTimeoutMs: studioPrefs.autoRemoveCompleted ? durationMs : 0,
            itemKey: 'start:${cls.id}:$dateStr',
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
    final prefs = await NotificationStudioPrefs.load();
    await showRichPreview(
      prefs: prefs,
      type: NotifCardType.upcomingClass,
      dashboard: dashboard,
    );
  }

  Future<int> scheduleCustomReminders(List<CustomReminderItem> reminders) async {
    await init();
    // Clear previous custom reminder slots (ID range 6000..6999) in both plugin & native engine
    final pending = await _plugin.pendingNotificationRequests();
    for (final req in pending) {
      if (req.id >= 6000 && req.id < 7000) {
        await _plugin.cancel(id: req.id);
      }
    }
    await _androidSystem.cancelRichRange(6000, 6999);

    final prefs = await NotificationStudioPrefs.load();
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

      final cat = rem.category.toLowerCase();
      final mappedType = cat.contains('exam')
          ? 'exam'
          : cat.contains('assign')
              ? 'assignment'
              : 'personal_reminder';
      final timing = rem.leadMinutes > 0
          ? 'In ${rem.leadMinutes} min · ${rem.reminderTime}'
          : 'Scheduled · ${rem.reminderTime}';
      final baseId = 6000 + ((rem.id % 120) * 8);

      if (rem.repeatMode == 'daily') {
        var next = tz.TZDateTime(loc, now.year, now.month, now.day, fireH, fireM);
        if (!next.isAfter(now)) next = next.add(const Duration(days: 1));
        await _androidSystem.scheduleRichAlarm(
          id: baseId,
          triggerAtMs: next.millisecondsSinceEpoch,
          repeatMode: 'daily',
          title: rem.title,
          timingRoom: timing,
          faculty: rem.note,
          countdown: prefs.showCountdown ? 'Daily' : '',
          notifType: mappedType,
          theme: prefs.themeId,
          accentHex: prefs.accentHex,
          soundProfile: prefs.soundProfile,
          vibrationPattern: prefs.vibrationPattern,
          privacy: prefs.lockScreenPrivacy,
          itemKey: 'custom_${rem.id}_daily',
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
          await _androidSystem.scheduleRichAlarm(
            id: baseId + i,
            triggerAtMs: next.millisecondsSinceEpoch,
            repeatMode: 'weekly',
            title: rem.title,
            timingRoom: timing,
            faculty: rem.note,
            countdown: prefs.showCountdown ? days[i].substring(0, 3).toUpperCase() : '',
            notifType: mappedType,
            theme: prefs.themeId,
            accentHex: prefs.accentHex,
            soundProfile: prefs.soundProfile,
            vibrationPattern: prefs.vibrationPattern,
            privacy: prefs.lockScreenPrivacy,
            itemKey: 'custom_${rem.id}_${days[i]}',
          );
          scheduled++;
        }
      } else {
        final dp = rem.reminderDate.split('-');
        if (dp.length != 3) continue;
        final dy = int.tryParse(dp[0]);
        final dm = int.tryParse(dp[1]);
        final dd = int.tryParse(dp[2]);
        if (dy == null || dm == null || dd == null) continue;
        final target = tz.TZDateTime(loc, dy, dm, dd, rh, rm).subtract(Duration(minutes: rem.leadMinutes));
        if (target.isAfter(now.add(const Duration(seconds: 5)))) {
          await _androidSystem.scheduleRichAlarm(
            id: baseId,
            triggerAtMs: target.millisecondsSinceEpoch,
            repeatMode: 'once',
            title: rem.title,
            timingRoom: timing,
            faculty: rem.note,
            countdown: prefs.showCountdown ? rem.reminderDate : '',
            notifType: mappedType,
            theme: prefs.themeId,
            accentHex: prefs.accentHex,
            soundProfile: prefs.soundProfile,
            vibrationPattern: prefs.vibrationPattern,
            privacy: prefs.lockScreenPrivacy,
            itemKey: 'custom_${rem.id}_${rem.reminderDate}',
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
    final nativeCount = await _androidSystem.countRichAlarms();
    final list = await _plugin.pendingNotificationRequests();
    return nativeCount + list.length;
  }
}
