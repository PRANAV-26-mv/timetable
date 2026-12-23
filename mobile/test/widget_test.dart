import 'package:flutter_test/flutter_test.dart';
import 'package:smart_timetable_app/data/models/timetable_models.dart';
import 'package:smart_timetable_app/ui/core/glass_widgets.dart';

void main() {
  test('formatTime12h formats 24h IST times cleanly', () {
    expect(formatTime12h('07:00'), '7:00 AM');
    expect(formatTime12h('08:45'), '8:45 AM');
    expect(formatTime12h('12:30'), '12:30 PM');
    expect(formatTime12h('13:40'), '1:40 PM');
    expect(formatTime12h('00:05'), '12:05 AM');
  });

  test('DashboardData parses nested API payload safely', () {
    final data = DashboardData.fromJson({
      'now_iso': '2026-12-23T07:00:00+05:30',
      'timezone': 'Asia/Kolkata',
      'today': {
        'date': '2026-12-23',
        'day_name': 'Wednesday',
        'effective_day': 'Wednesday',
        'is_holiday': false,
        'holiday_title': '',
        'is_special_working_day': false,
        'total_classes': 1,
        'free_periods': [],
        'classes': [
          {
            'id': 1,
            'day': 'Wednesday',
            'subject': 'Mathematics',
            'subject_code': 'MAT201',
            'start_time': '08:45',
            'end_time': '10:25',
            'start_display': '8:45 AM',
            'end_display': '10:25 AM',
            'classroom': 'Room 204',
            'faculty': 'Dr. Rao',
            'class_type': 'lecture',
            'is_free': false,
          }
        ],
      },
      'tomorrow': {
        'date': '2026-12-24',
        'day_name': 'Thursday',
        'effective_day': 'Thursday',
        'is_holiday': false,
        'holiday_title': '',
        'is_special_working_day': false,
        'total_classes': 0,
        'free_periods': [],
        'classes': [],
      },
      'weekly': {},
      'stats': {
        'total_classes_today': 1,
        'free_periods_today': 0,
        'total_subjects': 1,
        'weekly_classes': 1,
        'timetable_version': 2,
        'timetable_filename': 'sample.pdf',
      },
    });

    expect(data.timetableVersion, 2);
    expect(data.today.classes.length, 1);
    expect(data.today.classes.first.subject, 'Mathematics');
    expect(data.today.classes.first.classroom, 'Room 204');
  });

  test('NotificationSettingsModel parses SMS & delivery mode fields', () {
    final model = NotificationSettingsModel.fromJson({
      'phone_number': '+919876543210',
      'phone_verified': true,
      'whatsapp_consent': true,
      'timezone': 'Asia/Kolkata',
      'notification_time': '07:00',
      'whatsapp_enabled': true,
      'sms_enabled': true,
      'sms_fallback_enabled': true,
      'android_notifications_enabled': true,
      'delivery_mode': 'both',
      'first_class_reminder_enabled': true,
      'per_class_reminder_enabled': true,
      'per_class_reminder_minutes': 15,
      'change_alert_enabled': true,
      'tomorrow_preview_enabled': false,
      'tomorrow_preview_time': '21:00',
      'test_mode': true,
      'sms_test_mode': true,
      'sms_configured': false,
      'env_configured': false,
    });

    expect(model.phoneVerified, isTrue);
    expect(model.deliveryMode, 'both');
    expect(model.smsFallbackEnabled, isTrue);
    expect(model.perClassReminderMinutes, 15);
  });
}
