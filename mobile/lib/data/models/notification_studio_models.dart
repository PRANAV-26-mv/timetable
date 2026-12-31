import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum NotifThemeId {
  premiumPurple('premium_purple', 'Premium Purple', Color(0xFF23164C), Color(0xFF5942D4), Colors.white),
  amoledBlack('amoled_black', 'AMOLED Black', Color(0xFF000000), Color(0xFF5942D4), Colors.white),
  minimalWhite('minimal_white', 'Minimal White', Color(0xFFFFFFFF), Color(0xFF5942D4), Color(0xFF0F172A)),
  oceanBlue('ocean_blue', 'Ocean Blue', Color(0xFF0B1F3F), Color(0xFF38BDF8), Colors.white),
  emeraldGreen('emerald_green', 'Emerald Green', Color(0xFF07271F), Color(0xFF10B981), Colors.white),
  sunsetOrange('sunset_orange', 'Sunset Orange', Color(0xFF2B140C), Color(0xFFF97316), Colors.white),
  dynamicSubject('dynamic_subject', 'Dynamic Subject', Color(0xFF1F2A44), Color(0xFFD94F3D), Colors.white),
  systemDefault('system_default', 'System Default', Color(0xFF1E293B), Color(0xFF6366F1), Colors.white);

  const NotifThemeId(this.id, this.label, this.cardBg, this.defaultAccent, this.textColor);
  final String id;
  final String label;
  final Color cardBg;
  final Color defaultAccent;
  final Color textColor;

  static NotifThemeId fromId(String? raw) => NotifThemeId.values.firstWhere(
        (e) => e.id == (raw ?? '').toLowerCase(),
        orElse: () => NotifThemeId.premiumPurple,
      );
}

enum NotifCardType {
  upcomingClass('upcoming_class', 'Upcoming Class', Color(0xFF5942D4), Icons.schedule_rounded),
  ongoingClass('ongoing_class', 'Ongoing Class', Color(0xFF059669), Icons.play_circle_filled_rounded),
  exam('exam', 'Examination', Color(0xFFDC2626), Icons.assignment_late_rounded),
  assignment('assignment', 'Assignment', Color(0xFFD97706), Icons.task_alt_rounded),
  messMenu('mess_menu', 'Mess Menu', Color(0xFFC2590A), Icons.restaurant_menu_rounded),
  holiday('holiday', 'Holiday', Color(0xFF0D9488), Icons.beach_access_rounded),
  cancellation('cancellation', 'Cancellation', Color(0xFFB91C1C), Icons.cancel_rounded),
  personalReminder('personal_reminder', 'Personal Reminder', Color(0xFF2563EB), Icons.alarm_rounded),
  announcement('announcement', 'Announcement', Color(0xFF7C3AED), Icons.campaign_rounded),
  emergencyAlert('emergency_alert', 'Emergency Alert', Color(0xFFDC2626), Icons.warning_amber_rounded);

  const NotifCardType(this.id, this.label, this.color, this.icon);
  final String id;
  final String label;
  final Color color;
  final IconData icon;
}

class NotificationStudioPrefs {
  const NotificationStudioPrefs({
    this.styleMode = 'rich', // rich | standard (controlled by Super Admin!)
    this.themeId = 'premium_purple',
    this.accentHex = '#5942D4',
    this.soundProfile = 'default',
    this.vibrationPattern = 'default',
    this.quietHoursEnabled = true,
    this.quietStart = '22:30',
    this.quietEnd = '06:30',
    this.lockScreenPrivacy = 'public',
    this.autoRemoveCompleted = true,
    this.showCountdown = true,
    this.showProgressBar = true,
    this.showNextClass = true,
  });

  static const String _storageKey = 'daymark_notif_studio_prefs_v1';

  final String styleMode; // rich | standard
  final String themeId;
  final String accentHex;
  final String soundProfile; // default | chime | gentle | urgent | silent
  final String vibrationPattern; // default | short | double | pulse | off
  final bool quietHoursEnabled;
  final String quietStart; // HH:MM
  final String quietEnd; // HH:MM
  final String lockScreenPrivacy; // public | private
  final bool autoRemoveCompleted;
  final bool showCountdown;
  final bool showProgressBar;
  final bool showNextClass;

  NotifThemeId get theme => NotifThemeId.fromId(themeId);

  Color get accentColor {
    final clean = accentHex.replaceAll('#', '');
    final parsed = int.tryParse(clean.length == 6 ? 'FF$clean' : clean, radix: 16);
    return Color(parsed ?? 0xFF5942D4);
  }

  /// True when the given IST hour/minute falls inside configured quiet hours.
  bool isInQuietHours(DateTime nowIst) {
    if (!quietHoursEnabled) return false;
    int toMin(String hhmm) {
      final p = hhmm.split(':');
      if (p.length != 2) return 0;
      return (int.tryParse(p[0]) ?? 0) * 60 + (int.tryParse(p[1]) ?? 0);
    }

    final cur = nowIst.hour * 60 + nowIst.minute;
    final start = toMin(quietStart);
    final end = toMin(quietEnd);
    if (start == end) return false;
    if (start < end) {
      return cur >= start && cur < end;
    }
    // Overnight window (e.g. 22:30 -> 06:30)
    return cur >= start || cur < end;
  }

  NotificationStudioPrefs copyWith({
    String? styleMode,
    String? themeId,
    String? accentHex,
    String? soundProfile,
    String? vibrationPattern,
    bool? quietHoursEnabled,
    String? quietStart,
    String? quietEnd,
    String? lockScreenPrivacy,
    bool? autoRemoveCompleted,
    bool? showCountdown,
    bool? showProgressBar,
    bool? showNextClass,
  }) =>
      NotificationStudioPrefs(
        styleMode: styleMode ?? this.styleMode,
        themeId: themeId ?? this.themeId,
        accentHex: accentHex ?? this.accentHex,
        soundProfile: soundProfile ?? this.soundProfile,
        vibrationPattern: vibrationPattern ?? this.vibrationPattern,
        quietHoursEnabled: quietHoursEnabled ?? this.quietHoursEnabled,
        quietStart: quietStart ?? this.quietStart,
        quietEnd: quietEnd ?? this.quietEnd,
        lockScreenPrivacy: lockScreenPrivacy ?? this.lockScreenPrivacy,
        autoRemoveCompleted: autoRemoveCompleted ?? this.autoRemoveCompleted,
        showCountdown: showCountdown ?? this.showCountdown,
        showProgressBar: showProgressBar ?? this.showProgressBar,
        showNextClass: showNextClass ?? this.showNextClass,
      );

  Map<String, dynamic> toJson() => {
        'styleMode': styleMode,
        'themeId': themeId,
        'accentHex': accentHex,
        'soundProfile': soundProfile,
        'vibrationPattern': vibrationPattern,
        'quietHoursEnabled': quietHoursEnabled,
        'quietStart': quietStart,
        'quietEnd': quietEnd,
        'lockScreenPrivacy': lockScreenPrivacy,
        'autoRemoveCompleted': autoRemoveCompleted,
        'showCountdown': showCountdown,
        'showProgressBar': showProgressBar,
        'showNextClass': showNextClass,
      };

  factory NotificationStudioPrefs.fromJson(Map<String, dynamic> json) =>
      NotificationStudioPrefs(
        styleMode: json['styleMode'] as String? ?? json['notification_style'] as String? ?? 'rich',
        themeId: json['themeId'] as String? ?? json['default_theme'] as String? ?? 'premium_purple',
        accentHex: json['accentHex'] as String? ?? json['custom_accent_hex'] as String? ?? '#5942D4',
        soundProfile: json['soundProfile'] as String? ?? json['sound_profile'] as String? ?? 'default',
        vibrationPattern: json['vibrationPattern'] as String? ?? json['vibration_pattern'] as String? ?? 'default',
        quietHoursEnabled: json['quietHoursEnabled'] as bool? ?? json['quiet_hours_enabled'] as bool? ?? true,
        quietStart: json['quietStart'] as String? ?? json['quiet_start'] as String? ?? '22:30',
        quietEnd: json['quietEnd'] as String? ?? json['quiet_end'] as String? ?? '06:30',
        lockScreenPrivacy: json['lockScreenPrivacy'] as String? ?? json['lock_screen_privacy'] as String? ?? 'public',
        autoRemoveCompleted: json['autoRemoveCompleted'] as bool? ?? json['auto_remove_completed'] as bool? ?? true,
        showCountdown: json['showCountdown'] as bool? ?? true,
        showProgressBar: json['showProgressBar'] as bool? ?? true,
        showNextClass: json['showNextClass'] as bool? ?? true,
      );

  static Future<NotificationStudioPrefs> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_storageKey);
    if (raw == null || raw.isEmpty) return const NotificationStudioPrefs();
    try {
      return NotificationStudioPrefs.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return const NotificationStudioPrefs();
    }
  }

  Future<void> save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_storageKey, jsonEncode(toJson()));
  }
}

const List<String> kStudioAccentSwatches = [
  '#5942D4', // Daymark Indigo
  '#1C3D72', // Ocean Blue
  '#0B6E58', // Emerald Green
  '#D94F3D', // Coral Sunset
  '#C2590A', // Sunset Orange
  '#9F1D48', // Rose Copper
  '#2563EB', // Royal Blue
  '#0D9488', // Teal
];
