import 'package:flutter/material.dart';

import '../../../data/models/timetable_models.dart';
import '../../core/glass_widgets.dart';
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
    this.reminders = const [],
    this.onAddReminder,
    this.onToggleReminder,
    this.onDeleteReminder,
  });

  final UserProfile? user;
  final DashboardData? dashboard;
  final bool isOffline;
  final int scheduledAlarmCount;
  final Future<void> Function() onRefresh;
  final VoidCallback onGoUpload;
  final VoidCallback onGoSettings;
  final List<CustomReminderItem> reminders;
  final VoidCallback? onAddReminder;
  final void Function(CustomReminderItem item, bool active)? onToggleReminder;
  final void Function(CustomReminderItem item)? onDeleteReminder;

  @override
  Widget build(BuildContext context) {
    final firstName = (user?.name ?? 'Student').split(' ').first;
    final hasTimetable = dashboard != null && dashboard!.timetableVersion > 0;
    final isGlobalPaused = user?.globalServicePaused == true;
    final isUserPaused = user?.servicePaused == true;
    final isPaused = isGlobalPaused || isUserPaused;

    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 118),
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      dashboard?.today.dayName.isNotEmpty == true
                          ? '${dashboard!.today.dayName.toUpperCase()} · ${dashboard!.today.date}'
                          : 'SMART TIMETABLE · IST',
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.9,
                        color: AppTheme.textMuted,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Hello, $firstName',
                      style: const TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.7,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                  ],
                ),
              ),
              if (onAddReminder != null) ...[
                Container(
                  decoration: BoxDecoration(
                    color: AppTheme.surface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppTheme.border),
                  ),
                  child: IconButton(
                    tooltip: 'Add Reminder (Extra Class / Daily)',
                    onPressed: onAddReminder,
                    icon: const Icon(Icons.add_alarm_rounded, color: AppTheme.accent),
                  ),
                ),
                const SizedBox(width: 8),
              ],
              Container(
                decoration: BoxDecoration(
                  color: AppTheme.surface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppTheme.border),
                ),
                child: IconButton(
                  tooltip: 'Virtual Timetable Card',
                  onPressed: () {
                    if (user != null) {
                      showVirtualCardSheet(
                        context,
                        user: user!,
                        dashboard: dashboard,
                        scheduledAlarmCount: scheduledAlarmCount,
                      );
                    }
                  },
                  icon: const Icon(Icons.credit_card_rounded, color: AppTheme.midnight),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                decoration: BoxDecoration(
                  color: AppTheme.surface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppTheme.border),
                ),
                child: IconButton(
                  tooltip: 'Notification Settings',
                  onPressed: onGoSettings,
                  icon: const Icon(Icons.notifications_active_outlined, color: AppTheme.midnight),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (isPaused)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: GlassCard(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                tintColor: AppTheme.redSoft,
                borderColor: const Color(0x33DC2626),
                borderRadius: 14,
                child: Row(
                  children: [
                    const Icon(Icons.pause_circle_rounded, size: 19, color: AppTheme.red),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        isGlobalPaused
                            ? 'Global service is STOPPED by Super Admin — all notifications & alarms paused.'
                            : 'Notification service is STOPPED for your account by Super Admin.',
                        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppTheme.red),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          if (isOffline)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: GlassCard(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                tintColor: AppTheme.amberSoft,
                borderColor: const Color(0x33D97706),
                borderRadius: 14,
                child: const Row(
                  children: [
                    Icon(Icons.cloud_off_rounded, size: 18, color: AppTheme.amber),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Offline mode — showing saved schedule. Alarms stay active.',
                        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: AppTheme.amber),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          if (!hasTimetable) ...[
            const SizedBox(height: 28),
            GlassCard(
              gradient: AppTheme.heroGradient,
              padding: const EdgeInsets.all(28),
              child: Column(
                children: [
                  Container(
                    width: 62,
                    height: 62,
                    decoration: BoxDecoration(
                      color: const Color(0x26FFFFFF),
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: const Icon(Icons.upload_file_rounded, color: Colors.white, size: 30),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Upload your timetable once',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: Colors.white),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Supports PDF, Excel (.xlsx) & CSV. Get exact alarms, class-start alerts, and daily WhatsApp/SMS schedules automatically.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 13.5, color: Color(0xCCFFFFFF), height: 1.45),
                  ),
                  const SizedBox(height: 22),
                  FilledButton.icon(
                    onPressed: onGoUpload,
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: AppTheme.midnight,
                    ),
                    icon: const Icon(Icons.upload_rounded),
                    label: const Text('Upload Timetable'),
                  ),
                ],
              ),
            ),
          ] else ...[
            // Midnight Obsidian -> Electric Sapphire Hero Card (tap for venue details!)
            GlassCard(
              gradient: AppTheme.heroGradient,
              padding: const EdgeInsets.all(22),
              borderRadius: 26,
              onTap: dashboard!.nextClass != null
                  ? () => showVenueDetailSheet(context, dashboard!.nextClass!)
                  : (user != null
                      ? () => showVirtualCardSheet(
                            context,
                            user: user!,
                            dashboard: dashboard,
                            scheduledAlarmCount: scheduledAlarmCount,
                          )
                      : null),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      StatusBadge(
                        label: dashboard!.nextClass != null ? 'UP NEXT' : 'ALL CLEAR',
                        color: Colors.white,
                        background: const Color(0x28FFFFFF),
                        icon: dashboard!.nextClass != null ? Icons.bolt_rounded : Icons.check_circle_rounded,
                      ),
                      StatusBadge(
                        label: '$scheduledAlarmCount alarms',
                        color: const Color(0xFFA7F3D0),
                        background: const Color(0x22059669),
                        icon: Icons.alarm_on_rounded,
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  if (dashboard!.nextClass != null) ...[
                    Text(
                      dashboard!.nextClass!.subject,
                      style: const TextStyle(
                        fontSize: 23,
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
                          text: '${dashboard!.nextClass!.startDisplay} – ${dashboard!.nextClass!.endDisplay}',
                        ),
                        _HeroMeta(
                          icon: Icons.room_outlined,
                          text: dashboard!.nextClass!.classroom.isNotEmpty
                              ? dashboard!.nextClass!.classroom
                              : 'As assigned',
                        ),
                        if (dashboard!.nextClass!.faculty.isNotEmpty)
                          _HeroMeta(
                            icon: Icons.person_outline_rounded,
                            text: dashboard!.nextClass!.faculty,
                          ),
                      ],
                    ),
                  ] else ...[
                    const Text(
                      'No remaining classes today',
                      style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800, color: Colors.white),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      dashboard!.today.isHoliday
                          ? 'Holiday: ${dashboard!.today.holidayTitle}'
                          : 'You’re done for today. Preview tomorrow below.',
                      style: const TextStyle(fontSize: 13.5, color: Color(0xCCFFFFFF)),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 14),

            // KPI Metrics Row
            Row(
              children: [
                Expanded(child: _KpiTile(label: 'Today', value: '${dashboard!.totalClassesToday}', sub: 'classes', accent: AppTheme.accent)),
                const SizedBox(width: 10),
                Expanded(child: _KpiTile(label: 'Breaks', value: '${dashboard!.freePeriodsToday}', sub: 'free slots', accent: AppTheme.green)),
                const SizedBox(width: 10),
                Expanded(child: _KpiTile(label: 'Version', value: 'v${dashboard!.timetableVersion}', sub: '${dashboard!.totalSubjects} subj.', accent: AppTheme.midnight)),
              ],
            ),
            const SizedBox(height: 20),

            // Premium Virtual Card shortcut strip
            GlassCard(
              padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
              borderRadius: 18,
              gradient: AppTheme.cardGradientDark,
              borderColor: const Color(0x4099F6E4),
              onTap: user != null
                  ? () => showVirtualCardSheet(
                        context,
                        user: user!,
                        dashboard: dashboard,
                        scheduledAlarmCount: scheduledAlarmCount,
                      )
                  : null,
              child: const Row(
                children: [
                  Icon(Icons.badge_rounded, color: Color(0xFFF5C76B), size: 22),
                  SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Open GVN Virtual Card',
                          style: TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.w700),
                        ),
                        Text(
                          'Tap to view your 3D flippable schedule pass',
                          style: TextStyle(color: Color(0xBB99F6E4), fontSize: 11.2),
                        ),
                      ],
                    ),
                  ),
                  Icon(Icons.chevron_right_rounded, color: Color(0xCCFFFFFF)),
                ],
              ),
            ),
            const SizedBox(height: 18),

            // Custom Reminders (Extra Class / Daily / Specific Date & Time)
            if (onAddReminder != null) ...[
              CustomRemindersSection(
                reminders: reminders,
                onAdd: onAddReminder!,
                onToggle: onToggleReminder ?? (_, _) {},
                onDelete: onDeleteReminder ?? (_) {},
              ),
              const SizedBox(height: 18),
            ],

            // Today's Schedule List
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Today’s Schedule', style: TextStyle(fontSize: 17.5, fontWeight: FontWeight.w800)),
                Text(
                  '${dashboard!.today.classes.length} session(s)',
                  style: const TextStyle(fontSize: 12.5, color: AppTheme.textMuted, fontWeight: FontWeight.w600),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (dashboard!.today.isHoliday && !dashboard!.today.isSpecialWorkingDay)
              GlassCard(
                tintColor: AppTheme.amberSoft,
                borderColor: const Color(0x33D97706),
                child: Text(
                  'Holiday today: ${dashboard!.today.holidayTitle.isNotEmpty ? dashboard!.today.holidayTitle : "No classes scheduled"}.',
                  style: const TextStyle(fontWeight: FontWeight.w600, color: AppTheme.amber),
                ),
              )
            else if (dashboard!.today.classes.isEmpty)
              const GlassCard(
                child: Text('No classes scheduled today. Enjoy your day!', style: TextStyle(color: AppTheme.textSecondary)),
              )
            else
              ...dashboard!.today.classes.map((c) => _ClassTimelineCard(cls: c)),

            const SizedBox(height: 18),
            Text(
              'Tomorrow · ${dashboard!.tomorrow.dayName}',
              style: const TextStyle(fontSize: 17.5, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 10),
            if (dashboard!.tomorrow.classes.isEmpty)
              const GlassCard(
                child: Text('No scheduled classes tomorrow.', style: TextStyle(color: AppTheme.textSecondary)),
              )
            else
              GlassCard(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                child: Column(
                  children: dashboard!.tomorrow.classes.take(6).map((c) {
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 78,
                            child: Text(
                              c.startDisplay,
                              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppTheme.accent),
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
  const _KpiTile({required this.label, required this.value, required this.sub, required this.accent});
  final String label;
  final String value;
  final String sub;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      borderRadius: 18,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: AppTheme.textMuted)),
          const SizedBox(height: 3),
          Text(value, style: TextStyle(fontSize: 23, fontWeight: FontWeight.w800, letterSpacing: -0.6, color: accent)),
          Text(sub, style: const TextStyle(fontSize: 11.5, color: AppTheme.textSecondary)),
        ],
      ),
    );
  }
}

class _ClassTimelineCard extends StatelessWidget {
  const _ClassTimelineCard({required this.cls});
  final ClassSession cls;

  @override
  Widget build(BuildContext context) {
    final isLab = cls.classType.toLowerCase() == 'lab';
    return GlassCard(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(15),
      borderRadius: 18,
      onTap: () => showVenueDetailSheet(context, cls),
      child: Row(
        children: [
          Container(
            width: 4,
            height: 46,
            decoration: BoxDecoration(
              color: isLab ? AppTheme.gold : AppTheme.accent,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          const SizedBox(width: 12),
          SizedBox(
            width: 78,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(cls.startDisplay, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: AppTheme.accent)),
                Text(cls.endDisplay, style: const TextStyle(fontSize: 11.5, color: AppTheme.textMuted)),
              ],
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(cls.subject, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                const SizedBox(height: 3),
                Text(
                  '${cls.classroom.isNotEmpty ? cls.classroom : "As assigned"}${cls.faculty.isNotEmpty ? " · ${cls.faculty}" : ""}',
                  style: const TextStyle(fontSize: 12.2, color: AppTheme.textMuted),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          StatusBadge(
            label: cls.classType.toUpperCase(),
            color: isLab ? AppTheme.amber : AppTheme.accent,
            background: isLab ? AppTheme.goldSoft : AppTheme.accentSoft,
          ),
        ],
      ),
    );
  }
}
