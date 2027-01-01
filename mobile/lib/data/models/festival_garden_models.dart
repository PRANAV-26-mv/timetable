import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

Color parseHexColor(String? raw, Color fallback) {
  if (raw == null || raw.isEmpty) return fallback;
  final clean = raw.trim().replaceAll('#', '');
  final full = clean.length == 6 ? 'FF$clean' : clean;
  final v = int.tryParse(full, radix: 16);
  return v != null ? Color(v) : fallback;
}

class FestivalData {
  const FestivalData({
    required this.id,
    required this.name,
    required this.slug,
    required this.category,
    required this.isEnabled,
    required this.startDate,
    required this.endDate,
    required this.priority,
    required this.primaryColorHex,
    required this.secondaryColorHex,
    required this.accentColorHex,
    required this.wishTitle,
    required this.wishMessage,
    required this.greetingCardBody,
    required this.notificationTitle,
    required this.notificationBody,
    required this.effectType,
    required this.bannerUrl,
    required this.showCountdown,
    required this.giftEnabled,
    required this.giftTitle,
    required this.giftRewardXp,
    required this.giftRewardBadge,
    required this.giftRewardTheme,
    required this.gardenDecor,
    this.giftClaimed = false,
  });

  final int id;
  final String name;
  final String slug;
  final String category;
  final bool isEnabled;
  final String startDate;
  final String endDate;
  final int priority;
  final String primaryColorHex;
  final String secondaryColorHex;
  final String accentColorHex;
  final String wishTitle;
  final String wishMessage;
  final String greetingCardBody;
  final String notificationTitle;
  final String notificationBody;
  final String effectType; // fireworks | confetti | snow | petals | lanterns | sparkles | none
  final String bannerUrl;
  final bool showCountdown;
  final bool giftEnabled;
  final String giftTitle;
  final int giftRewardXp;
  final String giftRewardBadge;
  final String giftRewardTheme;
  final String gardenDecor;
  final bool giftClaimed;

  Color get primaryColor => parseHexColor(primaryColorHex, const Color(0xFF1A103B));
  Color get secondaryColor => parseHexColor(secondaryColorHex, const Color(0xFF4833B5));
  Color get accentColor => parseHexColor(accentColorHex, const Color(0xFFFFD670));

  int get daysRemaining {
    try {
      final nowIst = DateTime.now().toUtc().add(const Duration(hours: 5, minutes: 30));
      final today = DateTime(nowIst.year, nowIst.month, nowIst.day);
      final p = endDate.split('-');
      final end = DateTime(int.parse(p[0]), int.parse(p[1]), int.parse(p[2]));
      return end.difference(today).inDays;
    } catch (_) {
      return 0;
    }
  }

  factory FestivalData.fromJson(Map<String, dynamic> j) => FestivalData(
        id: (j['id'] as num?)?.toInt() ?? 0,
        name: j['name'] as String? ?? 'Festival',
        slug: j['slug'] as String? ?? '',
        category: j['category'] as String? ?? 'custom',
        isEnabled: j['is_enabled'] as bool? ?? true,
        startDate: j['start_date'] as String? ?? '',
        endDate: j['end_date'] as String? ?? '',
        priority: (j['priority'] as num?)?.toInt() ?? 10,
        primaryColorHex: j['primary_color'] as String? ?? '#1A103B',
        secondaryColorHex: j['secondary_color'] as String? ?? '#4833B5',
        accentColorHex: j['accent_color'] as String? ?? '#FFD670',
        wishTitle: j['wish_title'] as String? ?? 'Celebration!',
        wishMessage: j['wish_message'] as String? ?? '',
        greetingCardBody: j['greeting_card_body'] as String? ?? '',
        notificationTitle: j['notification_title'] as String? ?? '',
        notificationBody: j['notification_body'] as String? ?? '',
        effectType: j['effect_type'] as String? ?? 'fireworks',
        bannerUrl: j['banner_url'] as String? ?? '',
        showCountdown: j['show_countdown'] as bool? ?? true,
        giftEnabled: j['gift_enabled'] as bool? ?? false,
        giftTitle: j['gift_title'] as String? ?? 'Festival Gift',
        giftRewardXp: (j['gift_reward_xp'] as num?)?.toInt() ?? 50,
        giftRewardBadge: j['gift_reward_badge'] as String? ?? '',
        giftRewardTheme: j['gift_reward_theme'] as String? ?? '',
        gardenDecor: j['garden_decor'] as String? ?? 'lights',
        giftClaimed: j['gift_claimed'] as bool? ?? false,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'slug': slug,
        'category': category,
        'is_enabled': isEnabled,
        'start_date': startDate,
        'end_date': endDate,
        'priority': priority,
        'primary_color': primaryColorHex,
        'secondary_color': secondaryColorHex,
        'accent_color': accentColorHex,
        'wish_title': wishTitle,
        'wish_message': wishMessage,
        'greeting_card_body': greetingCardBody,
        'notification_title': notificationTitle,
        'notification_body': notificationBody,
        'effect_type': effectType,
        'banner_url': bannerUrl,
        'show_countdown': showCountdown,
        'gift_enabled': giftEnabled,
        'gift_title': giftTitle,
        'gift_reward_xp': giftRewardXp,
        'gift_reward_badge': giftRewardBadge,
        'gift_reward_theme': giftRewardTheme,
        'garden_decor': gardenDecor,
        'gift_claimed': giftClaimed,
      };
}

class GardenChallengeItem {
  const GardenChallengeItem({
    required this.id,
    required this.title,
    required this.description,
    required this.xpReward,
    required this.badgeKey,
    required this.dueDate,
    required this.completed,
  });

  final int id;
  final String title;
  final String description;
  final int xpReward;
  final String badgeKey;
  final String dueDate;
  final bool completed;

  factory GardenChallengeItem.fromJson(Map<String, dynamic> j) => GardenChallengeItem(
        id: (j['id'] as num?)?.toInt() ?? 0,
        title: j['title'] as String? ?? 'Challenge',
        description: j['description'] as String? ?? '',
        xpReward: (j['xp_reward'] as num?)?.toInt() ?? 30,
        badgeKey: j['badge_key'] as String? ?? '',
        dueDate: j['due_date'] as String? ?? '',
        completed: j['completed'] as bool? ?? false,
      );
}

class GardenData {
  const GardenData({
    required this.enabled,
    required this.plantType,
    required this.plantName,
    required this.gardenStyle,
    required this.xp,
    required this.stageIndex,
    required this.stageName,
    required this.stageFloorXp,
    required this.nextStageXp,
    required this.stageProgress,
    required this.streakDays,
    required this.checkedInToday,
    required this.attendanceToday,
    required this.goalsCompleted,
    required this.assignmentsCompleted,
    required this.attendanceCount,
    required this.unlockedPlants,
    required this.badges,
    required this.unlockedThemes,
    required this.seasonalDecor,
    required this.activeFestivalName,
    required this.quote,
    required this.challenges,
  });

  final bool enabled;
  final String plantType;
  final String plantName;
  final String gardenStyle;
  final int xp;
  final int stageIndex; // 0..4 (Seed..Blossoming Tree)
  final String stageName;
  final int stageFloorXp;
  final int nextStageXp;
  final double stageProgress;
  final int streakDays;
  final bool checkedInToday;
  final bool attendanceToday;
  final int goalsCompleted;
  final int assignmentsCompleted;
  final int attendanceCount;
  final List<String> unlockedPlants;
  final List<String> badges;
  final List<String> unlockedThemes;
  final String seasonalDecor;
  final String activeFestivalName;
  final String quote;
  final List<GardenChallengeItem> challenges;

  factory GardenData.fromJson(Map<String, dynamic> j) => GardenData(
        enabled: j['enabled'] as bool? ?? true,
        plantType: j['plant_type'] as String? ?? 'cherry',
        plantName: j['plant_name'] as String? ?? 'My Daymark Tree',
        gardenStyle: j['garden_style'] as String? ?? 'meadow',
        xp: (j['xp'] as num?)?.toInt() ?? 0,
        stageIndex: (j['stage_index'] as num?)?.toInt() ?? 0,
        stageName: j['stage_name'] as String? ?? 'Seed',
        stageFloorXp: (j['stage_floor_xp'] as num?)?.toInt() ?? 0,
        nextStageXp: (j['next_stage_xp'] as num?)?.toInt() ?? 50,
        stageProgress: (j['stage_progress'] as num?)?.toDouble() ?? 0.0,
        streakDays: (j['streak_days'] as num?)?.toInt() ?? 0,
        checkedInToday: j['checked_in_today'] as bool? ?? false,
        attendanceToday: j['attendance_today'] as bool? ?? false,
        goalsCompleted: (j['goals_completed'] as num?)?.toInt() ?? 0,
        assignmentsCompleted: (j['assignments_completed'] as num?)?.toInt() ?? 0,
        attendanceCount: (j['attendance_count'] as num?)?.toInt() ?? 0,
        unlockedPlants: (j['unlocked_plants'] as List?)?.map((e) => e.toString()).toList() ?? const ['cherry'],
        badges: (j['badges'] as List?)?.map((e) => e.toString()).toList() ?? const [],
        unlockedThemes: (j['unlocked_themes'] as List?)?.map((e) => e.toString()).toList() ?? const [],
        seasonalDecor: j['seasonal_decor'] as String? ?? 'none',
        activeFestivalName: j['active_festival_name'] as String? ?? '',
        quote: j['quote'] as String? ?? '',
        challenges: ((j['challenges'] as List?) ?? [])
            .map((e) => GardenChallengeItem.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}

class TimeCapsuleItem {
  const TimeCapsuleItem({
    required this.id,
    required this.title,
    required this.unlockDate,
    required this.isUnlocked,
    required this.message,
  });

  final int id;
  final String title;
  final String unlockDate;
  final bool isUnlocked;
  final String message;

  factory TimeCapsuleItem.fromJson(Map<String, dynamic> j) => TimeCapsuleItem(
        id: (j['id'] as num?)?.toInt() ?? 0,
        title: j['title'] as String? ?? 'Capsule',
        unlockDate: j['unlock_date'] as String? ?? '',
        isUnlocked: j['is_unlocked'] as bool? ?? false,
        message: j['message'] as String? ?? '',
      );
}

/// Offline cache & user animation toggle for Festival Mode + Grow With Time.
class FestivalGardenCache {
  static const String _kFestKey = 'daymark_active_festival_json';
  static const String _kGardenKey = 'daymark_garden_json';
  static const String _kAnimEnabledKey = 'daymark_fest_anim_enabled';

  static final ValueNotifier<bool> animationsEnabled = ValueNotifier(true);

  static Future<void> loadAnimationPref() async {
    final p = await SharedPreferences.getInstance();
    animationsEnabled.value = p.getBool(_kAnimEnabledKey) ?? true;
  }

  static Future<void> setAnimationsEnabled(bool val) async {
    animationsEnabled.value = val;
    final p = await SharedPreferences.getInstance();
    await p.setBool(_kAnimEnabledKey, val);
  }

  static Future<void> saveFestival(Map<String, dynamic>? festJson) async {
    final p = await SharedPreferences.getInstance();
    if (festJson == null) {
      await p.remove(_kFestKey);
    } else {
      await p.setString(_kFestKey, jsonEncode(festJson));
    }
  }

  static Future<FestivalData?> loadFestival() async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString(_kFestKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      return FestivalData.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  static Future<void> saveGarden(Map<String, dynamic> json) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_kGardenKey, jsonEncode(json));
  }

  static Future<GardenData?> loadGarden() async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString(_kGardenKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      return GardenData.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }
}
