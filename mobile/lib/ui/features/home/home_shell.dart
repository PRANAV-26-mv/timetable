import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../data/models/festival_garden_models.dart';
import '../../../data/models/notification_studio_models.dart';
import '../../../data/models/timetable_models.dart';
import '../../../data/services/android_system_service.dart';
import '../../../data/services/api_service.dart';
import '../../../data/services/local_cache_service.dart';
import '../../../data/services/notification_service.dart';
import '../../core/animated_nav_bar.dart';
import '../../core/app_feedback.dart';
import '../../core/festival_card.dart';
import '../../core/glass_widgets.dart';
import '../../core/mess_menu_sheet.dart';
import '../../core/profile_sheet.dart';
import '../../core/reminders_sheet.dart';
import '../../core/speed_dial_fab.dart';
import '../../core/theme.dart';
import '../../core/venue_detail_sheet.dart';
import '../admin/admin_screen.dart';
import '../dashboard/today_screen.dart';
import '../garden/garden_screen.dart';
import '../history/history_screen.dart';
import '../settings/settings_screen.dart';
import '../upload/upload_screen.dart';
import '../weekly/weekly_screen.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({
    super.key,
    required this.api,
    required this.cache,
    required this.initialUser,
    required this.onLoggedOut,
  });

  final ApiService api;
  final LocalCacheService cache;
  final UserProfile initialUser;
  final void Function({String? notice}) onLoggedOut;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> with WidgetsBindingObserver {
  final _android = AndroidSystemService();
  final _speedDialKey = GlobalKey<SpeedDialFabState>();

  int _tabIndex = 0;
  bool _openMonthly = false;
  final List<(int, bool)> _navHistory = [];
  DateTime? _lastBackPress;
  late UserProfile _user;
  DashboardData? _dashboard;
  NotificationSettingsModel? _settings;
  List<CustomReminderItem> _reminders = [];
  List<Map<String, dynamic>> _announcements = [];
  FestivalData? _activeFestival;
  GardenData? _garden;
  bool _festivalDismissed = false;
  Timer? _liveTicker;
  bool _isOffline = false;
  int _scheduledAlarmCount = 0;
  int _messMenuItemCount = 0;
  bool _hasCompletedUpload = false;
  bool _isAppResumed = true;
  Set<String> _mutedSubjects = {};
  bool _holidayLeaveSuppressedToday = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _user = widget.initialUser;
    _bootstrapData();
    // Battery-efficient 1s live countdown ticker: runs ONLY while Home tab is visible & resumed!
    _liveTicker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && _isAppResumed && _tabIndex == 0) {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _liveTicker?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _isAppResumed = state == AppLifecycleState.resumed;
    if (_isAppResumed) {
      _checkAndRescheduleIfSystemFlagged();
      if (mounted) setState(() {});
    }
  }

  Future<void> _checkAndRescheduleIfSystemFlagged() async {
    final flagged = await widget.cache.consumeNeedsReschedule();
    if (flagged && _dashboard != null && _settings != null) {
      final count = await NotificationService.instance.rescheduleFromDashboard(
        dashboard: _dashboard!,
        settings: _settings!,
        cache: widget.cache,
      );
      if (mounted) setState(() => _scheduledAlarmCount = count);
    }
  }

  Future<void> _bootstrapData() async {
    // 1. Load offline cache immediately for instant UI startup
    final cachedDash = await widget.cache.loadDashboard();
    final cachedSettings = await widget.cache.loadSettings();
    final cachedFest = await FestivalGardenCache.loadFestival();
    final cachedGarden = await FestivalGardenCache.loadGarden();
    final prefs = await SharedPreferences.getInstance();
    final cachedMessCount = prefs.getInt('daymark_mess_menu_count') ?? 0;
    final cachedUploaded = await widget.cache.hasCompletedUpload();
    final muted = await widget.cache.getMutedSubjects();
    final hl = await widget.cache.getHolidayLeaveState();
    final todayIso = DateTime.now().toUtc().add(const Duration(hours: 5, minutes: 30)).toIso8601String().substring(0, 10);
    final suppressed = LocalCacheService.isDateSuppressedSync(
      enabled: hl.enabled,
      dates: hl.dates,
      leaveStart: hl.leaveStart,
      leaveEnd: hl.leaveEnd,
      dateIso: todayIso,
    );
    final resolvedUploaded = cachedUploaded || (cachedDash != null && cachedDash.timetableVersion > 0);
    if (mounted) {
      setState(() {
        _dashboard = cachedDash;
        _settings = cachedSettings;
        _activeFestival = cachedFest;
        _garden = cachedGarden;
        _messMenuItemCount = cachedMessCount;
        _hasCompletedUpload = resolvedUploaded;
        _mutedSubjects = muted;
        _holidayLeaveSuppressedToday = suppressed;
      });
    }
    if (cachedDash != null) _pushHomeWidgetUpdate(cachedDash);

    // 2. Request Android notification permission politely if not yet granted
    await _android.requestNotificationPermission();

    // 3. Sync live data from FastAPI backend
    await _syncFromBackend();
  }

  Future<void> _syncFromBackend() async {
    try {
      // If user changed notification time offline, push it to backend first instead of overwriting!
      final pendingSync = await widget.cache.hasPendingSettingsSync();
      final cachedSettings = await widget.cache.loadSettings();
      if (pendingSync && cachedSettings != null) {
        try {
          await widget.api.updateSettings({
            'notification_time': cachedSettings.notificationTime,
            'android_notifications_enabled': cachedSettings.androidNotificationsEnabled,
            'first_class_reminder_enabled': cachedSettings.firstClassReminderEnabled,
            'reminder_enabled': cachedSettings.firstClassReminderEnabled,
            'per_class_reminder_enabled': cachedSettings.perClassReminderEnabled,
            'per_class_reminder_minutes': cachedSettings.perClassReminderMinutes,
            'change_alert_enabled': cachedSettings.changeAlertEnabled,
            'tomorrow_preview_enabled': cachedSettings.tomorrowPreviewEnabled,
            'tomorrow_preview_time': cachedSettings.tomorrowPreviewTime,
          });
          await widget.cache.setPendingSettingsSync(false);
        } catch (_) {
          // Keep pending flag set; still preserve local notification time below
        }
      }

      final results = await Future.wait([
        widget.api.fetchMe(),
        widget.api.fetchDashboard(),
        widget.api.fetchSettings(),
      ]);

      final freshUser = results[0] as UserProfile;
      final freshDash = results[1] as DashboardData;
      var freshSettings = results[2] as NotificationSettingsModel;

      // Never overwrite a newer unsynced local daily notification time with an older server value
      final stillPending = await widget.cache.hasPendingSettingsSync();
      final localTime = await widget.cache.getLocalDailyTime();
      if (stillPending && localTime != null && localTime.isNotEmpty) {
        freshSettings = NotificationSettingsModel(
          phoneNumber: freshSettings.phoneNumber,
          phoneVerified: freshSettings.phoneVerified,
          whatsappConsent: freshSettings.whatsappConsent,
          timezone: freshSettings.timezone,
          notificationTime: localTime,
          whatsappEnabled: freshSettings.whatsappEnabled,
          smsEnabled: freshSettings.smsEnabled,
          smsFallbackEnabled: freshSettings.smsFallbackEnabled,
          androidNotificationsEnabled: cachedSettings?.androidNotificationsEnabled ?? freshSettings.androidNotificationsEnabled,
          deliveryMode: freshSettings.deliveryMode,
          firstClassReminderEnabled: cachedSettings?.firstClassReminderEnabled ?? freshSettings.firstClassReminderEnabled,
          perClassReminderEnabled: cachedSettings?.perClassReminderEnabled ?? freshSettings.perClassReminderEnabled,
          perClassReminderMinutes: cachedSettings?.perClassReminderMinutes ?? freshSettings.perClassReminderMinutes,
          changeAlertEnabled: freshSettings.changeAlertEnabled,
          tomorrowPreviewEnabled: freshSettings.tomorrowPreviewEnabled,
          tomorrowPreviewTime: freshSettings.tomorrowPreviewTime,
          whatsappTestMode: freshSettings.whatsappTestMode,
          smsTestMode: freshSettings.smsTestMode,
          smsConfigured: freshSettings.smsConfigured,
          envConfigured: freshSettings.envConfigured,
        );
      }

      await widget.cache.saveUser(freshUser);
      AppTheme.setRole(
        isSuperAdmin: freshUser.isSuperAdmin,
        isAdmin: freshUser.isAdmin,
        assignedTheme: freshUser.assignedTheme,
      );
      await widget.cache.saveDashboard(freshDash.rawJson);
      await widget.cache.saveSettings(freshSettings);

      final newHash =
          '${freshDash.timetableVersion}|${freshSettings.notificationTime}|${freshSettings.androidNotificationsEnabled}|${freshSettings.firstClassReminderEnabled}|${freshSettings.perClassReminderEnabled}|${freshSettings.perClassReminderMinutes}|${freshDash.weeklyClasses}';
      final oldHash = await widget.cache.getLastScheduleHash();
      final flagged = await widget.cache.consumeNeedsReschedule();

      // If this user's service was stopped by Super Admin (and they aren't a super admin),
      // immediately cancel alarms and force logout with a login-page indication!
      if (freshUser.servicePaused && !freshUser.isSuperAdmin) {
        await _logout(
          notice: 'Your service has been stopped by the Super Admin. Please contact your administrator to resume access.',
        );
        return;
      }

      // If global service is stopped, cancel all local alarms immediately
      int count;
      if (freshUser.globalServicePaused || freshUser.servicePaused) {
        await NotificationService.instance.cancelAllScheduled();
        await widget.cache.setLastScheduleHash('PAUSED');
        count = 0;
      } else if (flagged || newHash != oldHash) {
        count = await NotificationService.instance.rescheduleFromDashboard(
          dashboard: freshDash,
          settings: freshSettings,
          cache: widget.cache,
        );
      } else {
        count = await NotificationService.instance.pendingCount();
      }

      // Sync remote Festival Mode & Grow With Time garden (offline-cached, zero APK rebuilds!)
      try {
        final festRes = await widget.api.fetchActiveFestival();
        final festJson = festRes['festival'] as Map<String, dynamic>?;
        final todayIso = festRes['today_iso'] as String? ??
            DateTime.now().toUtc().add(const Duration(hours: 5, minutes: 30)).toIso8601String().substring(0, 10);
        await FestivalGardenCache.saveFestival(festJson);
        final parsed = festJson != null ? FestivalData.fromJson(festJson) : null;
        if (mounted) {
          setState(() => _activeFestival = parsed);
        }
        // Automatically show the posted festival image LARGE & centered on Home on start
        if (parsed != null && parsed.bannerUrl.isNotEmpty && mounted) {
          final prefs = await SharedPreferences.getInstance();
          final seenKey = 'daymark_fest_popup_${parsed.id}_$todayIso';
          if (!(prefs.getBool(seenKey) ?? false) && mounted) {
            await prefs.setBool(seenKey, true);
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) {
                showFestivalCenterPopup(
                  context,
                  festival: parsed,
                  api: widget.api,
                  onGiftClaimed: _syncFromBackend,
                );
              }
            });
          }
        }
      } catch (_) {}
      try {
        final gardenJson = await widget.api.fetchMyGarden();
        await FestivalGardenCache.saveGarden(gardenJson);
        if (mounted) {
          setState(() => _garden = GardenData.fromJson(gardenJson));
        }
      } catch (_) {}
      try {
        final messStatus = await widget.api.fetchMessMenuStatus();
        final count = (messStatus['item_count'] as num?)?.toInt() ?? 0;
        final prefs = await SharedPreferences.getInstance();
        await prefs.setInt('daymark_mess_menu_count', count);
        if (mounted) {
          setState(() => _messMenuItemCount = count);
        }
      } catch (_) {}

      // Always keep custom reminders & broadcast announcements synced
      try {
        final policy = await widget.api.fetchNotificationStudioPolicy();
        final styleMode = policy['notification_style'] as String? ?? 'rich';
        await _android.setNotificationStyleMode(styleMode);
        final curPrefs = await NotificationStudioPrefs.load();
        if (curPrefs.styleMode != styleMode) {
          await curPrefs.copyWith(styleMode: styleMode).save();
        }
      } catch (_) {}
      try {
        final freshReminders = await widget.api.fetchReminders();
        await NotificationService.instance.scheduleCustomReminders(freshReminders);
        if (mounted) setState(() => _reminders = freshReminders);
      } catch (_) {}

      try {
        final anns = await widget.api.fetchAnnouncements();
        final prefs = await SharedPreferences.getInstance();
        final dismissedList = prefs.getStringList('st_dismissed_announcements') ?? const <String>[];
        final dismissedIds = dismissedList.map((e) => int.tryParse(e) ?? -1).toSet();
        if (anns.isNotEmpty) {
          final lastSeenId = prefs.getInt('st_last_broadcast_id') ?? 0;
          final newestId = (anns.first['id'] as num?)?.toInt() ?? 0;
          if (newestId > lastSeenId) {
            await prefs.setInt('st_last_broadcast_id', newestId);
            if (lastSeenId > 0 && !dismissedIds.contains(newestId)) {
              await NotificationService.instance.showBroadcastNotification(
                id: newestId,
                title: anns.first['title'] as String? ?? 'Announcement',
                body: anns.first['message'] as String? ?? '',
              );
            }
          }
        }
        final visible = anns.where((a) => !dismissedIds.contains((a['id'] as num?)?.toInt() ?? -1)).toList();
        if (mounted) setState(() => _announcements = visible);
      } catch (_) {}

      final totalPending = await NotificationService.instance.pendingCount();
      final serverHasTT = freshDash.timetableVersion > 0;
      await widget.cache.setHasCompletedUpload(serverHasTT);
      final muted = await widget.cache.getMutedSubjects();
      final hl = await widget.cache.getHolidayLeaveState();
      final todayIso = DateTime.now().toUtc().add(const Duration(hours: 5, minutes: 30)).toIso8601String().substring(0, 10);
      final suppressed = LocalCacheService.isDateSuppressedSync(
        enabled: hl.enabled,
        dates: hl.dates,
        leaveStart: hl.leaveStart,
        leaveEnd: hl.leaveEnd,
        dateIso: todayIso,
      );
      _pushHomeWidgetUpdate(freshDash);
      if (mounted) {
        setState(() {
          _user = freshUser;
          _dashboard = freshDash;
          _settings = freshSettings;
          _isOffline = false;
          _scheduledAlarmCount = totalPending > 0 ? totalPending : count;
          _hasCompletedUpload = serverHasTT;
          _mutedSubjects = muted;
          _holidayLeaveSuppressedToday = suppressed;
        });
      }
    } on ApiException catch (e) {
      if (e.isServicePaused) {
        await _logout(notice: e.message);
        return;
      }
      final count = await NotificationService.instance.pendingCount();
      if (mounted) {
        setState(() {
          _isOffline = true;
          _scheduledAlarmCount = count;
        });
      }
    } catch (_) {
      // Offline / unreachable backend: keep cached schedule and alarms active!
      final count = await NotificationService.instance.pendingCount();
      if (mounted) {
        setState(() {
          _isOffline = true;
          _scheduledAlarmCount = count;
        });
      }
    }
  }

  Future<void> _pushHomeWidgetUpdate(DashboardData dash) async {
    final classes = dash.today.classes.where((c) => !c.isFree && c.classType != 'break').toList()
      ..sort((a, b) => a.startTime.compareTo(b.startTime));
    final nowIst = DateTime.now().toUtc().add(const Duration(hours: 5, minutes: 30));
    final nowMin = nowIst.hour * 60 + nowIst.minute;
    int toMin(String hhmm) {
      final p = hhmm.split(':');
      if (p.length != 2) return -1;
      return (int.tryParse(p[0]) ?? 0) * 60 + (int.tryParse(p[1]) ?? 0);
    }

    String status = 'DONE';
    String title = classes.isEmpty ? 'No classes today' : "Today's classes completed";
    String meta = dash.today.dayName;
    String next = '';

    for (int i = 0; i < classes.length; i++) {
      final c = classes[i];
      final s = toMin(c.startTime);
      final e = toMin(c.endTime);
      if (nowMin >= s && nowMin < e) {
        status = 'LIVE · ${e - nowMin}m left';
        title = c.subject;
        meta = '${c.startDisplay} – ${c.endDisplay}${c.classroom.isNotEmpty ? " · ${c.classroom}" : ""}';
        if (i + 1 < classes.length) {
          next = 'Next: ${classes[i + 1].subject} · ${classes[i + 1].startDisplay}';
        }
        break;
      } else if (s > nowMin) {
        status = 'UP NEXT · in ${s - nowMin}m';
        title = c.subject;
        meta = '${c.startDisplay} – ${c.endDisplay}${c.classroom.isNotEmpty ? " · ${c.classroom}" : ""}';
        if (i + 1 < classes.length) {
          next = 'Then: ${classes[i + 1].subject} · ${classes[i + 1].startDisplay}';
        }
        break;
      }
    }
    await _android.updateHomeWidget(status: status, title: title, meta: meta, next: next);
  }

  Future<void> _toggleSubjectMute(String subject) async {
    final nowMuted = await widget.cache.toggleMutedSubject(subject);
    final updatedMuted = await widget.cache.getMutedSubjects();
    if (mounted) {
      setState(() => _mutedSubjects = updatedMuted);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(nowMuted ? 'Muted alerts for $subject' : 'Alerts re-enabled for $subject'),
        ),
      );
    }
    if (_dashboard != null && _settings != null) {
      final count = await NotificationService.instance.rescheduleFromDashboard(
        dashboard: _dashboard!,
        settings: _settings!,
        cache: widget.cache,
      );
      if (mounted) setState(() => _scheduledAlarmCount = count);
    }
  }

  Future<void> _handleSettingsSaved(NotificationSettingsModel updated, {bool syncedToCloud = false}) async {
    await widget.cache.saveSettings(updated);
    await widget.cache.setLocalDailyTime(updated.notificationTime);
    await widget.cache.setPendingSettingsSync(!syncedToCloud);
    final hl = await widget.cache.getHolidayLeaveState();
    final todayIso = DateTime.now().toUtc().add(const Duration(hours: 5, minutes: 30)).toIso8601String().substring(0, 10);
    final suppressed = LocalCacheService.isDateSuppressedSync(
      enabled: hl.enabled,
      dates: hl.dates,
      leaveStart: hl.leaveStart,
      leaveEnd: hl.leaveEnd,
      dateIso: todayIso,
    );
    if (mounted) setState(() => _holidayLeaveSuppressedToday = suppressed);
    int count = _scheduledAlarmCount;
    if (_dashboard != null) {
      count = await NotificationService.instance.rescheduleFromDashboard(
        dashboard: _dashboard!,
        settings: updated,
        cache: widget.cache,
      );
    }
    if (mounted) {
      setState(() {
        _settings = updated;
        _scheduledAlarmCount = count;
      });
    }
  }

  Future<void> _logout({String? notice}) async {
    await NotificationService.instance.cancelAllScheduled();
    await widget.api.setToken(null);
    await widget.cache.clearAll();
    widget.onLoggedOut(notice: notice);
  }

  Future<void> _openAddReminder() async {
    final saved = await showCreateReminderSheet(context, api: widget.api);
    if (saved) {
      await _syncFromBackend();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Reminder created & exact Android alarm set!')),
        );
      }
    }
  }

  Future<void> _toggleReminder(CustomReminderItem item, bool active) async {
    try {
      await widget.api.toggleReminder(item.id, active);
      await _syncFromBackend();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  Future<void> _dismissAnnouncement(int id) async {
    setState(() {
      _announcements = _announcements.where((a) => ((a['id'] as num?)?.toInt() ?? -1) != id).toList();
    });
    final prefs = await SharedPreferences.getInstance();
    final current = (prefs.getStringList('st_dismissed_announcements') ?? const <String>[]).toSet();
    current.add(id.toString());
    await prefs.setStringList('st_dismissed_announcements', current.toList());
    await NotificationService.instance.cancelBroadcastNotification(id);
  }

  Future<void> _deleteAnnouncementForAll(int id) async {
    try {
      await widget.api.adminDeleteAnnouncement(id);
      await _dismissAnnouncement(id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Announcement deleted for everyone.')),
        );
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  Future<void> _deleteReminder(CustomReminderItem item) async {
    try {
      await widget.api.deleteReminder(item.id);
      await _syncFromBackend();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Reminder deleted.')));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  void _navigateTo(int index, {bool monthly = false}) {
    _speedDialKey.currentState?.close();
    if (_tabIndex == index && _openMonthly == monthly) return;
    _navHistory.add((_tabIndex, _openMonthly));
    if (_navHistory.length > 25) {
      _navHistory.removeAt(0);
    }
    setState(() {
      _tabIndex = index;
      _openMonthly = monthly;
    });
  }

  void _handleBackPress() {
    // 0. If the Speed Dial menu is expanded, close it smoothly first
    if (_speedDialKey.currentState?.isOpen == true) {
      _speedDialKey.currentState?.close();
      return;
    }
    // 1. Step back through every previously visited screen/tab
    if (_navHistory.isNotEmpty) {
      final prev = _navHistory.removeLast();
      HapticFeedback.selectionClick();
      setState(() {
        _tabIndex = prev.$1;
        _openMonthly = prev.$2;
      });
      return;
    }
    // 2. If not on Home (Today) yet, return to Today first
    if (_tabIndex != 0 || _openMonthly) {
      HapticFeedback.selectionClick();
      setState(() {
        _tabIndex = 0;
        _openMonthly = false;
      });
      return;
    }
    // 3. Already at root Today screen -> double-back within 2s exits APK cleanly
    final now = DateTime.now();
    if (_lastBackPress != null && now.difference(_lastBackPress!) < const Duration(seconds: 2)) {
      SystemNavigator.pop();
      return;
    }
    _lastBackPress = now;
    if (mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            duration: Duration(seconds: 2),
            content: Text('Press back again to exit'),
          ),
        );
    }
  }

  Future<void> _uploadMessMenuFromHome() async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf', 'xlsx', 'csv'],
    );
    if (files.isEmpty || files.first.path == null) return;
    try {
      final res = await widget.api.adminUploadMessMenu(File(files.first.path!));
      final saved = (res['saved_count'] as num?)?.toInt() ?? 0;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt('daymark_mess_menu_count', saved);
      if (mounted) {
        setState(() => _messMenuItemCount = saved);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Uploaded $saved meal slots from ${res['filename']}!')),
        );
      }
      await _syncFromBackend();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Mess menu upload failed: $e')),
        );
      }
    }
  }

  void _openProfileSheet() {
    showProfileSheet(
      context,
      user: _user,
      dashboard: _dashboard,
      scheduledAlarmCount: _scheduledAlarmCount,
      onOpenCard: () => showVirtualCardSheet(
        context,
        user: _user,
        dashboard: _dashboard,
        scheduledAlarmCount: _scheduledAlarmCount,
      ),
      onAddReminder: _openAddReminder,
      onGoMonthly: () => _navigateTo(1, monthly: true),
      onGoUpload: () => _navigateTo(2),
      onGoSettings: () => _navigateTo(3),
      onGoHistory: () => _navigateTo(4),
      onGoAdmin: _user.canShareTimetable ? () => _navigateTo(5) : null,
      onSetOwnTheme: _user.isSuperAdmin
          ? (themeKey) async {
              await widget.api.adminSetUserTheme(_user.id, themeKey);
              await _syncFromBackend();
            }
          : null,
      onLogout: _logout,
    );
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      TodayScreen(
        user: _user,
        dashboard: _dashboard,
        isOffline: _isOffline,
        scheduledAlarmCount: _scheduledAlarmCount,
        onRefresh: _syncFromBackend,
        onGoUpload: () => _navigateTo(2),
        onGoSettings: () => _navigateTo(3),
        onGoMonthly: () => _navigateTo(1, monthly: true),
        onOpenProfile: _openProfileSheet,
        reminders: _reminders,
        announcements: _announcements,
        onAddReminder: _openAddReminder,
        onToggleReminder: _toggleReminder,
        onDeleteReminder: _deleteReminder,
        onDismissAnnouncement: _dismissAnnouncement,
        onDeleteAnnouncementForAll: _user.isSuperAdmin ? _deleteAnnouncementForAll : null,
        onOpenMessMenu: (meal) => showMessMenuSheet(context, api: widget.api, initialMeal: meal),
        messMenuItemCount: _messMenuItemCount,
        onUploadMessMenu: _user.isSuperAdmin ? _uploadMessMenuFromHome : null,
        api: widget.api,
        activeFestival: _festivalDismissed ? null : _activeFestival,
        garden: _garden,
        onOpenGarden: () async {
          await Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => GardenScreen(api: widget.api, initialGarden: _garden),
            ),
          );
          if (mounted) _syncFromBackend();
        },
        onFestivalUpdated: _syncFromBackend,
        onDismissFestival: () => setState(() => _festivalDismissed = true),
        mutedSubjects: _mutedSubjects,
        onToggleSubjectMute: _toggleSubjectMute,
        isHolidayLeaveSuppressed: _holidayLeaveSuppressedToday,
      ),
      WeeklyScreen(
        api: widget.api,
        dashboard: _dashboard,
        initialMonthly: _openMonthly,
        onTimetableChanged: _syncFromBackend,
      ),
      UploadScreen(
        api: widget.api,
        onSaved: () async {
          await widget.cache.setHasCompletedUpload(true);
          if (mounted) {
            setState(() => _hasCompletedUpload = true);
          }
          await _syncFromBackend();
          if (mounted) {
            _navHistory.clear();
            setState(() {
              _tabIndex = 0;
              _openMonthly = false;
            });
          }
        },
      ),
      SettingsScreen(
        api: widget.api,
        dashboard: _dashboard,
        settings: _settings,
        scheduledAlarmCount: _scheduledAlarmCount,
        onSettingsSaved: (updated, {bool syncedToCloud = false}) =>
            _handleSettingsSaved(updated, syncedToCloud: syncedToCloud),
        onOpenHistory: () => _navigateTo(4),
        onLogout: _logout,
      ),
      HistoryScreen(api: widget.api),
      if (_user.canShareTimetable)
        AdminScreen(
          api: widget.api,
          currentUser: _user,
          onServiceStateChanged: _syncFromBackend,
        ),
    ];

    final navItems = <AnimatedNavItem>[
      const AnimatedNavItem(icon: Icons.today_outlined, selectedIcon: Icons.today_rounded, label: 'Today'),
      const AnimatedNavItem(icon: Icons.calendar_view_week_outlined, selectedIcon: Icons.calendar_view_week_rounded, label: 'Weekly'),
      const AnimatedNavItem(icon: Icons.upload_file_outlined, selectedIcon: Icons.upload_file_rounded, label: 'Upload'),
      const AnimatedNavItem(icon: Icons.tune_outlined, selectedIcon: Icons.tune_rounded, label: 'Settings'),
      const AnimatedNavItem(icon: Icons.history_outlined, selectedIcon: Icons.history_rounded, label: 'History'),
      if (_user.canShareTimetable)
        AnimatedNavItem(
          icon: _user.isSuperAdmin ? Icons.admin_panel_settings_outlined : Icons.share_outlined,
          selectedIcon: _user.isSuperAdmin ? Icons.admin_panel_settings_rounded : Icons.share_rounded,
          label: _user.isSuperAdmin ? 'Admin' : 'Share',
        ),
    ];

    final safeIndex = _tabIndex.clamp(0, pages.length - 1);
    final showSpeedDial = safeIndex == 0 && _hasCompletedUpload;
    final speedDialActions = <SpeedDialAction>[
      SpeedDialAction(
        icon: Icons.upload_file_rounded,
        label: 'Upload Timetable',
        onTap: () => _navigateTo(2),
      ),
      if (_user.isSuperAdmin)
        SpeedDialAction(
          icon: Icons.restaurant_menu_rounded,
          label: 'Upload Mess Menu',
          color: AppTheme.gold,
          onTap: _uploadMessMenuFromHome,
        ),
      SpeedDialAction(
        icon: Icons.add_alarm_rounded,
        label: 'Add Reminder',
        onTap: _openAddReminder,
      ),
      SpeedDialAction(
        icon: Icons.credit_card_rounded,
        label: 'Virtual Pass',
        onTap: () => showVirtualCardSheet(
          context,
          user: _user,
          dashboard: _dashboard,
          scheduledAlarmCount: _scheduledAlarmCount,
        ),
      ),
      SpeedDialAction(
        icon: Icons.calendar_month_rounded,
        label: 'Monthly View',
        onTap: () => _navigateTo(1, monthly: true),
      ),
      if (_garden != null && _garden!.enabled)
        SpeedDialAction(
          icon: Icons.park_rounded,
          label: 'Grow With Time',
          color: AppTheme.green,
          onTap: () async {
            await Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => GardenScreen(api: widget.api, initialGarden: _garden),
              ),
            );
            if (mounted) _syncFromBackend();
          },
        ),
    ];

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _handleBackPress();
      },
      child: Scaffold(
      extendBody: true,
      body: Stack(
        fit: StackFit.expand,
        children: [
          LiquidBackground(
            child: SafeArea(
              bottom: false,
              child: AnimatedSwitcher(
                duration: AppFeedback.duration(context, 220),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                transitionBuilder: (child, anim) {
                  final slide = Tween<Offset>(
                    begin: const Offset(0, 0.02),
                    end: Offset.zero,
                  ).animate(anim);
                  return FadeTransition(
                    opacity: anim,
                    child: SlideTransition(position: slide, child: child),
                  );
                },
                child: KeyedSubtree(
                  key: ValueKey<int>(safeIndex),
                  child: pages[safeIndex],
                ),
              ),
            ),
          ),
          if (showSpeedDial)
            SpeedDialFab(
              key: _speedDialKey,
              actions: speedDialActions,
            ),
        ],
      ),
      bottomNavigationBar: AnimatedBottomNavBar(
        items: navItems,
        selectedIndex: safeIndex,
        onSelected: (i) => _navigateTo(i, monthly: false),
      ),
      ),
    );
  }
}
