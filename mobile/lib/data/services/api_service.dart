import 'dart:convert';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../models/timetable_models.dart';

class ApiException implements Exception {
  ApiException(this.message, {this.statusCode});
  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

/// REST API client for the existing Smart Timetable AI FastAPI backend.
/// Persists backend URL reliably in SharedPreferences (plus SecureStorage mirror)
/// so it never resets across app restarts or Android Keystore quirks.
class ApiService {
  static const _kTokenKey = 'st_jwt_token';
  static const _kBaseUrlKey = 'st_backend_base_url';
  static const String defaultBaseUrl = 'http://10.0.2.2:8000'; // Android emulator -> host localhost:8000

  final _storage = const FlutterSecureStorage();
  String _baseUrl = defaultBaseUrl;
  String? _token;

  String get baseUrl => _baseUrl;
  bool get hasToken => _token != null && _token!.isNotEmpty;

  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    String? storedUrl = prefs.getString(_kBaseUrlKey);
    if (storedUrl == null || storedUrl.trim().isEmpty) {
      try {
        storedUrl = await _storage.read(key: _kBaseUrlKey);
      } catch (_) {}
      if (storedUrl != null && storedUrl.trim().isNotEmpty) {
        await prefs.setString(_kBaseUrlKey, _normalizeUrl(storedUrl));
      }
    }
    if (storedUrl != null && storedUrl.trim().isNotEmpty) {
      _baseUrl = _normalizeUrl(storedUrl);
    }

    try {
      _token = await _storage.read(key: _kTokenKey);
    } catch (_) {
      _token = prefs.getString(_kTokenKey);
    }
    if ((_token == null || _token!.isEmpty)) {
      _token = prefs.getString(_kTokenKey);
    }
  }

  String _normalizeUrl(String raw) {
    var clean = raw.trim();
    // Strip common accidentally pasted suffixes like /api/health or /docs
    for (final suffix in ['/api/health', '/docs', '/api']) {
      if (clean.toLowerCase().endsWith(suffix)) {
        clean = clean.substring(0, clean.length - suffix.length);
      }
    }
    while (clean.endsWith('/')) {
      clean = clean.substring(0, clean.length - 1);
    }
    if (!clean.startsWith('http://') && !clean.startsWith('https://')) {
      // Default public domains to https://, keep raw IPs/localhost as http://
      final isLocalOrIp = clean.startsWith('localhost') ||
          RegExp(r'^\d{1,3}\.\d{1,3}\.\d{1,3}\.\d{1,3}').hasMatch(clean);
      clean = '${isLocalOrIp ? 'http' : 'https'}://$clean';
    }
    return clean;
  }

  Future<void> setBaseUrl(String raw) async {
    final normalized = _normalizeUrl(raw);
    _baseUrl = normalized;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kBaseUrlKey, normalized);
    try {
      await _storage.write(key: _kBaseUrlKey, value: normalized);
    } catch (_) {
      // SharedPreferences already persisted the URL reliably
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
    throw ApiException(
      detail?.toString() ?? 'Server error (${resp.statusCode})',
      statusCode: resp.statusCode,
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
}
