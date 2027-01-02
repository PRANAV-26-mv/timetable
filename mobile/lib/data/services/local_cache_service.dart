import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/timetable_models.dart';

/// Persists timetable snapshots, settings, and scheduling metadata locally so
/// offline viewing and exact Android alarm rescheduling work reliably without internet.
class LocalCacheService {
  static const _kDashboard = 'cached_dashboard_json';
  static const _kSettings = 'cached_settings_json';
  static const _kUser = 'cached_user_json';
  static const _kLastSync = 'last_sync_iso';
  static const _kScheduleHash = 'last_schedule_hash';
  static const _kNeedsReschedule = 'needs_alarm_reschedule';
  static const _kPendingSettingsSync = 'pending_settings_sync';
  static const _kLocalDailyTime = 'local_daily_notification_time';
  static const _kHasCompletedUpload = 'has_completed_timetable_upload';

  Future<void> setHasCompletedUpload(bool uploaded) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kHasCompletedUpload, uploaded);
  }

  Future<bool> hasCompletedUpload() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_kHasCompletedUpload) ?? false;
  }

  Future<void> setLocalDailyTime(String hhmm) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kLocalDailyTime, hhmm);
  }

  Future<String?> getLocalDailyTime() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_kLocalDailyTime);
  }

  Future<void> setPendingSettingsSync(bool pending) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kPendingSettingsSync, pending);
  }

  Future<bool> hasPendingSettingsSync() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_kPendingSettingsSync) ?? false;
  }

  Future<void> saveDashboard(Map<String, dynamic> rawJson) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kDashboard, jsonEncode(rawJson));
    await prefs.setString(_kLastSync, DateTime.now().toIso8601String());
  }

  Future<DashboardData?> loadDashboard() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_kDashboard);
    if (raw == null || raw.isEmpty) return null;
    try {
      return DashboardData.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  Future<void> saveSettings(NotificationSettingsModel settings) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kSettings, jsonEncode(settings.toJson()));
  }

  Future<NotificationSettingsModel?> loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_kSettings);
    if (raw == null || raw.isEmpty) return null;
    try {
      return NotificationSettingsModel.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  Future<void> saveUser(UserProfile user) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kUser, jsonEncode(user.toJson()));
  }

  Future<UserProfile?> loadUser() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_kUser);
    if (raw == null || raw.isEmpty) return null;
    try {
      return UserProfile.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  Future<String?> getLastSync() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_kLastSync);
  }

  Future<String?> getLastScheduleHash() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_kScheduleHash);
  }

  Future<void> setLastScheduleHash(String hash) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kScheduleHash, hash);
  }

  Future<bool> consumeNeedsReschedule() async {
    final prefs = await SharedPreferences.getInstance();
    final flag = prefs.getBool(_kNeedsReschedule) ?? false;
    if (flag) await prefs.setBool(_kNeedsReschedule, false);
    return flag;
  }

  Future<void> clearAll() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kDashboard);
    await prefs.remove(_kSettings);
    await prefs.remove(_kUser);
    await prefs.remove(_kLastSync);
    await prefs.remove(_kScheduleHash);
    await prefs.remove(_kPendingSettingsSync);
    await prefs.remove(_kLocalDailyTime);
    await prefs.remove(_kHasCompletedUpload);
  }
}
