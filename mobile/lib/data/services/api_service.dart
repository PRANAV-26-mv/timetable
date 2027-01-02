import 'dart:convert';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../models/timetable_models.dart';

class ApiException implements Exception {
  ApiException(this.message, {this.statusCode, this.isServicePaused = false});
  final String message;
  final int? statusCode;
  final bool isServicePaused;

  @override
  String toString() => message;
}

/// REST API client for Smart Timetable AI.
/// The production backend URL is baked directly into the APK (never shown in the UI).
class ApiService {
  static const _kTokenKey = 'st_jwt_token';
  static const String baseUrlFixed = 'https://smart-timetable-ai.onrender.com';

  final _storage = const FlutterSecureStorage();
  final String _baseUrl = baseUrlFixed;
  String? _token;

  String get baseUrl => _baseUrl;
  bool get hasToken => _token != null && _token!.isNotEmpty;

  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    try {
      _token = await _storage.read(key: _kTokenKey);
    } catch (_) {
      _token = prefs.getString(_kTokenKey);
    }
    if ((_token == null || _token!.isEmpty)) {
      _token = prefs.getString(_kTokenKey);
    }
  }

  Future<void> setToken(String? token) async {
    _token = token;
    final prefs = await SharedPreferences.getInstance();
    if (token == null || token.isEmpty) {
      await prefs.remove(_kTokenKey);
      try {
        await _storage.delete(key: _kTokenKey);
      } catch (_) {}
    } else {
      await prefs.setString(_kTokenKey, token);
      try {
        await _storage.write(key: _kTokenKey, value: token);
      } catch (_) {}
    }
  }

  Map<String, String> _headers({bool json = true}) => {
        if (json) 'Content-Type': 'application/json',
        if (_token != null && _token!.isNotEmpty) 'Authorization': 'Bearer $_token',
      };

  dynamic _handleResponse(http.Response resp) {
    if (resp.statusCode == 204) return null;
    dynamic body;
    try {
      body = jsonDecode(resp.body);
    } catch (_) {
      body = resp.body;
    }
    if (resp.statusCode >= 200 && resp.statusCode < 300) {
      return body;
    }
    final detail = body is Map<String, dynamic> ? (body['detail'] ?? body['message']) : body;
    final msg = detail?.toString() ?? 'Server error (${resp.statusCode})';
    final pausedHeader = resp.headers['x-service-paused']?.toLowerCase() == 'true';
    final isPaused = resp.statusCode == 403 && (pausedHeader || msg.toLowerCase().contains('stopped by the super admin'));
    throw ApiException(
      msg,
      statusCode: resp.statusCode,
      isServicePaused: isPaused,
    );
  }

  Future<Map<String, dynamic>> health() async {
    final resp = await http.get(Uri.parse('$_baseUrl/api/health')).timeout(const Duration(seconds: 8));
    return _handleResponse(resp) as Map<String, dynamic>;
  }

  Future<UserProfile> login({required String email, required String password}) async {
    final resp = await http
        .post(
          Uri.parse('$_baseUrl/api/auth/login'),
          headers: _headers(),
          body: jsonEncode({'email': email.trim(), 'password': password}),
        )
        .timeout(const Duration(seconds: 15));
    final data = _handleResponse(resp) as Map<String, dynamic>;
    await setToken(data['access_token'] as String?);
    return UserProfile.fromJson(data['user'] as Map<String, dynamic>);
  }

  Future<UserProfile> register({
    required String name,
    required String email,
    required String password,
    String phoneNumber = '',
  }) async {
    final resp = await http
        .post(
          Uri.parse('$_baseUrl/api/auth/register'),
          headers: _headers(),
          body: jsonEncode({
            'name': name.trim(),
            'email': email.trim(),
            'password': password,
            'phone_number': phoneNumber.trim(),
          }),
        )
        .timeout(const Duration(seconds: 15));
    final data = _handleResponse(resp) as Map<String, dynamic>;
    await setToken(data['access_token'] as String?);
    return UserProfile.fromJson(data['user'] as Map<String, dynamic>);
  }

  Future<UserProfile> fetchMe() async {
    final resp = await http
        .get(Uri.parse('$_baseUrl/api/auth/me'), headers: _headers())
        .timeout(const Duration(seconds: 12));
    final data = _handleResponse(resp) as Map<String, dynamic>;
    return UserProfile.fromJson(data);
  }

  Future<Map<String, dynamic>> requestPasswordReset(String email) async {
    final resp = await http
        .post(
          Uri.parse('$_baseUrl/api/auth/forgot-password/request'),
          headers: _headers(),
          body: jsonEncode({'email': email.trim()}),
        )
        .timeout(const Duration(seconds: 15));
    return _handleResponse(resp) as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> confirmPasswordReset({
    required String email,
    required String code,
    required String newPassword,
  }) async {
    final resp = await http
        .post(
          Uri.parse('$_baseUrl/api/auth/forgot-password/reset'),
          headers: _headers(),
          body: jsonEncode({
            'email': email.trim(),
            'code': code.trim(),
            'new_password': newPassword,
          }),
        )
        .timeout(const Duration(seconds: 15));
    return _handleResponse(resp) as Map<String, dynamic>;
  }

  Future<DashboardData> fetchDashboard() async {
    final resp = await http
        .get(Uri.parse('$_baseUrl/api/timetable/dashboard'), headers: _headers())
        .timeout(const Duration(seconds: 15));
    final data = _handleResponse(resp) as Map<String, dynamic>;
    return DashboardData.fromJson(data);
  }

  Future<DaySchedule> fetchScheduleForDate(String yyyyMmDd) async {
    final resp = await http
        .get(Uri.parse('$_baseUrl/api/timetable/date?date=$yyyyMmDd'), headers: _headers())
        .timeout(const Duration(seconds: 12));
    final data = _handleResponse(resp) as Map<String, dynamic>;
    return DaySchedule.fromJson(data);
  }

  Future<MonthCalendarData> fetchMonthCalendar(int year, int month) async {
    final resp = await http
        .get(Uri.parse('$_baseUrl/api/timetable/month?year=$year&month=$month'), headers: _headers())
        .timeout(const Duration(seconds: 15));
    final data = _handleResponse(resp) as Map<String, dynamic>;
    return MonthCalendarData.fromJson(data);
  }

  // ── Custom Reminders (Extra Class / Daily / Specific Date) ──
  Future<List<CustomReminderItem>> fetchReminders() async {
    final resp = await http
        .get(Uri.parse('$_baseUrl/api/reminders'), headers: _headers())
        .timeout(const Duration(seconds: 15));
    final list = _handleResponse(resp) as List<dynamic>;
    return list.map((e) => CustomReminderItem.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<CustomReminderItem> createReminder(CustomReminderItem item) async {
    final resp = await http
        .post(
          Uri.parse('$_baseUrl/api/reminders'),
          headers: _headers(),
          body: jsonEncode(item.toCreateJson()),
        )
        .timeout(const Duration(seconds: 15));
    return CustomReminderItem.fromJson(_handleResponse(resp) as Map<String, dynamic>);
  }

  Future<CustomReminderItem> toggleReminder(int id, bool isActive) async {
    final resp = await http
        .patch(
          Uri.parse('$_baseUrl/api/reminders/$id'),
          headers: _headers(),
          body: jsonEncode({'is_active': isActive}),
        )
        .timeout(const Duration(seconds: 15));
    return CustomReminderItem.fromJson(_handleResponse(resp) as Map<String, dynamic>);
  }

  Future<void> deleteReminder(int id) async {
    final resp = await http
        .delete(Uri.parse('$_baseUrl/api/reminders/$id'), headers: _headers())
        .timeout(const Duration(seconds: 15));
    _handleResponse(resp);
  }

  // ── FCM Device Token & Broadcast Announcements ──
  Future<void> registerDeviceToken(String token) async {
    try {
      await http
          .post(
            Uri.parse('$_baseUrl/api/notifications/device-token'),
            headers: _headers(),
            body: jsonEncode({'token': token, 'platform': 'android'}),
          )
          .timeout(const Duration(seconds: 10));
    } catch (_) {}
  }

  Future<List<Map<String, dynamic>>> fetchAnnouncements() async {
    final resp = await http
        .get(Uri.parse('$_baseUrl/api/notifications/announcements'), headers: _headers())
        .timeout(const Duration(seconds: 12));
    final list = _handleResponse(resp) as List<dynamic>;
    return list.cast<Map<String, dynamic>>();
  }

  Future<void> adminDeleteAnnouncement(int id) async {
    final resp = await http
        .delete(Uri.parse('$_baseUrl/api/admin/announcements/$id'), headers: _headers())
        .timeout(const Duration(seconds: 12));
    _handleResponse(resp);
  }

  // ── Mess Menu (Breakfast / Lunch / Dinner) ──
  Future<Map<String, dynamic>> fetchMessMenuStatus() async {
    final resp = await http
        .get(Uri.parse('$_baseUrl/api/mess-menu/status'), headers: _headers())
        .timeout(const Duration(seconds: 12));
    return _handleResponse(resp) as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> fetchMessMenu({required String day, required String mealType}) async {
    final d = Uri.encodeQueryComponent(day);
    final m = Uri.encodeQueryComponent(mealType);
    final resp = await http
        .get(Uri.parse('$_baseUrl/api/mess-menu?day=$d&meal_type=$m'), headers: _headers())
        .timeout(const Duration(seconds: 12));
    return _handleResponse(resp) as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> adminToggleMessMenu(bool enabled) async {
    final resp = await http
        .post(
          Uri.parse('$_baseUrl/api/mess-menu/toggle'),
          headers: _headers(),
          body: jsonEncode({'enabled': enabled}),
        )
        .timeout(const Duration(seconds: 15));
    return _handleResponse(resp) as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> adminUploadMessMenu(File file) async {
    final req = http.MultipartRequest('POST', Uri.parse('$_baseUrl/api/mess-menu/upload'));
    req.headers.addAll(_headers(json: false));
    req.files.add(await http.MultipartFile.fromPath('file', file.path));
    final streamed = await req.send().timeout(const Duration(seconds: 60));
    final resp = await http.Response.fromStream(streamed);
    return _handleResponse(resp) as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> adminBroadcast({
    required String title,
    required String message,
    String targetScope = 'all',
    String targetEmails = '',
    bool sendPush = true,
    bool sendWhatsapp = true,
    bool sendSms = false,
  }) async {
    final resp = await http
        .post(
          Uri.parse('$_baseUrl/api/admin/broadcast'),
          headers: _headers(),
          body: jsonEncode({
            'title': title.trim(),
            'message': message.trim(),
            'target_scope': targetScope,
            'target_emails': targetEmails.trim(),
            'send_push': sendPush,
            'send_whatsapp': sendWhatsapp,
            'send_sms': sendSms,
          }),
        )
        .timeout(const Duration(seconds: 25));
    return _handleResponse(resp) as Map<String, dynamic>;
  }

  Future<ExtractionDraft> uploadPdfForExtraction(File file) async {
    final req = http.MultipartRequest('POST', Uri.parse('$_baseUrl/api/upload/extract'));
    req.headers.addAll(_headers(json: false));
    req.files.add(await http.MultipartFile.fromPath('file', file.path));
    final streamed = await req.send().timeout(const Duration(seconds: 60));
    final resp = await http.Response.fromStream(streamed);
    final data = _handleResponse(resp) as Map<String, dynamic>;
    return ExtractionDraft.fromJson(data);
  }

  Future<Map<String, dynamic>> confirmUpload({
    required String draftToken,
    required List<ClassSession> classes,
    bool replaceExisting = true,
    String notes = '',
  }) async {
    final resp = await http
        .post(
          Uri.parse('$_baseUrl/api/upload/confirm'),
          headers: _headers(),
          body: jsonEncode({
            'draft_token': draftToken,
            'replace_existing': replaceExisting,
            'notes': notes,
            'classes': classes.map((c) => c.toConfirmJson()).toList(),
          }),
        )
        .timeout(const Duration(seconds: 20));
    return _handleResponse(resp) as Map<String, dynamic>;
  }

  // ── Saved Timetable Versions (Upload History) ──
  Future<List<Map<String, dynamic>>> fetchTimetableVersions() async {
    final resp = await http
        .get(Uri.parse('$_baseUrl/api/timetable/versions'), headers: _headers())
        .timeout(const Duration(seconds: 15));
    final data = _handleResponse(resp) as List<dynamic>;
    return data.cast<Map<String, dynamic>>();
  }

  Future<Map<String, dynamic>> activateTimetableVersion(int timetableId) async {
    final resp = await http
        .post(
          Uri.parse('$_baseUrl/api/timetable/versions/$timetableId/activate'),
          headers: _headers(),
        )
        .timeout(const Duration(seconds: 15));
    return _handleResponse(resp) as Map<String, dynamic>;
  }

  Future<void> deleteTimetableVersion(int timetableId) async {
    final resp = await http
        .delete(
          Uri.parse('$_baseUrl/api/timetable/versions/$timetableId'),
          headers: _headers(),
        )
        .timeout(const Duration(seconds: 15));
    _handleResponse(resp);
  }

  Future<void> addClass(ClassSession cls) async {
    final resp = await http
        .post(
          Uri.parse('$_baseUrl/api/timetable/classes'),
          headers: _headers(),
          body: jsonEncode(cls.toConfirmJson()),
        )
        .timeout(const Duration(seconds: 15));
    _handleResponse(resp);
  }

  Future<void> updateClass(int classId, Map<String, dynamic> patch) async {
    final resp = await http
        .patch(
          Uri.parse('$_baseUrl/api/timetable/classes/$classId'),
          headers: _headers(),
          body: jsonEncode(patch),
        )
        .timeout(const Duration(seconds: 15));
    _handleResponse(resp);
  }

  Future<void> deleteClass(int classId) async {
    final resp = await http
        .delete(Uri.parse('$_baseUrl/api/timetable/classes/$classId'), headers: _headers())
        .timeout(const Duration(seconds: 15));
    _handleResponse(resp);
  }

  Future<NotificationSettingsModel> fetchSettings() async {
    final resp = await http
        .get(Uri.parse('$_baseUrl/api/settings/notifications'), headers: _headers())
        .timeout(const Duration(seconds: 12));
    final data = _handleResponse(resp) as Map<String, dynamic>;
    return NotificationSettingsModel.fromJson(data);
  }

  Future<NotificationSettingsModel> updateSettings(Map<String, dynamic> patch) async {
    final resp = await http
        .patch(
          Uri.parse('$_baseUrl/api/settings/notifications'),
          headers: _headers(),
          body: jsonEncode(patch),
        )
        .timeout(const Duration(seconds: 15));
    final data = _handleResponse(resp) as Map<String, dynamic>;
    return NotificationSettingsModel.fromJson(data);
  }

  Future<Map<String, dynamic>> sendPhoneOtp() async {
    final resp = await http
        .post(Uri.parse('$_baseUrl/api/settings/phone/send-otp'), headers: _headers())
        .timeout(const Duration(seconds: 15));
    return _handleResponse(resp) as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> verifyPhoneOtp(String code) async {
    final resp = await http
        .post(
          Uri.parse('$_baseUrl/api/settings/phone/verify-otp'),
          headers: _headers(),
          body: jsonEncode({'code': code}),
        )
        .timeout(const Duration(seconds: 15));
    return _handleResponse(resp) as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> sendTestNotification({required String channel}) async {
    final resp = await http
        .post(
          Uri.parse('$_baseUrl/api/notifications/test'),
          headers: _headers(),
          body: jsonEncode({'channel': channel, 'send_today_schedule': true}),
        )
        .timeout(const Duration(seconds: 20));
    return _handleResponse(resp) as Map<String, dynamic>;
  }

  Future<List<NotificationHistoryItem>> fetchHistory({String? channel, int limit = 100}) async {
    final query = channel != null && channel != 'all' ? '&channel=$channel' : '';
    final resp = await http
        .get(Uri.parse('$_baseUrl/api/notifications/history?limit=$limit$query'), headers: _headers())
        .timeout(const Duration(seconds: 15));
    final data = _handleResponse(resp) as List<dynamic>;
    return data.map((e) => NotificationHistoryItem.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<void> recordAndroidAck({
    required String notificationType,
    required String targetDate,
    required String message,
    String status = 'sent',
  }) async {
    try {
      await http
          .post(
            Uri.parse('$_baseUrl/api/notifications/android-ack'),
            headers: _headers(),
            body: jsonEncode({
              'notification_type': notificationType,
              'target_date': targetDate,
              'message': message,
              'status': status,
            }),
          )
          .timeout(const Duration(seconds: 8));
    } catch (_) {
      // Non-blocking telemetry
    }
  }

  // ── Super Admin APIs ────────────────────────────────────────
  Future<Map<String, dynamic>> fetchAdminOverview() async {
    final resp = await http
        .get(Uri.parse('$_baseUrl/api/admin/overview'), headers: _headers())
        .timeout(const Duration(seconds: 15));
    return _handleResponse(resp) as Map<String, dynamic>;
  }

  Future<List<Map<String, dynamic>>> fetchAdminUsers({String search = ''}) async {
    final q = Uri.encodeQueryComponent(search.trim());
    final resp = await http
        .get(Uri.parse('$_baseUrl/api/admin/users?search=$q'), headers: _headers())
        .timeout(const Duration(seconds: 15));
    final list = _handleResponse(resp) as List<dynamic>;
    return list.cast<Map<String, dynamic>>();
  }

  Future<Map<String, dynamic>> setGlobalServicePaused(bool paused) async {
    final resp = await http
        .post(
          Uri.parse('$_baseUrl/api/admin/service-control'),
          headers: _headers(),
          body: jsonEncode({'paused': paused}),
        )
        .timeout(const Duration(seconds: 15));
    return _handleResponse(resp) as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> setUserServicePaused(int userId, bool paused) async {
    final resp = await http
        .patch(
          Uri.parse('$_baseUrl/api/admin/users/$userId/service'),
          headers: _headers(),
          body: jsonEncode({'paused': paused}),
        )
        .timeout(const Duration(seconds: 15));
    return _handleResponse(resp) as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> setUserServiceByEmail(String email, bool paused) async {
    final resp = await http
        .post(
          Uri.parse('$_baseUrl/api/admin/users/service-by-email'),
          headers: _headers(),
          body: jsonEncode({'email': email.trim(), 'paused': paused}),
        )
        .timeout(const Duration(seconds: 15));
    return _handleResponse(resp) as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> adminApplyTimetableToUser(int userId, {int? sourceTimetableId}) async {
    final resp = await http
        .post(
          Uri.parse('$_baseUrl/api/admin/users/$userId/apply-timetable'),
          headers: _headers(),
          body: jsonEncode({
            'source_timetable_id': ?sourceTimetableId,
          }),
        )
        .timeout(const Duration(seconds: 20));
    return _handleResponse(resp) as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> adminApplyTimetableByEmail(String email, {int? sourceTimetableId}) async {
    final resp = await http
        .post(
          Uri.parse('$_baseUrl/api/admin/users/apply-timetable-by-email'),
          headers: _headers(),
          body: jsonEncode({
            'email': email.trim(),
            'source_timetable_id': ?sourceTimetableId,
          }),
        )
        .timeout(const Duration(seconds: 20));
    return _handleResponse(resp) as Map<String, dynamic>;
  }

  Future<void> adminResetUserPassword(int userId, String newPassword) async {
    final resp = await http
        .patch(
          Uri.parse('$_baseUrl/api/admin/users/$userId/reset-password'),
          headers: _headers(),
          body: jsonEncode({'new_password': newPassword}),
        )
        .timeout(const Duration(seconds: 15));
    _handleResponse(resp);
  }

  Future<List<Map<String, dynamic>>> fetchShareUsers({String search = ''}) async {
    final q = Uri.encodeQueryComponent(search.trim());
    final resp = await http
        .get(Uri.parse('$_baseUrl/api/admin/share-users?search=$q'), headers: _headers())
        .timeout(const Duration(seconds: 15));
    final list = _handleResponse(resp) as List<dynamic>;
    return list.cast<Map<String, dynamic>>();
  }

  Future<void> adminUpdateUserRole(int userId, bool makeAdmin) async {
    final resp = await http
        .patch(
          Uri.parse('$_baseUrl/api/admin/users/$userId/role'),
          headers: _headers(),
          body: jsonEncode({'is_admin': makeAdmin}),
        )
        .timeout(const Duration(seconds: 15));
    _handleResponse(resp);
  }

  Future<Map<String, dynamic>> adminSetUserTheme(int userId, String theme) async {
    final resp = await http
        .patch(
          Uri.parse('$_baseUrl/api/admin/users/$userId/theme'),
          headers: _headers(),
          body: jsonEncode({'theme': theme}),
        )
        .timeout(const Duration(seconds: 15));
    return _handleResponse(resp) as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> adminSetUserThemeByEmail(String email, String theme) async {
    final resp = await http
        .patch(
          Uri.parse('$_baseUrl/api/admin/users/theme-by-email'),
          headers: _headers(),
          body: jsonEncode({'email': email.trim(), 'theme': theme}),
        )
        .timeout(const Duration(seconds: 15));
    return _handleResponse(resp) as Map<String, dynamic>;
  }

  Future<void> adminDeleteUser(int userId) async {
    final resp = await http
        .delete(Uri.parse('$_baseUrl/api/admin/users/$userId'), headers: _headers())
        .timeout(const Duration(seconds: 15));
    _handleResponse(resp);
  }

  Future<List<Map<String, dynamic>>> fetchAdminTimetables() async {
    final resp = await http
        .get(Uri.parse('$_baseUrl/api/admin/timetables'), headers: _headers())
        .timeout(const Duration(seconds: 15));
    final list = _handleResponse(resp) as List<dynamic>;
    return list.cast<Map<String, dynamic>>();
  }

  Future<List<Map<String, dynamic>>> fetchAdminNotifications({
    String channel = 'all',
    String status = 'all',
  }) async {
    final resp = await http
        .get(
          Uri.parse('$_baseUrl/api/admin/notifications?channel=$channel&status=$status&limit=100'),
          headers: _headers(),
        )
        .timeout(const Duration(seconds: 15));
    final list = _handleResponse(resp) as List<dynamic>;
    return list.cast<Map<String, dynamic>>();
  }

  Future<Map<String, dynamic>> adminRunSchedulerNow() async {
    final resp = await http
        .post(Uri.parse('$_baseUrl/api/admin/run-scheduler-now'), headers: _headers())
        .timeout(const Duration(seconds: 25));
    return _handleResponse(resp) as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> fetchNotificationStudioPolicy() async {
    final resp = await http
        .get(Uri.parse('$_baseUrl/api/notifications/studio-policy'), headers: _headers())
        .timeout(const Duration(seconds: 15));
    return _handleResponse(resp) as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> adminUpdateStudioPolicy(Map<String, dynamic> payload) async {
    final resp = await http
        .put(
          Uri.parse('$_baseUrl/api/admin/notification-studio/policy'),
          headers: _headers(),
          body: jsonEncode(payload),
        )
        .timeout(const Duration(seconds: 15));
    return _handleResponse(resp) as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> adminFetchDeliveryReport() async {
    final resp = await http
        .get(Uri.parse('$_baseUrl/api/admin/notification-studio/report'), headers: _headers())
        .timeout(const Duration(seconds: 15));
    return _handleResponse(resp) as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> adminSendTypedNotification({
    required String notificationType,
    required String title,
    required String message,
    String targetScope = 'all',
    String targetEmails = '',
    bool sendPush = true,
    bool sendWhatsapp = false,
    bool sendSms = false,
  }) async {
    final resp = await http
        .post(
          Uri.parse('$_baseUrl/api/admin/notification-studio/send-typed'),
          headers: _headers(),
          body: jsonEncode({
            'notification_type': notificationType,
            'title': title,
            'message': message,
            'target_scope': targetScope,
            'target_emails': targetEmails,
            'send_push': sendPush,
            'send_whatsapp': sendWhatsapp,
            'send_sms': sendSms,
          }),
        )
        .timeout(const Duration(seconds: 30));
    return _handleResponse(resp) as Map<String, dynamic>;
  }

  // --- Festival Mode ---
  String resolveMediaUrl(String relativeOrFull) {
    final trimmed = relativeOrFull.trim();
    if (trimmed.isEmpty) return '';
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      return trimmed;
    }
    final base = _baseUrl.replaceAll(RegExp(r'/+$'), '');
    final path = trimmed.startsWith('/') ? trimmed : '/$trimmed';
    return '$base$path';
  }

  Future<Map<String, dynamic>> fetchActiveFestival() async {
    final resp = await http
        .get(Uri.parse('$_baseUrl/api/festivals/active'), headers: _headers())
        .timeout(const Duration(seconds: 15));
    return _handleResponse(resp) as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> claimFestivalGift(int festivalId) async {
    final resp = await http
        .post(Uri.parse('$_baseUrl/api/festivals/$festivalId/claim-gift'), headers: _headers())
        .timeout(const Duration(seconds: 15));
    return _handleResponse(resp) as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> adminListFestivals() async {
    final resp = await http
        .get(Uri.parse('$_baseUrl/api/festivals/admin/all'), headers: _headers())
        .timeout(const Duration(seconds: 15));
    return _handleResponse(resp) as Map<String, dynamic>;
  }

  Future<void> adminToggleFestivalMode(bool enabled) async {
    final resp = await http
        .put(
          Uri.parse('$_baseUrl/api/festivals/admin/mode'),
          headers: _headers(),
          body: jsonEncode({'enabled': enabled}),
        )
        .timeout(const Duration(seconds: 15));
    _handleResponse(resp);
  }

  Future<Map<String, dynamic>> adminSaveFestival(Map<String, dynamic> payload, {int? id}) async {
    final uri = Uri.parse(id == null ? '$_baseUrl/api/festivals/admin' : '$_baseUrl/api/festivals/admin/$id');
    final resp = id == null
        ? await http.post(uri, headers: _headers(), body: jsonEncode(payload)).timeout(const Duration(seconds: 20))
        : await http.put(uri, headers: _headers(), body: jsonEncode(payload)).timeout(const Duration(seconds: 20));
    return _handleResponse(resp) as Map<String, dynamic>;
  }

  Future<void> adminDeleteFestival(int id) async {
    final resp = await http
        .delete(Uri.parse('$_baseUrl/api/festivals/admin/$id'), headers: _headers())
        .timeout(const Duration(seconds: 15));
    _handleResponse(resp);
  }

  Future<Map<String, dynamic>> adminUploadFestivalBanner(int id, File file) async {
    final req = http.MultipartRequest('POST', Uri.parse('$_baseUrl/api/festivals/admin/$id/banner'));
    if (_token != null && _token!.isNotEmpty) {
      req.headers['Authorization'] = 'Bearer $_token';
    }
    req.files.add(await http.MultipartFile.fromPath('file', file.path));
    final streamed = await req.send().timeout(const Duration(seconds: 40));
    final resp = await http.Response.fromStream(streamed);
    return _handleResponse(resp) as Map<String, dynamic>;
  }

  // --- Grow With Time & Future Me Time Capsule ---
  Future<Map<String, dynamic>> fetchMyGarden() async {
    final resp = await http
        .get(Uri.parse('$_baseUrl/api/garden/me'), headers: _headers())
        .timeout(const Duration(seconds: 15));
    return _handleResponse(resp) as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> performGardenAction(String action, {String note = ''}) async {
    final resp = await http
        .post(
          Uri.parse('$_baseUrl/api/garden/action'),
          headers: _headers(),
          body: jsonEncode({'action': action, 'note': note}),
        )
        .timeout(const Duration(seconds: 15));
    return _handleResponse(resp) as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> customizeGarden({String? plantType, String? plantName, String? gardenStyle}) async {
    final body = <String, dynamic>{};
    if (plantType != null) body['plant_type'] = plantType;
    if (plantName != null) body['plant_name'] = plantName;
    if (gardenStyle != null) body['garden_style'] = gardenStyle;
    final resp = await http
        .put(
          Uri.parse('$_baseUrl/api/garden/customize'),
          headers: _headers(),
          body: jsonEncode(body),
        )
        .timeout(const Duration(seconds: 15));
    return _handleResponse(resp) as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> completeGardenChallenge(int id) async {
    final resp = await http
        .post(Uri.parse('$_baseUrl/api/garden/challenges/$id/complete'), headers: _headers())
        .timeout(const Duration(seconds: 15));
    return _handleResponse(resp) as Map<String, dynamic>;
  }

  Future<List<Map<String, dynamic>>> fetchTimeCapsules() async {
    final resp = await http
        .get(Uri.parse('$_baseUrl/api/garden/capsules'), headers: _headers())
        .timeout(const Duration(seconds: 15));
    final list = _handleResponse(resp) as List<dynamic>;
    return list.cast<Map<String, dynamic>>();
  }

  Future<Map<String, dynamic>> createTimeCapsule({
    required String title,
    required String message,
    required String unlockDate,
  }) async {
    final resp = await http
        .post(
          Uri.parse('$_baseUrl/api/garden/capsules'),
          headers: _headers(),
          body: jsonEncode({'title': title, 'message': message, 'unlock_date': unlockDate}),
        )
        .timeout(const Duration(seconds: 15));
    return _handleResponse(resp) as Map<String, dynamic>;
  }

  Future<void> deleteTimeCapsule(int id) async {
    final resp = await http
        .delete(Uri.parse('$_baseUrl/api/garden/capsules/$id'), headers: _headers())
        .timeout(const Duration(seconds: 15));
    _handleResponse(resp);
  }

  Future<Map<String, dynamic>> adminGetGrowRules() async {
    final resp = await http
        .get(Uri.parse('$_baseUrl/api/garden/admin/rules'), headers: _headers())
        .timeout(const Duration(seconds: 15));
    return _handleResponse(resp) as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> adminSaveGrowRules(Map<String, dynamic> rules) async {
    final resp = await http
        .put(Uri.parse('$_baseUrl/api/garden/admin/rules'), headers: _headers(), body: jsonEncode(rules))
        .timeout(const Duration(seconds: 15));
    return _handleResponse(resp) as Map<String, dynamic>;
  }

  Future<List<Map<String, dynamic>>> adminListChallenges() async {
    final resp = await http
        .get(Uri.parse('$_baseUrl/api/garden/admin/challenges'), headers: _headers())
        .timeout(const Duration(seconds: 15));
    return (_handleResponse(resp) as List<dynamic>).cast<Map<String, dynamic>>();
  }

  Future<void> adminCreateChallenge(Map<String, dynamic> payload) async {
    final resp = await http
        .post(Uri.parse('$_baseUrl/api/garden/admin/challenges'), headers: _headers(), body: jsonEncode(payload))
        .timeout(const Duration(seconds: 15));
    _handleResponse(resp);
  }

  Future<void> adminDeleteChallenge(int id) async {
    final resp = await http
        .delete(Uri.parse('$_baseUrl/api/garden/admin/challenges/$id'), headers: _headers())
        .timeout(const Duration(seconds: 15));
    _handleResponse(resp);
  }
}
