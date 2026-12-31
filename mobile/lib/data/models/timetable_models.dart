class UserProfile {
  const UserProfile({
    required this.id,
    required this.name,
    required this.email,
    required this.phoneNumber,
    required this.phoneVerified,
    required this.timezone,
    required this.whatsappConsent,
    this.isSuperAdmin = false,
    this.isAdmin = false,
    this.servicePaused = false,
    this.assignedTheme = 'auto',
    this.globalServicePaused = false,
    this.messMenuEnabled = false,
  });

  final int id;
  final String name;
  final String email;
  final String phoneNumber;
  final bool phoneVerified;
  final String timezone;
  final bool whatsappConsent;
  final bool isSuperAdmin;
  final bool isAdmin;
  final bool servicePaused;
  final String assignedTheme;
  final bool globalServicePaused;
  final bool messMenuEnabled;

  bool get isServiceStopped => servicePaused || globalServicePaused;
  bool get canShareTimetable => isSuperAdmin || isAdmin;

  factory UserProfile.fromJson(Map<String, dynamic> json) => UserProfile(
        id: (json['id'] as num?)?.toInt() ?? 0,
        name: json['name'] as String? ?? 'Student',
        email: json['email'] as String? ?? '',
        phoneNumber: json['phone_number'] as String? ?? '',
        phoneVerified: json['phone_verified'] as bool? ?? false,
        timezone: json['timezone'] as String? ?? 'Asia/Kolkata',
        whatsappConsent: json['whatsapp_consent'] as bool? ?? false,
        isSuperAdmin: json['is_super_admin'] as bool? ?? false,
        isAdmin: json['is_admin'] as bool? ?? false,
        servicePaused: json['service_paused'] as bool? ?? false,
        assignedTheme: json['assigned_theme'] as String? ?? 'auto',
        globalServicePaused: json['global_service_paused'] as bool? ?? false,
        messMenuEnabled: json['mess_menu_enabled'] as bool? ?? false,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'email': email,
        'phone_number': phoneNumber,
        'phone_verified': phoneVerified,
        'timezone': timezone,
        'whatsapp_consent': whatsappConsent,
        'is_super_admin': isSuperAdmin,
        'is_admin': isAdmin,
        'service_paused': servicePaused,
        'assigned_theme': assignedTheme,
        'global_service_paused': globalServicePaused,
        'mess_menu_enabled': messMenuEnabled,
      };
}

class ClassSession {
  const ClassSession({
    required this.id,
    required this.day,
    required this.subject,
    required this.subjectCode,
    required this.startTime,
    required this.endTime,
    required this.startDisplay,
    required this.endDisplay,
    required this.classroom,
    required this.faculty,
    required this.classType,
    required this.isFree,
    this.status = 'scheduled',
    this.note = '',
    this.needsReview = false,
    this.reviewReason = '',
  });

  final int id;
  final String day;
  final String subject;
  final String subjectCode;
  final String startTime; // 24h HH:MM
  final String endTime; // 24h HH:MM
  final String startDisplay;
  final String endDisplay;
  final String classroom;
  final String faculty;
  final String classType;
  final bool isFree;
  final String status;
  final String note;
  final bool needsReview;
  final String reviewReason;

  factory ClassSession.fromJson(Map<String, dynamic> json) => ClassSession(
        id: (json['id'] as num?)?.toInt() ?? 0,
        day: json['day'] as String? ?? 'Monday',
        subject: json['subject'] as String? ?? '',
        subjectCode: json['subject_code'] as String? ?? '',
        startTime: json['start_time'] as String? ?? '',
        endTime: json['end_time'] as String? ?? '',
        startDisplay: json['start_display'] as String? ?? (json['start_time'] as String? ?? ''),
        endDisplay: json['end_display'] as String? ?? (json['end_time'] as String? ?? ''),
        classroom: json['classroom'] as String? ?? '',
        faculty: json['faculty'] as String? ?? '',
        classType: json['class_type'] as String? ?? 'lecture',
        isFree: json['is_free'] as bool? ?? false,
        status: json['status'] as String? ?? 'scheduled',
        note: json['note'] as String? ?? '',
        needsReview: json['needs_review'] as bool? ?? false,
        reviewReason: json['review_reason'] as String? ?? '',
      );

  Map<String, dynamic> toConfirmJson() => {
        'day': day,
        'subject': subject.trim(),
        'subject_code': subjectCode.trim(),
        'start_time': startTime,
        'end_time': endTime,
        'classroom': classroom.trim(),
        'faculty': faculty.trim(),
        'class_type': classType.isEmpty ? 'lecture' : classType,
        'is_free': isFree || classType == 'free' || classType == 'break',
      };

  ClassSession copyWith({
    String? day,
    String? subject,
    String? subjectCode,
    String? startTime,
    String? endTime,
    String? classroom,
    String? faculty,
    String? classType,
    bool? isFree,
    bool? needsReview,
  }) =>
      ClassSession(
        id: id,
        day: day ?? this.day,
        subject: subject ?? this.subject,
        subjectCode: subjectCode ?? this.subjectCode,
        startTime: startTime ?? this.startTime,
        endTime: endTime ?? this.endTime,
        startDisplay: startDisplay,
        endDisplay: endDisplay,
        classroom: classroom ?? this.classroom,
        faculty: faculty ?? this.faculty,
        classType: classType ?? this.classType,
        isFree: isFree ?? this.isFree,
        status: status,
        note: note,
        needsReview: needsReview ?? this.needsReview,
        reviewReason: reviewReason,
      );
}

class FreePeriodSlot {
  const FreePeriodSlot({
    required this.startDisplay,
    required this.endDisplay,
    required this.label,
    required this.durationMinutes,
  });

  final String startDisplay;
  final String endDisplay;
  final String label;
  final int durationMinutes;

  factory FreePeriodSlot.fromJson(Map<String, dynamic> json) => FreePeriodSlot(
        startDisplay: json['start_display'] as String? ?? (json['start_time'] as String? ?? ''),
        endDisplay: json['end_display'] as String? ?? (json['end_time'] as String? ?? ''),
        label: json['label'] as String? ?? 'Free Period',
        durationMinutes: (json['duration_minutes'] as num?)?.toInt() ?? 0,
      );
}

class DaySchedule {
  const DaySchedule({
    required this.date,
    required this.dayName,
    required this.effectiveDay,
    required this.isHoliday,
    required this.holidayTitle,
    required this.isSpecialWorkingDay,
    required this.classes,
    required this.freePeriods,
    required this.totalClasses,
  });

  final String date;
  final String dayName;
  final String effectiveDay;
  final bool isHoliday;
  final String holidayTitle;
  final bool isSpecialWorkingDay;
  final List<ClassSession> classes;
  final List<FreePeriodSlot> freePeriods;
  final int totalClasses;

  factory DaySchedule.fromJson(Map<String, dynamic> json) => DaySchedule(
        date: json['date'] as String? ?? '',
        dayName: json['day_name'] as String? ?? '',
        effectiveDay: json['effective_day'] as String? ?? '',
        isHoliday: json['is_holiday'] as bool? ?? false,
        holidayTitle: json['holiday_title'] as String? ?? '',
        isSpecialWorkingDay: json['is_special_working_day'] as bool? ?? false,
        classes: (json['classes'] as List<dynamic>? ?? [])
            .map((e) => ClassSession.fromJson(e as Map<String, dynamic>))
            .toList(),
        freePeriods: (json['free_periods'] as List<dynamic>? ?? [])
            .map((e) => FreePeriodSlot.fromJson(e as Map<String, dynamic>))
            .toList(),
        totalClasses: (json['total_classes'] as num?)?.toInt() ?? 0,
      );
}

class DashboardData {
  const DashboardData({
    required this.nowIso,
    required this.timezone,
    required this.today,
    required this.tomorrow,
    required this.nextClass,
    required this.weekly,
    required this.totalClassesToday,
    required this.freePeriodsToday,
    required this.totalSubjects,
    required this.weeklyClasses,
    required this.timetableVersion,
    required this.timetableFilename,
    required this.rawJson,
  });

  final String nowIso;
  final String timezone;
  final DaySchedule today;
  final DaySchedule tomorrow;
  final ClassSession? nextClass;
  final Map<String, List<ClassSession>> weekly;
  final int totalClassesToday;
  final int freePeriodsToday;
  final int totalSubjects;
  final int weeklyClasses;
  final int timetableVersion;
  final String timetableFilename;
  final Map<String, dynamic> rawJson;

  factory DashboardData.fromJson(Map<String, dynamic> json) {
    final stats = json['stats'] as Map<String, dynamic>? ?? {};
    final weeklyRaw = json['weekly'] as Map<String, dynamic>? ?? {};
    final weeklyMap = <String, List<ClassSession>>{};
    weeklyRaw.forEach((day, list) {
      weeklyMap[day] = (list as List<dynamic>? ?? [])
          .map((e) => ClassSession.fromJson(e as Map<String, dynamic>))
          .toList();
    });

    final nextRaw = json['next_class'] as Map<String, dynamic>?;
    return DashboardData(
      nowIso: json['now_iso'] as String? ?? '',
      timezone: json['timezone'] as String? ?? 'Asia/Kolkata',
      today: DaySchedule.fromJson(json['today'] as Map<String, dynamic>? ?? {}),
      tomorrow: DaySchedule.fromJson(json['tomorrow'] as Map<String, dynamic>? ?? {}),
      nextClass: nextRaw != null ? ClassSession.fromJson(nextRaw) : null,
      weekly: weeklyMap,
      totalClassesToday: (stats['total_classes_today'] as num?)?.toInt() ?? 0,
      freePeriodsToday: (stats['free_periods_today'] as num?)?.toInt() ?? 0,
      totalSubjects: (stats['total_subjects'] as num?)?.toInt() ?? 0,
      weeklyClasses: (stats['weekly_classes'] as num?)?.toInt() ?? 0,
      timetableVersion: (stats['timetable_version'] as num?)?.toInt() ?? 0,
      timetableFilename: stats['timetable_filename'] as String? ?? '',
      rawJson: json,
    );
  }
}

class ExtractionDraft {
  const ExtractionDraft({
    required this.draftToken,
    required this.filename,
    required this.extractionMethod,
    required this.layoutDetected,
    required this.ocrUsed,
    required this.pagesProcessed,
    required this.classes,
    required this.warnings,
    required this.errors,
  });

  final String draftToken;
  final String filename;
  final String extractionMethod;
  final String layoutDetected;
  final bool ocrUsed;
  final int pagesProcessed;
  final List<ClassSession> classes;
  final List<String> warnings;
  final List<String> errors;

  factory ExtractionDraft.fromJson(Map<String, dynamic> json) => ExtractionDraft(
        draftToken: json['draft_token'] as String? ?? '',
        filename: json['filename'] as String? ?? 'timetable.pdf',
        extractionMethod: json['extraction_method'] as String? ?? '',
        layoutDetected: json['layout_detected'] as String? ?? 'unknown',
        ocrUsed: json['ocr_used'] as bool? ?? false,
        pagesProcessed: (json['pages_processed'] as num?)?.toInt() ?? 1,
        classes: (json['classes'] as List<dynamic>? ?? [])
            .map((e) => ClassSession.fromJson(e as Map<String, dynamic>))
            .toList(),
        warnings: (json['warnings'] as List<dynamic>? ?? []).map((e) => e.toString()).toList(),
        errors: (json['errors'] as List<dynamic>? ?? []).map((e) => e.toString()).toList(),
      );
}

class NotificationSettingsModel {
  const NotificationSettingsModel({
    required this.phoneNumber,
    required this.phoneVerified,
    required this.whatsappConsent,
    required this.timezone,
    required this.notificationTime,
    required this.whatsappEnabled,
    required this.smsEnabled,
    required this.smsFallbackEnabled,
    required this.androidNotificationsEnabled,
    required this.deliveryMode,
    required this.firstClassReminderEnabled,
    required this.perClassReminderEnabled,
    required this.perClassReminderMinutes,
    required this.changeAlertEnabled,
    required this.tomorrowPreviewEnabled,
    required this.tomorrowPreviewTime,
    required this.whatsappTestMode,
    required this.smsTestMode,
    required this.smsConfigured,
    required this.envConfigured,
  });

  final String phoneNumber;
  final bool phoneVerified;
  final bool whatsappConsent;
  final String timezone;
  final String notificationTime;
  final bool whatsappEnabled;
  final bool smsEnabled;
  final bool smsFallbackEnabled;
  final bool androidNotificationsEnabled;
  final String deliveryMode; // whatsapp_only | sms_only | both
  final bool firstClassReminderEnabled;
  final bool perClassReminderEnabled;
  final int perClassReminderMinutes;
  final bool changeAlertEnabled;
  final bool tomorrowPreviewEnabled;
  final String tomorrowPreviewTime;
  final bool whatsappTestMode;
  final bool smsTestMode;
  final bool smsConfigured;
  final bool envConfigured;

  factory NotificationSettingsModel.fromJson(Map<String, dynamic> json) =>
      NotificationSettingsModel(
        phoneNumber: json['phone_number'] as String? ?? '',
        phoneVerified: json['phone_verified'] as bool? ?? false,
        whatsappConsent: json['whatsapp_consent'] as bool? ?? false,
        timezone: json['timezone'] as String? ?? 'Asia/Kolkata',
        notificationTime: json['notification_time'] as String? ?? '07:00',
        whatsappEnabled: json['whatsapp_enabled'] as bool? ?? false,
        smsEnabled: json['sms_enabled'] as bool? ?? false,
        smsFallbackEnabled: json['sms_fallback_enabled'] as bool? ?? true,
        androidNotificationsEnabled: json['android_notifications_enabled'] as bool? ?? true,
        deliveryMode: json['delivery_mode'] as String? ?? 'whatsapp_only',
        firstClassReminderEnabled: json['first_class_reminder_enabled'] as bool? ?? false,
        perClassReminderEnabled: json['per_class_reminder_enabled'] as bool? ?? false,
        perClassReminderMinutes: (json['per_class_reminder_minutes'] as num?)?.toInt() ?? 10,
        changeAlertEnabled: json['change_alert_enabled'] as bool? ?? true,
        tomorrowPreviewEnabled: json['tomorrow_preview_enabled'] as bool? ?? false,
        tomorrowPreviewTime: json['tomorrow_preview_time'] as String? ?? '21:00',
        whatsappTestMode: json['test_mode'] as bool? ?? true,
        smsTestMode: json['sms_test_mode'] as bool? ?? true,
        smsConfigured: json['sms_configured'] as bool? ?? false,
        envConfigured: json['env_configured'] as bool? ?? false,
      );

  Map<String, dynamic> toJson() => {
        'phone_number': phoneNumber,
        'phone_verified': phoneVerified,
        'whatsapp_consent': whatsappConsent,
        'timezone': timezone,
        'notification_time': notificationTime,
        'whatsapp_enabled': whatsappEnabled,
        'sms_enabled': smsEnabled,
        'sms_fallback_enabled': smsFallbackEnabled,
        'android_notifications_enabled': androidNotificationsEnabled,
        'delivery_mode': deliveryMode,
        'first_class_reminder_enabled': firstClassReminderEnabled,
        'per_class_reminder_enabled': perClassReminderEnabled,
        'per_class_reminder_minutes': perClassReminderMinutes,
        'change_alert_enabled': changeAlertEnabled,
        'tomorrow_preview_enabled': tomorrowPreviewEnabled,
        'tomorrow_preview_time': tomorrowPreviewTime,
        'test_mode': whatsappTestMode,
        'sms_test_mode': smsTestMode,
        'sms_configured': smsConfigured,
        'env_configured': envConfigured,
      };
}

class NotificationHistoryItem {
  const NotificationHistoryItem({
    required this.id,
    required this.notificationType,
    required this.channel,
    required this.targetDate,
    required this.message,
    required this.sentAt,
    required this.status,
    required this.errorMessage,
    required this.metaMessageId,
  });

  final int id;
  final String notificationType;
  final String channel;
  final String targetDate;
  final String message;
  final String sentAt;
  final String status;
  final String errorMessage;
  final String metaMessageId;

  factory NotificationHistoryItem.fromJson(Map<String, dynamic> json) =>
      NotificationHistoryItem(
        id: (json['id'] as num?)?.toInt() ?? 0,
        notificationType: json['notification_type'] as String? ?? 'daily',
        channel: json['channel'] as String? ?? 'whatsapp',
        targetDate: json['target_date'] as String? ?? '',
        message: json['message'] as String? ?? '',
        sentAt: json['sent_at'] as String? ?? '',
        status: json['status'] as String? ?? '',
        errorMessage: json['error_message'] as String? ?? '',
        metaMessageId: json['meta_message_id'] as String? ?? '',
      );
}

class MonthDaySummary {
  const MonthDaySummary({
    required this.date,
    required this.day,
    required this.dayName,
    required this.effectiveDay,
    required this.totalClasses,
    required this.isHoliday,
    required this.holidayTitle,
    required this.isSpecialWorkingDay,
    required this.hasOverrides,
  });

  final String date;
  final int day;
  final String dayName;
  final String effectiveDay;
  final int totalClasses;
  final bool isHoliday;
  final String holidayTitle;
  final bool isSpecialWorkingDay;
  final bool hasOverrides;

  factory MonthDaySummary.fromJson(Map<String, dynamic> json) => MonthDaySummary(
        date: json['date'] as String? ?? '',
        day: (json['day'] as num?)?.toInt() ?? 1,
        dayName: json['day_name'] as String? ?? '',
        effectiveDay: json['effective_day'] as String? ?? '',
        totalClasses: (json['total_classes'] as num?)?.toInt() ?? 0,
        isHoliday: json['is_holiday'] as bool? ?? false,
        holidayTitle: json['holiday_title'] as String? ?? '',
        isSpecialWorkingDay: json['is_special_working_day'] as bool? ?? false,
        hasOverrides: json['has_overrides'] as bool? ?? false,
      );
}

class MonthCalendarData {
  const MonthCalendarData({
    required this.year,
    required this.month,
    required this.monthName,
    required this.firstWeekday,
    required this.daysInMonth,
    required this.todayIso,
    required this.hasDatedTimetable,
    required this.days,
  });

  final int year;
  final int month;
  final String monthName;
  final int firstWeekday; // 0=Sun..6=Sat
  final int daysInMonth;
  final String todayIso;
  final bool hasDatedTimetable;
  final List<MonthDaySummary> days;

  factory MonthCalendarData.fromJson(Map<String, dynamic> json) => MonthCalendarData(
        year: (json['year'] as num?)?.toInt() ?? 2026,
        month: (json['month'] as num?)?.toInt() ?? 1,
        monthName: json['month_name'] as String? ?? '',
        firstWeekday: (json['first_weekday'] as num?)?.toInt() ?? 0,
        daysInMonth: (json['days_in_month'] as num?)?.toInt() ?? 30,
        todayIso: json['today_iso'] as String? ?? '',
        hasDatedTimetable: json['has_dated_timetable'] as bool? ?? false,
        days: (json['days'] as List<dynamic>? ?? [])
            .map((e) => MonthDaySummary.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}

class CustomReminderItem {
  const CustomReminderItem({
    required this.id,
    required this.title,
    required this.category,
    required this.note,
    required this.repeatMode,
    required this.reminderDate,
    required this.weekdays,
    required this.reminderTime,
    required this.leadMinutes,
    required this.isActive,
  });

  final int id;
  final String title;
  final String category; // extra_class | exam | assignment | meeting | general
  final String note;
  final String repeatMode; // once | daily | weekly
  final String reminderDate; // YYYY-MM-DD
  final String weekdays; // CSV Monday,Wednesday
  final String reminderTime; // HH:MM
  final int leadMinutes;
  final bool isActive;

  factory CustomReminderItem.fromJson(Map<String, dynamic> json) => CustomReminderItem(
        id: (json['id'] as num?)?.toInt() ?? 0,
        title: json['title'] as String? ?? '',
        category: json['category'] as String? ?? 'extra_class',
        note: json['note'] as String? ?? '',
        repeatMode: json['repeat_mode'] as String? ?? 'once',
        reminderDate: json['reminder_date'] as String? ?? '',
        weekdays: json['weekdays'] as String? ?? '',
        reminderTime: json['reminder_time'] as String? ?? '09:00',
        leadMinutes: (json['lead_minutes'] as num?)?.toInt() ?? 0,
        isActive: json['is_active'] as bool? ?? true,
      );

  Map<String, dynamic> toCreateJson() => {
        'title': title.trim(),
        'category': category,
        'note': note.trim(),
        'repeat_mode': repeatMode,
        'reminder_date': repeatMode == 'once' ? reminderDate : '',
        'weekdays': repeatMode == 'weekly' ? weekdays : '',
        'reminder_time': reminderTime,
        'lead_minutes': leadMinutes,
        'is_active': isActive,
      };

  String get scheduleLabel {
    if (repeatMode == 'daily') return 'Daily';
    if (repeatMode == 'weekly') {
      return weekdays.split(',').where((e) => e.trim().isNotEmpty).map((e) => e.trim().substring(0, 3)).join(', ');
    }
    return reminderDate;
  }
}
