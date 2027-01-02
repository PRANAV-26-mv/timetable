import 'dart:io';

import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';

/// Bridges native Android alarm & battery restriction APIs via MethodChannel.
class AndroidSystemService {
  static const _channel = MethodChannel('com.smarttimetable/android_system');

  Future<bool> isNotificationPermissionGranted() async {
    if (!Platform.isAndroid) return true;
    final status = await Permission.notification.status;
    return status.isGranted;
  }

  Future<bool> requestNotificationPermission() async {
    if (!Platform.isAndroid) return true;
    final status = await Permission.notification.request();
    return status.isGranted;
  }

  Future<bool> canScheduleExactAlarms() async {
    if (!Platform.isAndroid) return true;
    try {
      return await _channel.invokeMethod<bool>('canScheduleExactAlarms') ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<void> openExactAlarmSettings() async {
    if (!Platform.isAndroid) return;
    try {
      await _channel.invokeMethod('openExactAlarmSettings');
    } catch (_) {}
  }

  Future<bool> isIgnoringBatteryOptimizations() async {
    if (!Platform.isAndroid) return true;
    try {
      return await _channel.invokeMethod<bool>('isIgnoringBatteryOptimizations') ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<void> requestIgnoreBatteryOptimizations() async {
    if (!Platform.isAndroid) return;
    try {
      await _channel.invokeMethod('requestIgnoreBatteryOptimizations');
    } catch (_) {}
  }

  Future<void> openAppNotificationSettings() async {
    if (!Platform.isAndroid) return;
    try {
      await _channel.invokeMethod('openAppNotificationSettings');
    } catch (_) {}
  }

  Future<bool> showRichNotification({
    required int id,
    required String title,
    required String timingRoom,
    String faculty = '',
    String countdown = '',
    int progress = -1,
    String nextClass = '',
    String notifType = 'upcoming_class',
    String theme = 'premium_purple',
    String accentHex = '#5942D4',
    String soundProfile = 'default',
    String vibrationPattern = 'default',
    String privacy = 'public',
    int autoTimeoutMs = 0,
    String itemKey = '',
  }) async {
    if (!Platform.isAndroid) return false;
    try {
      return await _channel.invokeMethod<bool>('showRichNotification', {
            'id': id,
            'title': title,
            'timingRoom': timingRoom,
            'faculty': faculty,
            'countdown': countdown,
            'progress': progress,
            'nextClass': nextClass,
            'notifType': notifType,
            'theme': theme,
            'accentHex': accentHex,
            'soundProfile': soundProfile,
            'vibrationPattern': vibrationPattern,
            'privacy': privacy,
            'autoTimeoutMs': autoTimeoutMs,
            'itemKey': itemKey,
          }) ??
          false;
    } catch (_) {
      return false;
    }
  }

  Future<void> cancelRichNotification(int id) async {
    if (!Platform.isAndroid) return;
    try {
      await _channel.invokeMethod('cancelRichNotification', {'id': id});
    } catch (_) {}
  }

  Future<List<String>> consumeCompletedActionIds() async {
    if (!Platform.isAndroid) return const [];
    try {
      final res = await _channel.invokeMethod<List<dynamic>>('consumeCompletedActionIds');
      return res?.map((e) => e.toString()).toList() ?? const [];
    } catch (_) {
      return const [];
    }
  }

  Future<bool> scheduleRichAlarm({
    required int id,
    required int triggerAtMs,
    String repeatMode = 'once',
    required String title,
    required String timingRoom,
    String faculty = '',
    String countdown = '',
    int progress = -1,
    String nextClass = '',
    String notifType = 'upcoming_class',
    String theme = 'premium_purple',
    String accentHex = '#5942D4',
    String soundProfile = 'default',
    String vibrationPattern = 'default',
    String privacy = 'public',
    int autoTimeoutMs = 0,
    String itemKey = '',
  }) async {
    if (!Platform.isAndroid) return false;
    try {
      return await _channel.invokeMethod<bool>('scheduleRichAlarm', {
            'id': id,
            'triggerAtMs': triggerAtMs,
            'repeatMode': repeatMode,
            'title': title,
            'timingRoom': timingRoom,
            'faculty': faculty,
            'countdown': countdown,
            'progress': progress,
            'nextClass': nextClass,
            'notifType': notifType,
            'theme': theme,
            'accentHex': accentHex,
            'soundProfile': soundProfile,
            'vibrationPattern': vibrationPattern,
            'privacy': privacy,
            'autoTimeoutMs': autoTimeoutMs,
            'itemKey': itemKey,
          }) ??
          false;
    } catch (_) {
      return false;
    }
  }

  Future<void> cancelRichRange(int minId, int maxId) async {
    if (!Platform.isAndroid) return;
    try {
      await _channel.invokeMethod('cancelRichRange', {'minId': minId, 'maxId': maxId});
    } catch (_) {}
  }

  Future<void> cancelAllRichAlarms() async {
    if (!Platform.isAndroid) return;
    try {
      await _channel.invokeMethod('cancelAllRichAlarms');
    } catch (_) {}
  }

  Future<int> countRichAlarms() async {
    if (!Platform.isAndroid) return 0;
    try {
      return await _channel.invokeMethod<int>('countRichAlarms') ?? 0;
    } catch (_) {
      return 0;
    }
  }

  Future<void> setNotificationStyleMode(String mode) async {
    if (!Platform.isAndroid) return;
    try {
      await _channel.invokeMethod('setNotificationStyleMode', {'mode': mode});
    } catch (_) {}
  }

  Future<void> updateHomeWidget({
    required String status,
    required String title,
    required String meta,
    String next = '',
  }) async {
    if (!Platform.isAndroid) return;
    try {
      await _channel.invokeMethod('updateHomeWidget', {
        'status': status,
        'title': title,
        'meta': meta,
        'next': next,
      });
    } catch (_) {}
  }

  /// Zero-latency native Android sound effect (`click`, `water`, `celebrate`, `level_up`).
  /// Automatically respects device Silent / Vibrate ringer mode.
  void playSound(String kind) {
    if (!Platform.isAndroid) return;
    _channel.invokeMethod('playFxSound', {'kind': kind}).ignore();
  }
}
