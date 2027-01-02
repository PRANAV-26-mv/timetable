import 'package:flutter/material.dart';

import '../../../data/models/festival_garden_models.dart';
import '../../../data/models/timetable_models.dart';
import '../../../data/services/api_service.dart';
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

  ({ClassSession cls, bool ongoing, double progress, int minsLeft, int minsUntil})? _resolveLiveClass() {
    final classes = dashboard?.today.classes ?? [];
    if (classes.isEmpty) return null;
    final nowIst = DateTime.now().toUtc().add(const Duration(hours: 5, minutes: 30));
    final nowMin = nowIst.hour * 60 + nowIst.minute;

    int toMin(String hhmm) {
      final p = hhmm.split(':');
      if (p.length != 2) return -1;
      return (int.tryParse(p[0]) ?? 0) * 60 + (int.tryParse(p[1]) ?? 0);
    }

    for (final c in classes) {
      if (c.isFree || c.classType == 'break') continue;
      final s = toMin(c.startTime);
      final e = toMin(c.endTime);
      if (s < 0 || e <= s) continue;
      if (nowMin >= s && nowMin < e) {
        final prog = ((nowMin - s) / (e - s)).clamp(0.0, 1.0);
        return (cls: c, ongoing: true, progress: prog, minsLeft: e - nowMin, minsUntil: 0);
      }
      if (s > nowMin) {
        return (cls: c, ongoing: false, progress: 0.0, minsLeft: e - s, minsUntil: s - nowMin);
      }
    }
    return null;
  }

  String _fmtDurationMin(int mins) {
    if (mins < 60) return '${mins}m';
    final h = mins ~/ 60;
    final m = mins % 60;
    return m == 0 ? '${h}h' : '${h}h ${m}m';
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
    final nowMin = nowIst.hour * 60 + nowIst.minute;
    int done = 0;
    for (final c in classes) {
      final p = c.endTime.split(':');
      if (p.length == 2 && (int.tryParse(p[0]) ?? 0) * 60 + (int.tryParse(p[1]) ?? 0) <= nowMin) {
        done++;
      }
    }
    return (done: done, total: classes.length, ratio: (done / classes.length).clamp(0.0, 1.0));
  }

  double? _classLiveProgress(ClassSession c) {
    if (c.isFree || c.classType == 'break') return null;
    final nowIst = DateTime.now().toUtc().add(const Duration(hours: 5, minutes: 30));
    final nowMin = nowIst.hour * 60 + nowIst.minute;
    final sp = c.startTime.split(':');
    final ep = c.endTime.split(':');
    if (sp.length != 2 || ep.length != 2) return null;
    final s = (int.tryParse(sp[0]) ?? 0) * 60 + (int.tryParse(sp[1]) ?? 0);
    final e = (int.tryParse(ep[0]) ?? 0) * 60 + (int.tryParse(ep[1]) ?? 0);
    if (e <= s || nowMin < s || nowMin >= e) return null;
    return ((nowMin - s) / (e - s)).clamp(0.0, 1.0);
  }

  @override
  Widget build(BuildContext context) {
    final firstName = (user?.name ?? 'Student').split(' ').first;
    final hasTimetable = dashboard != null && dashboard!.timetableVersion > 0;
    final isSuperAdmin = user?.isSuperAdmin == true;
    final needsMessUpload = isSuperAdmin && messMenuItemCount == 0 && onUploadMessMenu != null;
    final isGlobalPaused = user?.globalServicePaused == true;
    final isUserPaused = user?.servicePaused == true;
    final isPaused = isGlobalPaused || isUserPaused;
    final live = _resolveLiveClass();
    final heroCls = live?.cls ?? dashboard?.nextClass;
    final greeting = _istGreeting();
    final dayProg = _dayProgress();

    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 118),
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
                            dashboard?.today.dayName.isNotEmpty == true
                                ? '${greeting.label} · ${dashboard!.today.dayName}'
                                : '${greeting.label} · IST',
                            style: TextStyle(
                              fontSize: 11.6,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.4,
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

          // FIRST on fresh login: prominent Upload Timetable card (moves to small pill once uploaded!)
          if (!hasTimetable) ...[
            GlassCard(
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
            const SizedBox(height: 12),
          ],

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
                                    label: live != null
                                        ? (live.ongoing
                                            ? 'LIVE · ${_fmtDurationMin(live.minsLeft)} left'
                                            : 'UP NEXT · in ${_fmtDurationMin(live.minsUntil)}')
                                        : (heroCls != null ? 'UP NEXT' : 'DONE'),
                                    color: live?.ongoing == true ? const Color(0xFFFEF08A) : Colors.white,
                                    background: live?.ongoing == true ? const Color(0x33F59E0B) : const Color(0x30FFFFFF),
                                    icon: live?.ongoing == true
                                        ? Icons.play_circle_filled_rounded
                                        : (heroCls != null ? Icons.bolt_rounded : Icons.check_circle_rounded),
                                  ),
                                  StatusBadge(
                                    label: '$scheduledAlarmCount alarms',
                                    color: const Color(0xFFA7F3D0),
                                    background: const Color(0x30059669),
                                    icon: Icons.alarm_on_rounded,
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
                                if (live != null && live.ongoing) ...[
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
                                  const SizedBox(height: 5),
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(
                                        '${(live.progress * 100).round()}% completed',
                                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xDDFFFFFF)),
                                      ),
                                      Text(
                                        'Ends ${heroCls.endDisplay}',
                                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFFFDE68A)),
                                      ),
                                    ],
                                  ),
                                ],
                              ] else ...[
                                const Text(
                                  'No classes left today',
                                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: Colors.white),
                                ),
                                if (dashboard!.today.isHoliday && dashboard!.today.holidayTitle.isNotEmpty) ...[
                                  const SizedBox(height: 4),
                                  Text(
                                    'Holiday: ${dashboard!.today.holidayTitle}',
                                    style: const TextStyle(fontSize: 13, color: Color(0xCCFFFFFF)),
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

            // One-Tap Quick Actions Row (Easy access to everything!)
            Row(
              children: [
                Expanded(
                  child: _QuickActionChip(
                    icon: Icons.credit_card_rounded,
                    label: 'Pass',
                    onTap: () {
                      if (user != null) {
                        showVirtualCardSheet(
                          context,
                          user: user!,
                          dashboard: dashboard,
                          scheduledAlarmCount: scheduledAlarmCount,
                        );
                      }
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _QuickActionChip(
                    icon: Icons.add_alarm_rounded,
                    label: 'Remind',
                    onTap: onAddReminder ?? onGoSettings,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _QuickActionChip(
                    icon: Icons.calendar_month_rounded,
                    label: 'Month',
                    onTap: onGoMonthly ?? onRefresh,
                  ),
                ),
                if (garden != null && garden!.enabled && onOpenGarden != null) ...[
                  const SizedBox(width: 8),
                  Expanded(
                    child: _QuickActionChip(
                      icon: Icons.park_rounded,
                      label: 'Garden',
                      onTap: onOpenGarden!,
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 12),

            // Compact KPI Row + Daily Completion Live Progress Bar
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
              const SizedBox(height: 10),
              GlassCard(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                borderRadius: 16,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Day Progress',
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppTheme.inkPrimary(context)),
                        ),
                        Text(
                          '${dayProg.done}/${dayProg.total} done · ${(dayProg.ratio * 100).round()}%',
                          style: TextStyle(fontSize: 11.8, fontWeight: FontWeight.w800, color: AppTheme.accent),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(99),
                      child: TweenAnimationBuilder<double>(
                        tween: Tween<double>(begin: 0, end: dayProg.ratio),
                        duration: const Duration(milliseconds: 550),
                        curve: Curves.easeOutCubic,
                        builder: (_, val, _) => LinearProgressIndicator(
                          value: val,
                          minHeight: 7,
                          backgroundColor: AppTheme.accentSoft,
                          valueColor: AlwaysStoppedAnimation<Color>(AppTheme.accent),
                        ),
                      ),
                    ),
                  ],
                ),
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
              ...dashboard!.today.classes.map((c) => _ClassTimelineCard(cls: c, liveProgress: _classLiveProgress(c))),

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

          // Small tucked upload pills shown neatly AFTER files are already uploaded
          if (hasTimetable || (isSuperAdmin && messMenuItemCount > 0 && onUploadMessMenu != null)) ...[
            const SizedBox(height: 18),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: [
                if (hasTimetable)
                  _CompactUploadPill(
                    icon: Icons.upload_file_rounded,
                    label: 'Update Timetable',
                    onTap: onGoUpload,
                  ),
                if (isSuperAdmin && messMenuItemCount > 0 && onUploadMessMenu != null)
                  _CompactUploadPill(
                    icon: Icons.restaurant_menu_rounded,
                    label: 'Update Menu',
                    onTap: onUploadMessMenu!,
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _CompactUploadPill extends StatelessWidget {
  const _CompactUploadPill({required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      onTap: onTap,
      borderRadius: 999,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: AppTheme.inkMuted(context)),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: AppTheme.inkMuted(context),
            ),
          ),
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

class _ClassTimelineCard extends StatelessWidget {
  const _ClassTimelineCard({required this.cls, this.liveProgress});
  final ClassSession cls;
  final double? liveProgress;

  @override
  Widget build(BuildContext context) {
    final isLab = cls.classType.toLowerCase() == 'lab';
    final isLive = liveProgress != null;
    return GlassCard(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      borderRadius: 18,
      borderColor: isLive ? AppTheme.accent : null,
      onTap: () => showVenueDetailSheet(context, cls),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 4,
                height: 44,
                decoration: BoxDecoration(
                  color: isLive ? AppTheme.accent : (isLab ? AppTheme.gold : AppTheme.accent.withValues(alpha: 0.72)),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              const SizedBox(width: 12),
              SizedBox(
                width: 78,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(cls.startDisplay, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: AppTheme.accent)),
                    Text(cls.endDisplay, style: TextStyle(fontSize: 11.5, color: AppTheme.inkMuted(context))),
                  ],
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(cls.subject, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppTheme.inkPrimary(context))),
                    const SizedBox(height: 2),
                    Text(
                      '${cls.classroom.isNotEmpty ? cls.classroom : "As assigned"}${cls.faculty.isNotEmpty ? " · ${cls.faculty}" : ""}',
                      style: TextStyle(fontSize: 12, color: AppTheme.inkMuted(context)),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              StatusBadge(
                label: isLive ? 'LIVE' : cls.classType.toUpperCase(),
                color: isLive ? Colors.white : (isLab ? AppTheme.amber : AppTheme.accent),
                background: isLive ? AppTheme.accent : (isLab ? AppTheme.goldSoft : AppTheme.accentSoft),
              ),
            ],
          ),
          if (isLive) ...[
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: LinearProgressIndicator(
                value: liveProgress,
                minHeight: 5,
                backgroundColor: AppTheme.accentSoft,
                valueColor: AlwaysStoppedAnimation<Color>(AppTheme.accent),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
