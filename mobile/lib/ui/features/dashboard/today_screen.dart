import 'package:flutter/material.dart';

import '../../../data/models/timetable_models.dart';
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
  final VoidCallback? onGoMonthly;
  final VoidCallback? onOpenProfile;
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
          // Clean Top Header: Greeting + Round Profile Avatar
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      dashboard?.today.dayName.isNotEmpty == true
                          ? '${dashboard!.today.dayName.toUpperCase()} · ${dashboard!.today.date}'
                          : 'GVN · IST',
                      style: const TextStyle(
                        fontSize: 11.2,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.9,
                        color: AppTheme.textMuted,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Hi, $firstName',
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
              ProfileAvatarButton(
                name: user?.name ?? 'S',
                isSuperAdmin: user?.isSuperAdmin ?? false,
                isAdmin: user?.isAdmin ?? false,
                onTap: onOpenProfile ?? onGoSettings,
              ),
            ],
          ),
          const SizedBox(height: 14),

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

          if (!hasTimetable) ...[
            const SizedBox(height: 20),
            GlassCard(
              gradient: AppTheme.heroGradient,
              padding: const EdgeInsets.all(26),
              child: Column(
                children: [
                  Container(
                    width: 58,
                    height: 58,
                    decoration: BoxDecoration(
                      color: const Color(0x26FFFFFF),
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: const Icon(Icons.upload_file_rounded, color: Colors.white, size: 28),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Upload Timetable',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: Colors.white),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'PDF · Excel (.xlsx) · CSV',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 13, color: Color(0xCCFFFFFF)),
                  ),
                  const SizedBox(height: 18),
                  FilledButton.icon(
                    onPressed: onGoUpload,
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: AppTheme.midnight,
                    ),
                    icon: const Icon(Icons.upload_rounded),
                    label: const Text('Choose File'),
                  ),
                ],
              ),
            ),
          ] else ...[
            // Next Class Hero Card (tap for venue details)
            GlassCard(
              gradient: AppTheme.heroGradient,
              padding: const EdgeInsets.all(20),
              borderRadius: 24,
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
                        label: dashboard!.nextClass != null ? 'UP NEXT' : 'DONE',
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
                  const SizedBox(height: 14),
                  if (dashboard!.nextClass != null) ...[
                    Text(
                      dashboard!.nextClass!.subject,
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
                const SizedBox(width: 8),
                Expanded(
                  child: _QuickActionChip(
                    icon: Icons.upload_file_rounded,
                    label: 'Upload',
                    onTap: onGoUpload,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Compact KPI Row
            Row(
              children: [
                Expanded(child: _KpiTile(label: 'Today', value: '${dashboard!.totalClassesToday}', accent: AppTheme.accent)),
                const SizedBox(width: 10),
                Expanded(child: _KpiTile(label: 'Breaks', value: '${dashboard!.freePeriodsToday}', accent: AppTheme.green)),
                const SizedBox(width: 10),
                Expanded(child: _KpiTile(label: 'Version', value: 'v${dashboard!.timetableVersion}', accent: AppTheme.midnight)),
              ],
            ),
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
                child: Text(
                  'Holiday: ${dashboard!.today.holidayTitle.isNotEmpty ? dashboard!.today.holidayTitle : "No classes"}',
                  style: const TextStyle(fontWeight: FontWeight.w700, color: AppTheme.amber),
                ),
              )
            else if (dashboard!.today.classes.isEmpty)
              const GlassCard(
                child: Text('No classes today.', style: TextStyle(color: AppTheme.textSecondary)),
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
            style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: AppTheme.textPrimary),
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
  const _ClassTimelineCard({required this.cls});
  final ClassSession cls;

  @override
  Widget build(BuildContext context) {
    final isLab = cls.classType.toLowerCase() == 'lab';
    return GlassCard(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      borderRadius: 18,
      onTap: () => showVenueDetailSheet(context, cls),
      child: Row(
        children: [
          Container(
            width: 4,
            height: 44,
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
                const SizedBox(height: 2),
                Text(
                  '${cls.classroom.isNotEmpty ? cls.classroom : "As assigned"}${cls.faculty.isNotEmpty ? " · ${cls.faculty}" : ""}',
                  style: const TextStyle(fontSize: 12, color: AppTheme.textMuted),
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
