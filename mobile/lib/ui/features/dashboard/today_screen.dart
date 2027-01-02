import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../data/models/festival_garden_models.dart';
import '../../../data/models/timetable_models.dart';
import '../../../data/services/api_service.dart';
import '../../core/app_feedback.dart';
import '../../core/daily_progress_ring.dart';
import '../../core/festival_card.dart';
import '../../core/garden_card.dart';
import '../../core/glass_widgets.dart';
import '../../core/profile_sheet.dart';
import '../../core/reminders_sheet.dart';
import '../../core/theme.dart';
import '../../core/venue_detail_sheet.dart';

class TodayScreen extends StatelessWidget {
  const TodayScreen({
    super.key,
    required this.user,
    required this.dashboard,
    required this.isOffline,
    required this.scheduledAlarmCount,
    required this.onRefresh,
    required this.onGoUpload,
    required this.onGoSettings,
    this.onGoMonthly,
    this.onOpenProfile,
    this.reminders = const [],
    this.announcements = const [],
    this.onAddReminder,
    this.onToggleReminder,
    this.onDeleteReminder,
    this.onDismissAnnouncement,
    this.onDeleteAnnouncementForAll,
    this.onOpenMessMenu,
    this.messMenuItemCount = 0,
    this.onUploadMessMenu,
    this.api,
    this.activeFestival,
    this.garden,
    this.onOpenGarden,
    this.onFestivalUpdated,
    this.onDismissFestival,
    this.mutedSubjects = const {},
    this.onToggleSubjectMute,
    this.isHolidayLeaveSuppressed = false,
    this.hasCompletedUpload = false,
  });

  final UserProfile? user;
  final DashboardData? dashboard;
  final bool isOffline;
  final int scheduledAlarmCount;
  final Future<void> Function() onRefresh;
  final VoidCallback onGoUpload;
  final VoidCallback onGoSettings;
  final VoidCallback? onGoMonthly;
  final VoidCallback? onOpenProfile;
  final List<CustomReminderItem> reminders;
  final List<Map<String, dynamic>> announcements;
  final VoidCallback? onAddReminder;
  final void Function(CustomReminderItem item, bool active)? onToggleReminder;
  final void Function(CustomReminderItem item)? onDeleteReminder;
  final void Function(int id)? onDismissAnnouncement;
  final void Function(int id)? onDeleteAnnouncementForAll;
  final void Function(String mealType)? onOpenMessMenu;
  final int messMenuItemCount;
  final VoidCallback? onUploadMessMenu;
  final ApiService? api;
  final FestivalData? activeFestival;
  final GardenData? garden;
  final VoidCallback? onOpenGarden;
  final VoidCallback? onFestivalUpdated;
  final VoidCallback? onDismissFestival;
  final Set<String> mutedSubjects;
  final void Function(String subject)? onToggleSubjectMute;
  final bool isHolidayLeaveSuppressed;
  final bool hasCompletedUpload;

  ({
    ClassSession? cls,
    ClassSession? nextAfter,
    bool ongoing,
    bool isBreak,
    double progress,
    int secsLeft,
    int secsUntil,
  }) _resolveLiveState() {
    final classes = (dashboard?.today.classes ?? [])
        .where((c) => !c.isFree && c.classType != 'break')
        .toList()
      ..sort((a, b) => a.startTime.compareTo(b.startTime));
    if (classes.isEmpty) {
      return (cls: null, nextAfter: null, ongoing: false, isBreak: false, progress: 0.0, secsLeft: 0, secsUntil: 0);
    }
    final nowIst = DateTime.now().toUtc().add(const Duration(hours: 5, minutes: 30));
    final nowSec = nowIst.hour * 3600 + nowIst.minute * 60 + nowIst.second;

    int toSec(String hhmm) {
      final p = hhmm.split(':');
      if (p.length != 2) return -1;
      return (int.tryParse(p[0]) ?? 0) * 3600 + (int.tryParse(p[1]) ?? 0) * 60;
    }

    for (int i = 0; i < classes.length; i++) {
      final c = classes[i];
      final s = toSec(c.startTime);
      final e = toSec(c.endTime);
      if (s < 0 || e <= s) continue;
      if (nowSec >= s && nowSec < e) {
        final prog = ((nowSec - s) / (e - s)).clamp(0.0, 1.0);
        return (
          cls: c,
          nextAfter: i + 1 < classes.length ? classes[i + 1] : null,
          ongoing: true,
          isBreak: false,
          progress: prog,
          secsLeft: e - nowSec,
          secsUntil: 0,
        );
      }
      if (s > nowSec) {
        final hasPrevious = i > 0 && toSec(classes[i - 1].endTime) <= nowSec;
        return (
          cls: c,
          nextAfter: null,
          ongoing: false,
          isBreak: hasPrevious,
          progress: 0.0,
          secsLeft: e - s,
          secsUntil: s - nowSec,
        );
      }
    }
    return (cls: null, nextAfter: null, ongoing: false, isBreak: false, progress: 1.0, secsLeft: 0, secsUntil: 0);
  }

  String _fmtCountdown(int totalSeconds) {
    final s = totalSeconds < 0 ? 0 : totalSeconds;
    final h = s ~/ 3600;
    final m = (s % 3600) ~/ 60;
    final sec = s % 60;
    final hh = h.toString().padLeft(2, '0');
    final mm = m.toString().padLeft(2, '0');
    final ss = sec.toString().padLeft(2, '0');
    return h > 0 ? '$hh:$mm:$ss' : '$mm:$ss';
  }

  String _fmtDateLabel(DateTime nowIst) {
    return DateFormat('EEE, d MMM').format(nowIst);
  }

  String _smartGreetingSub(DateTime nowIst, int totalToday, bool holiday, bool weekend) {
    if (isHolidayLeaveSuppressed) return 'Holiday / Leave Mode · Alerts paused';
    if (holiday) return 'Holiday today · Rest & recharge';
    if (totalToday == 0 && weekend) return 'Weekend · No classes today';
    if (totalToday == 0) return 'Free day · Enjoy your open schedule';
    return '$totalToday class${totalToday == 1 ? '' : 'es'} scheduled today';
  }

  ({String label, IconData icon}) _istGreeting() {
    final nowIst = DateTime.now().toUtc().add(const Duration(hours: 5, minutes: 30));
    final h = nowIst.hour;
    if (h < 12) return (label: 'Good morning', icon: Icons.wb_sunny_rounded);
    if (h < 17) return (label: 'Good afternoon', icon: Icons.light_mode_rounded);
    return (label: 'Good evening', icon: Icons.nights_stay_rounded);
  }

  ({int done, int total, double ratio}) _dayProgress() {
    final classes = (dashboard?.today.classes ?? []).where((c) => !c.isFree && c.classType != 'break').toList();
    if (classes.isEmpty) return (done: 0, total: 0, ratio: 0.0);
    final nowIst = DateTime.now().toUtc().add(const Duration(hours: 5, minutes: 30));
    final nowSec = nowIst.hour * 3600 + nowIst.minute * 60 + nowIst.second;
    int done = 0;
    for (final c in classes) {
      final p = c.endTime.split(':');
      if (p.length == 2 && (int.tryParse(p[0]) ?? 0) * 3600 + (int.tryParse(p[1]) ?? 0) * 60 <= nowSec) {
        done++;
      }
    }
    return (done: done, total: classes.length, ratio: (done / classes.length).clamp(0.0, 1.0));
  }

  ({bool isDone, double? liveProgress}) _classStatus(ClassSession c) {
    if (c.isFree || c.classType == 'break') return (isDone: false, liveProgress: null);
    final nowIst = DateTime.now().toUtc().add(const Duration(hours: 5, minutes: 30));
    final nowSec = nowIst.hour * 3600 + nowIst.minute * 60 + nowIst.second;
    final sp = c.startTime.split(':');
    final ep = c.endTime.split(':');
    if (sp.length != 2 || ep.length != 2) return (isDone: false, liveProgress: null);
    final s = (int.tryParse(sp[0]) ?? 0) * 3600 + (int.tryParse(sp[1]) ?? 0) * 60;
    final e = (int.tryParse(ep[0]) ?? 0) * 3600 + (int.tryParse(ep[1]) ?? 0) * 60;
    if (e <= s) return (isDone: false, liveProgress: null);
    if (nowSec >= e) return (isDone: true, liveProgress: null);
    if (nowSec >= s && nowSec < e) {
      return (isDone: false, liveProgress: ((nowSec - s) / (e - s)).clamp(0.0, 1.0));
    }
    return (isDone: false, liveProgress: null);
  }

  @override
  Widget build(BuildContext context) {
    final firstName = (user?.name ?? 'Student').split(' ').first;
    final hasTimetable = hasCompletedUpload || (dashboard != null && dashboard!.timetableVersion > 0);
    final isSuperAdmin = user?.isSuperAdmin == true;
    final needsMessUpload = isSuperAdmin && messMenuItemCount == 0 && onUploadMessMenu != null;
    final isGlobalPaused = user?.globalServicePaused == true;
    final isUserPaused = user?.servicePaused == true;
    final isPaused = isGlobalPaused || isUserPaused;
    final nowIst = DateTime.now().toUtc().add(const Duration(hours: 5, minutes: 30));
    final isWeekend = nowIst.weekday == DateTime.saturday || nowIst.weekday == DateTime.sunday;
    final isHolidayToday = dashboard?.today.isHoliday == true && dashboard?.today.isSpecialWorkingDay != true;
    final live = _resolveLiveState();
    final heroCls = live.cls ?? dashboard?.nextClass;
    final greeting = _istGreeting();
    final dayProg = _dayProgress();
    final greetSub = _smartGreetingSub(nowIst, dayProg.total, isHolidayToday, isWeekend);

    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 148),
        children: [
          // Personalized Time-of-Day Header + Round Profile Avatar
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(greeting.icon, size: 14, color: AppTheme.accent),
                        const SizedBox(width: 5),
                        Flexible(
                          child: Text(
                            '${greeting.label} · ${_fmtDateLabel(nowIst)}',
                            style: TextStyle(
                              fontSize: 11.6,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.35,
                              color: AppTheme.inkMuted(context),
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      firstName,
                      style: TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.7,
                        color: AppTheme.inkPrimary(context),
                      ),
                    ),
                    Text(
                      greetSub,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: isHolidayLeaveSuppressed ? AppTheme.amber : AppTheme.inkMuted(context),
                      ),
                    ),
                  ],
                ),
              ),
              ProfileAvatarButton(
                name: user?.name ?? 'S',
                isSuperAdmin: user?.isSuperAdmin ?? false,
                isAdmin: user?.isAdmin ?? false,
                onTap: onOpenProfile ?? onGoSettings,
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Small pinned Festival poster chip (large centered popup already greets user on start!)
          if (activeFestival != null && api != null)
            activeFestival!.bannerUrl.isNotEmpty
                ? FestivalMiniChip(
                    festival: activeFestival!,
                    api: api!,
                    onGiftClaimed: onFestivalUpdated,
                  )
                : FestivalBannerCard(
                    festival: activeFestival!,
                    api: api!,
                    onGiftClaimed: onFestivalUpdated,
                    onDismiss: onDismissFestival,
                  ),

          // FIRST on fresh login: prominent Upload Timetable card (smoothly animates away once uploaded!)
          AnimatedSize(
            duration: AppFeedback.duration(context, 320),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: AnimatedSwitcher(
              duration: AppFeedback.duration(context, 280),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              child: !hasTimetable
                  ? Padding(
                      key: const ValueKey('hero_upload_prompt'),
                      padding: const EdgeInsets.only(bottom: 12),
                      child: GlassCard(
                        gradient: AppTheme.heroGradient,
                        padding: const EdgeInsets.all(22),
                        child: Column(
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(20),
                              child: Image.asset(
                                'assets/images/upload_drop.webp',
                                width: 108,
                                height: 108,
                                fit: BoxFit.cover,
                                errorBuilder: (_, _, _) => Container(
                                  width: 54,
                                  height: 54,
                                  decoration: BoxDecoration(
                                    color: const Color(0x26FFFFFF),
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                  child: const Icon(Icons.upload_file_rounded, color: Colors.white, size: 28),
                                ),
                              ),
                            ),
                            const SizedBox(height: 14),
                            const Text(
                              'Upload Timetable',
                              style: TextStyle(fontSize: 19.5, fontWeight: FontWeight.w800, color: Colors.white),
                            ),
                            const SizedBox(height: 4),
                            const Text(
                              'PDF · Excel (.xlsx) · CSV',
                              textAlign: TextAlign.center,
                              style: TextStyle(fontSize: 12.5, color: Color(0xCCFFFFFF)),
                            ),
                            const SizedBox(height: 16),
                            FilledButton.icon(
                              onPressed: onGoUpload,
                              style: FilledButton.styleFrom(
                                backgroundColor: Colors.white,
                                foregroundColor: AppTheme.midnight,
                              ),
                              icon: const Icon(Icons.upload_rounded),
                              label: const Text('Choose Timetable File'),
                            ),
                          ],
                        ),
                      ),
                    )
                  : const SizedBox.shrink(key: ValueKey('hero_upload_done')),
            ),
          ),

          // FIRST on fresh login for Super Admin: prominent Upload Mess Menu card (moves to small pill once uploaded!)
          if (needsMessUpload) ...[
            GlassCard(
              padding: const EdgeInsets.all(16),
              borderRadius: 20,
              borderColor: AppTheme.accent.withValues(alpha: 0.45),
              child: Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: AppTheme.accentSoft,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(Icons.restaurant_menu_rounded, color: AppTheme.accent, size: 24),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Upload Mess Menu',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.inkPrimary(context),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'PDF · Excel · CSV (Breakfast / Lunch / Dinner)',
                          style: TextStyle(fontSize: 11.8, color: AppTheme.inkMuted(context)),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.icon(
                    onPressed: onUploadMessMenu,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppTheme.accent,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      textStyle: const TextStyle(fontSize: 12.2, fontWeight: FontWeight.w700),
                    ),
                    icon: const Icon(Icons.upload_rounded, size: 16),
                    label: const Text('Upload'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],

          // Mess Menu quick selector (shown once enabled & uploaded!)
          if (user?.messMenuEnabled == true && onOpenMessMenu != null && messMenuItemCount > 0) ...[
            GlassCard(
              padding: const EdgeInsets.all(12),
              borderRadius: 18,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(left: 2, bottom: 8),
                    child: Text(
                      'Mess Menu',
                      style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800),
                    ),
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: _QuickActionChip(
                          icon: Icons.free_breakfast_rounded,
                          label: 'Breakfast',
                          onTap: () => onOpenMessMenu!('breakfast'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _QuickActionChip(
                          icon: Icons.lunch_dining_rounded,
                          label: 'Lunch',
                          onTap: () => onOpenMessMenu!('lunch'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _QuickActionChip(
                          icon: Icons.dinner_dining_rounded,
                          label: 'Dinner',
                          onTap: () => onOpenMessMenu!('dinner'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],

          if (garden != null && garden!.enabled && onOpenGarden != null) ...[
            GrowWithTimeCard(garden: garden!, onTap: onOpenGarden!),
            const SizedBox(height: 14),
          ],

          if (isPaused)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: GlassCard(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                tintColor: AppTheme.redSoft,
                borderColor: const Color(0x33DC2626),
                borderRadius: 14,
                child: Row(
                  children: [
                    const Icon(Icons.pause_circle_rounded, size: 18, color: AppTheme.red),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        isGlobalPaused ? 'Service stopped by Admin' : 'Account stopped by Admin',
                        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppTheme.red),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          if (isOffline)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: GlassCard(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                tintColor: AppTheme.amberSoft,
                borderColor: const Color(0x33D97706),
                borderRadius: 14,
                child: const Row(
                  children: [
                    Icon(Icons.cloud_off_rounded, size: 17, color: AppTheme.amber),
                    SizedBox(width: 8),
                    Text(
                      'Offline · Saved schedule active',
                      style: TextStyle(fontSize: 12.2, fontWeight: FontWeight.w600, color: AppTheme.amber),
                    ),
                  ],
                ),
              ),
            ),

          if (announcements.isNotEmpty)
            ...announcements.take(3).map((a) {
              final annId = (a['id'] as num?)?.toInt() ?? 0;
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Dismissible(
                  key: ValueKey('ann_$annId'),
                  direction: DismissDirection.horizontal,
                  onDismissed: (_) => onDismissAnnouncement?.call(annId),
                  background: Container(
                    alignment: Alignment.centerLeft,
                    padding: const EdgeInsets.only(left: 18),
                    decoration: BoxDecoration(
                      color: AppTheme.redSoft,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: const Icon(Icons.close_rounded, color: AppTheme.red),
                  ),
                  secondaryBackground: Container(
                    alignment: Alignment.centerRight,
                    padding: const EdgeInsets.only(right: 18),
                    decoration: BoxDecoration(
                      color: AppTheme.redSoft,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: const Icon(Icons.close_rounded, color: AppTheme.red),
                  ),
                  child: GlassCard(
                    padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
                    borderRadius: 16,
                    borderColor: AppTheme.accent.withValues(alpha: 0.45),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Icon(Icons.campaign_rounded, size: 20, color: AppTheme.accent),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                a['title'] as String? ?? 'Announcement',
                                style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                a['message'] as String? ?? '',
                                style: TextStyle(fontSize: 12.2, color: AppTheme.inkMuted(context)),
                              ),
                            ],
                          ),
                        ),
                        if (user?.isSuperAdmin == true && onDeleteAnnouncementForAll != null)
                          IconButton(
                            tooltip: 'Delete for all users',
                            visualDensity: VisualDensity.compact,
                            icon: const Icon(Icons.delete_outline_rounded, size: 18, color: AppTheme.red),
                            onPressed: () => onDeleteAnnouncementForAll!(annId),
                          ),
                        IconButton(
                          tooltip: 'Dismiss',
                          visualDensity: VisualDensity.compact,
                          icon: const Icon(Icons.close_rounded, size: 18, color: AppTheme.textMuted),
                          onPressed: () => onDismissAnnouncement?.call(annId),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }),

          if (hasTimetable) ...[
            // Next / Live Class Hero Card with Campus Clock-Tower Banner (tap for venue details)
            ClipRRect(
              borderRadius: BorderRadius.circular(24),
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(24),
                  onTap: heroCls != null
                      ? () => showVenueDetailSheet(context, heroCls)
                      : (user != null
                          ? () => showVirtualCardSheet(
                                context,
                                user: user!,
                                dashboard: dashboard,
                                scheduledAlarmCount: scheduledAlarmCount,
                              )
                          : null),
                  child: Ink(
                    decoration: BoxDecoration(
                      gradient: AppTheme.heroGradient,
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(color: const Color(0x30FFFFFF)),
                      boxShadow: const [
                        BoxShadow(color: Color(0x2823164C), blurRadius: 22, offset: Offset(0, 10)),
                      ],
                    ),
                    child: Stack(
                      children: [
                        Positioned.fill(
                          child: Opacity(
                            opacity: 0.45,
                            child: Image.asset(
                              'assets/images/campus_hero.webp',
                              fit: BoxFit.cover,
                              alignment: Alignment.centerRight,
                              errorBuilder: (_, _, _) => const SizedBox.shrink(),
                            ),
                          ),
                        ),
                        Positioned.fill(
                          child: const DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.centerLeft,
                                end: Alignment.centerRight,
                                colors: [
                                  Color(0xD823164C),
                                  Color(0x9E23164C),
                                  Color(0x2223164C),
                                ],
                              ),
                            ),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.all(20),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  StatusBadge(
                                    label: live.ongoing
                                        ? 'LIVE · ${_fmtCountdown(live.secsLeft)} left'
                                        : live.isBreak
                                            ? 'BREAK · ${_fmtCountdown(live.secsUntil)}'
                                            : (heroCls != null
                                                ? (live.secsUntil > 0 ? 'NEXT · in ${_fmtCountdown(live.secsUntil)}' : 'UP NEXT')
                                                : 'COMPLETED'),
                                    color: live.ongoing
                                        ? const Color(0xFFFEF08A)
                                        : live.isBreak
                                            ? const Color(0xFFBAE6FD)
                                            : Colors.white,
                                    background: live.ongoing
                                        ? const Color(0x33F59E0B)
                                        : live.isBreak
                                            ? const Color(0x3338BDF8)
                                            : const Color(0x30FFFFFF),
                                    icon: live.ongoing
                                        ? Icons.play_circle_filled_rounded
                                        : live.isBreak
                                            ? Icons.coffee_rounded
                                            : (heroCls != null ? Icons.bolt_rounded : Icons.check_circle_rounded),
                                  ),
                                  StatusBadge(
                                    label: isHolidayLeaveSuppressed ? 'Alerts paused' : '$scheduledAlarmCount alarms',
                                    color: isHolidayLeaveSuppressed ? const Color(0xFFFDE68A) : const Color(0xFFA7F3D0),
                                    background: isHolidayLeaveSuppressed ? const Color(0x33D97706) : const Color(0x30059669),
                                    icon: isHolidayLeaveSuppressed ? Icons.beach_access_rounded : Icons.alarm_on_rounded,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 14),
                              if (heroCls != null) ...[
                                Text(
                                  heroCls.subject,
                                  style: const TextStyle(
                                    fontSize: 22,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -0.5,
                                    color: Colors.white,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Wrap(
                                  spacing: 12,
                                  runSpacing: 6,
                                  children: [
                                    _HeroMeta(
                                      icon: Icons.schedule_rounded,
                                      text: '${heroCls.startDisplay} – ${heroCls.endDisplay}',
                                    ),
                                    _HeroMeta(
                                      icon: Icons.room_outlined,
                                      text: heroCls.classroom.isNotEmpty
                                          ? heroCls.classroom
                                          : 'As assigned',
                                    ),
                                    if (heroCls.faculty.isNotEmpty)
                                      _HeroMeta(
                                        icon: Icons.person_outline_rounded,
                                        text: heroCls.faculty,
                                      ),
                                  ],
                                ),
                                if (live.ongoing) ...[
                                  const SizedBox(height: 14),
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(99),
                                    child: LinearProgressIndicator(
                                      value: live.progress,
                                      minHeight: 7,
                                      backgroundColor: const Color(0x30FFFFFF),
                                      valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFFFDE68A)),
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(
                                        '${(live.progress * 100).round()}% · Ends ${heroCls.endDisplay}',
                                        style: const TextStyle(fontSize: 11.2, fontWeight: FontWeight.w700, color: Color(0xDDFFFFFF)),
                                      ),
                                      if (live.nextAfter != null)
                                        Flexible(
                                          child: Text(
                                            'Next: ${live.nextAfter!.subject} · ${live.nextAfter!.startDisplay}',
                                            style: const TextStyle(fontSize: 11.2, fontWeight: FontWeight.w700, color: Color(0xFFFDE68A)),
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                    ],
                                  ),
                                ] else if (live.isBreak) ...[
                                  const SizedBox(height: 10),
                                  Text(
                                    'Break time · Next class starts at ${heroCls.startDisplay}',
                                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFFBAE6FD)),
                                  ),
                                ],
                              ] else ...[
                                Text(
                                  dayProg.total > 0 ? "Today's classes completed" : 'No classes scheduled today',
                                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: Colors.white),
                                ),
                                if (dashboard!.today.isHoliday && dashboard!.today.holidayTitle.isNotEmpty) ...[
                                  const SizedBox(height: 4),
                                  Text(
                                    'Holiday: ${dashboard!.today.holidayTitle}',
                                    style: const TextStyle(fontSize: 13, color: Color(0xCCFFFFFF)),
                                  ),
                                ] else if (dayProg.total > 0) ...[
                                  const SizedBox(height: 4),
                                  Text(
                                    'All ${dayProg.total} class${dayProg.total == 1 ? '' : 'es'} done · Great work today!',
                                    style: const TextStyle(fontSize: 12.8, color: Color(0xCCFFFFFF)),
                                  ),
                                ],
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),

            // Compact KPI Row + Daily Completion Live Progress Bar
            // (Upload, Pass, Remind, Month & Garden actions live in the bottom-right Speed Dial FAB!)
            Row(
              children: [
                Expanded(child: _KpiTile(label: 'Today', value: '${dashboard!.totalClassesToday}', accent: AppTheme.accent)),
                const SizedBox(width: 10),
                Expanded(child: _KpiTile(label: 'Breaks', value: '${dashboard!.freePeriodsToday}', accent: AppTheme.green)),
                const SizedBox(width: 10),
                Expanded(child: _KpiTile(label: 'Version', value: 'v${dashboard!.timetableVersion}', accent: AppTheme.inkPrimary(context))),
              ],
            ),
            if (dayProg.total > 0) ...[
              const SizedBox(height: 12),
              DailyProgressCard(
                done: dayProg.done,
                total: dayProg.total,
                ratio: dayProg.ratio,
                subtitle: dayProg.done == dayProg.total
                    ? "Today's classes completed"
                    : '${dashboard!.today.dayName} · resets at midnight',
              ),
            ],
            const SizedBox(height: 18),

            // Custom Reminders (Extra Class / Daily / Specific Date)
            if (onAddReminder != null) ...[
              CustomRemindersSection(
                reminders: reminders,
                onAdd: onAddReminder!,
                onToggle: onToggleReminder ?? (_, _) {},
                onDelete: onDeleteReminder ?? (_) {},
              ),
              const SizedBox(height: 18),
            ],

            // Today's Schedule
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Today', style: TextStyle(fontSize: 17.5, fontWeight: FontWeight.w800)),
                Text(
                  '${dashboard!.today.classes.length} classes',
                  style: const TextStyle(fontSize: 12.2, color: AppTheme.textMuted, fontWeight: FontWeight.w600),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (dashboard!.today.isHoliday && !dashboard!.today.isSpecialWorkingDay)
              GlassCard(
                tintColor: AppTheme.amberSoft,
                borderColor: const Color(0x33D97706),
                child: Column(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: Image.asset(
                        'assets/images/empty_day.webp',
                        height: 128,
                        width: 170,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => const SizedBox.shrink(),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Holiday: ${dashboard!.today.holidayTitle.isNotEmpty ? dashboard!.today.holidayTitle : "No classes"}',
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontWeight: FontWeight.w700, color: AppTheme.amber),
                    ),
                  ],
                ),
              )
            else if (dashboard!.today.classes.isEmpty)
              GlassCard(
                padding: const EdgeInsets.all(18),
                child: Column(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: Image.asset(
                        'assets/images/empty_day.webp',
                        height: 128,
                        width: 170,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => const SizedBox.shrink(),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'No classes today. Enjoy your day!',
                      style: TextStyle(fontWeight: FontWeight.w600, color: AppTheme.inkMuted(context)),
                    ),
                  ],
                ),
              )
            else
              ...dashboard!.today.classes.map((c) {
                final st = _classStatus(c);
                return _ClassTimelineCard(
                  cls: c,
                  liveProgress: st.liveProgress,
                  isCompleted: st.isDone,
                  isMuted: mutedSubjects.contains(c.subject.trim().toLowerCase()),
                  onToggleMute: onToggleSubjectMute == null ? null : () => onToggleSubjectMute!(c.subject),
                );
              }),

            const SizedBox(height: 18),
            Text(
              'Tomorrow · ${dashboard!.tomorrow.dayName}',
              style: const TextStyle(fontSize: 17.5, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 10),
            if (dashboard!.tomorrow.classes.isEmpty)
              const GlassCard(
                child: Text('No classes tomorrow.', style: TextStyle(color: AppTheme.textSecondary)),
              )
            else
              GlassCard(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                child: Column(
                  children: dashboard!.tomorrow.classes.take(6).map((c) {
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 7),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 78,
                            child: Text(
                              c.startDisplay,
                              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppTheme.accent),
                            ),
                          ),
                          Expanded(
                            child: Text(
                              c.subject,
                              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          Text(
                            c.classroom.isNotEmpty ? c.classroom : '—',
                            style: const TextStyle(fontSize: 12, color: AppTheme.textMuted),
                          ),
                        ],
                      ),
                    );
                  }).toList(),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _QuickActionChip extends StatelessWidget {
  const _QuickActionChip({required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 11),
      borderRadius: 16,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 20, color: AppTheme.accent),
          const SizedBox(height: 4),
          Text(
            label,
            style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: AppTheme.inkPrimary(context)),
          ),
        ],
      ),
    );
  }
}

class _HeroMeta extends StatelessWidget {
  const _HeroMeta({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 15, color: const Color(0xCCFFFFFF)),
        const SizedBox(width: 5),
        Flexible(
          child: Text(
            text,
            style: const TextStyle(fontSize: 13, color: Color(0xEEFFFFFF), fontWeight: FontWeight.w500),
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}

class _KpiTile extends StatelessWidget {
  const _KpiTile({required this.label, required this.value, required this.accent});
  final String label;
  final String value;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      borderRadius: 16,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppTheme.textMuted)),
          const SizedBox(height: 2),
          Text(value, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, letterSpacing: -0.5, color: accent)),
        ],
      ),
    );
  }
}

class _ClassTimelineCard extends StatefulWidget {
  const _ClassTimelineCard({
    required this.cls,
    this.liveProgress,
    this.isCompleted = false,
    this.isMuted = false,
    this.onToggleMute,
  });

  final ClassSession cls;
  final double? liveProgress;
  final bool isCompleted;
  final bool isMuted;
  final VoidCallback? onToggleMute;

  @override
  State<_ClassTimelineCard> createState() => _ClassTimelineCardState();
}

class _ClassTimelineCardState extends State<_ClassTimelineCard> {
  bool _expanded = false;

  String _calcDuration(String start, String end) {
    final sp = start.split(':');
    final ep = end.split(':');
    if (sp.length != 2 || ep.length != 2) return '';
    final s = (int.tryParse(sp[0]) ?? 0) * 60 + (int.tryParse(sp[1]) ?? 0);
    final e = (int.tryParse(ep[0]) ?? 0) * 60 + (int.tryParse(ep[1]) ?? 0);
    if (e <= s) return '';
    final diff = e - s;
    final h = diff ~/ 60;
    final m = diff % 60;
    if (h == 0) return '$m min';
    if (m == 0) return '${h}h';
    return '${h}h ${m}m';
  }

  @override
  Widget build(BuildContext context) {
    final cls = widget.cls;
    final isLab = cls.classType.toLowerCase() == 'lab';
    final isLive = widget.liveProgress != null;
    final isDone = widget.isCompleted;
    final durText = _calcDuration(cls.startTime, cls.endTime);

    final barColor = isLive
        ? AppTheme.accent
        : isDone
            ? AppTheme.green.withValues(alpha: 0.72)
            : (isLab ? AppTheme.gold : AppTheme.accent.withValues(alpha: 0.65));

    final cardTint = isDone ? (AppTheme.isDark(context) ? const Color(0x1810B981) : const Color(0x0D10B981)) : null;

    return GlassCard(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      borderRadius: 18,
      tintColor: cardTint,
      borderColor: isLive ? AppTheme.accent : (isDone ? AppTheme.green.withValues(alpha: 0.25) : null),
      onTap: () => setState(() => _expanded = !_expanded),
      child: AnimatedSize(
        duration: AppFeedback.duration(context, 240),
        curve: Curves.easeOutCubic,
        alignment: Alignment.topCenter,
        child: Column(
          children: [
            Row(
              children: [
                Container(
                  width: 4,
                  height: 44,
                  decoration: BoxDecoration(
                    color: barColor,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                const SizedBox(width: 12),
                SizedBox(
                  width: 74,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        cls.startDisplay,
                        style: TextStyle(
                          fontSize: 12.2,
                          fontWeight: FontWeight.w800,
                          color: isDone ? AppTheme.inkMuted(context) : AppTheme.accent,
                        ),
                      ),
                      Text(cls.endDisplay, style: TextStyle(fontSize: 11.2, color: AppTheme.inkMuted(context))),
                    ],
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        cls.subject,
                        style: TextStyle(
                          fontSize: 14.8,
                          fontWeight: FontWeight.w700,
                          color: isDone ? AppTheme.inkMuted(context) : AppTheme.inkPrimary(context),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${cls.classroom.isNotEmpty ? cls.classroom : "As assigned"}${durText.isNotEmpty ? " · $durText" : ""}',
                        style: TextStyle(fontSize: 11.8, color: AppTheme.inkMuted(context)),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 4),
                StatusBadge(
                  label: isLive ? 'LIVE' : (isDone ? 'DONE' : cls.classType.toUpperCase()),
                  color: isLive
                      ? Colors.white
                      : isDone
                          ? AppTheme.green
                          : (isLab ? AppTheme.amber : AppTheme.accent),
                  background: isLive
                      ? AppTheme.accent
                      : isDone
                          ? AppTheme.greenSoft
                          : (isLab ? AppTheme.goldSoft : AppTheme.accentSoft),
                ),
                AnimatedRotation(
                  duration: AppFeedback.duration(context, 200),
                  turns: _expanded ? 0.5 : 0.0,
                  child: Icon(Icons.keyboard_arrow_down_rounded, size: 18, color: AppTheme.inkMuted(context)),
                ),
              ],
            ),
            if (isLive) ...[
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(99),
                child: LinearProgressIndicator(
                  value: widget.liveProgress,
                  minHeight: 5,
                  backgroundColor: AppTheme.accentSoft,
                  valueColor: AlwaysStoppedAnimation<Color>(AppTheme.accent),
                ),
              ),
            ],
            if (_expanded) ...[
              const SizedBox(height: 12),
              const Divider(height: 1),
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerLeft,
                child: Wrap(
                  spacing: 14,
                  runSpacing: 6,
                  children: [
                    _DetailItem(icon: Icons.schedule_rounded, text: '${cls.startDisplay} – ${cls.endDisplay}${durText.isNotEmpty ? " ($durText)" : ""}'),
                    if (cls.classroom.isNotEmpty) _DetailItem(icon: Icons.room_outlined, text: cls.classroom),
                    if (cls.faculty.isNotEmpty) _DetailItem(icon: Icons.person_outline_rounded, text: cls.faculty),
                    if (cls.subjectCode.isNotEmpty) _DetailItem(icon: Icons.tag_rounded, text: cls.subjectCode),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  OutlinedButton.icon(
                    onPressed: () {
                      AppFeedback.tap();
                      showVenueDetailSheet(context, cls);
                    },
                    style: OutlinedButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    ),
                    icon: const Icon(Icons.info_outline_rounded, size: 15),
                    label: const Text('Venue Details', style: TextStyle(fontSize: 12)),
                  ),
                  if (widget.onToggleMute != null && !cls.isFree && cls.classType != 'break') ...[
                    const SizedBox(width: 8),
                    TextButton.icon(
                      onPressed: () {
                        AppFeedback.selection();
                        widget.onToggleMute!();
                      },
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        foregroundColor: widget.isMuted ? AppTheme.amber : AppTheme.accent,
                      ),
                      icon: Icon(
                        widget.isMuted ? Icons.notifications_off_outlined : Icons.notifications_active_outlined,
                        size: 16,
                      ),
                      label: Text(
                        widget.isMuted ? 'Muted' : 'Alert On',
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _DetailItem extends StatelessWidget {
  const _DetailItem({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: AppTheme.accent),
        const SizedBox(width: 4),
        Text(
          text,
          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppTheme.inkPrimary(context)),
        ),
      ],
    );
  }
}
