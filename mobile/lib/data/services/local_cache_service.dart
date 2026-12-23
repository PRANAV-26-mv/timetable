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
  }
}
