import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../data/services/android_system_service.dart';

/// Centralized, battery-free haptic, sound, and reduced-motion helper.
/// Respects both in-app user toggles and the Android OS reduced-motion setting.
class AppFeedback {
  AppFeedback._();

  static const _kHaptics = 'pref_haptics_enabled';
  static const _kReducedMotion = 'pref_reduced_motion';

  static final ValueNotifier<bool> hapticsEnabled = ValueNotifier<bool>(true);
  static final ValueNotifier<bool> reducedMotion = ValueNotifier<bool>(false);

  static Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      hapticsEnabled.value = prefs.getBool(_kHaptics) ?? true;
      reducedMotion.value = prefs.getBool(_kReducedMotion) ?? false;
    } catch (_) {}
  }

  static Future<void> setHapticsEnabled(bool enabled) async {
    hapticsEnabled.value = enabled;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kHaptics, enabled);
  }

  static Future<void> setReducedMotion(bool enabled) async {
    reducedMotion.value = enabled;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kReducedMotion, enabled);
  }

  /// True when either the device OS or user preference requests reduced motion.
  static bool shouldReduceMotion(BuildContext context) {
    return reducedMotion.value || MediaQuery.disableAnimationsOf(context);
  }

  /// Returns [Duration.zero] when reduced motion is enabled, otherwise [ms].
  static Duration duration(BuildContext context, int ms) {
    return shouldReduceMotion(context) ? Duration.zero : Duration(milliseconds: ms);
  }

  static void tap({bool sound = true}) {
    if (hapticsEnabled.value) HapticFeedback.lightImpact();
    if (sound) AndroidSystemService().playSound('click');
  }

  static void selection() {
    if (hapticsEnabled.value) HapticFeedback.selectionClick();
    AndroidSystemService().playSound('click');
  }

  static void success() {
    if (hapticsEnabled.value) HapticFeedback.mediumImpact();
    AndroidSystemService().playSound('celebrate');
  }

  static void error() {
    if (hapticsEnabled.value) HapticFeedback.heavyImpact();
  }
}
