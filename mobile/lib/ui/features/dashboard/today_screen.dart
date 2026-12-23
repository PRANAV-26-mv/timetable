import 'package:flutter/material.dart';

import '../../../data/models/timetable_models.dart';
import '../../core/glass_widgets.dart';
import '../../core/theme.dart';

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
  });

  final UserProfile? user;
  final DashboardData? dashboard;
  final bool isOffline;
  final int scheduledAlarmCount;
  final Future<void> Function() onRefresh;
  final VoidCallback onGoUpload;
  final VoidCallback onGoSettings;

  @override
  Widget build(BuildContext context) {
    final firstName = (user?.name ?? 'Student').split(' ').first;
    final hasTimetable = dashboard != null && dashboard!.timetableVersion > 0;

    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 110),
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      dashboard?.today.dayName.isNotEmpty == true
                          ? '${dashboard!.today.dayName} · ${dashboard!.today.date}'
                          : 'Asia/Kolkata (IST)',
                      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: AppTheme.textMuted),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Hello, $firstName',
                      style: const TextStyle(fontSize: 27, fontWeight: FontWeight.w800, letterSpacing: -0.6, color: AppTheme.textPrimary),
                    ),
                  ],
                ),
              ),
              IconButton.filledTonal(
                onPressed: onGoSettings,
                icon: const Icon(Icons.notifications_active_outlined),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (isOffline)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: GlassCard(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                tintColor: AppTheme.amberSoft,
                borderRadius: 14,
                child: const Row(
                  children: [
                    Icon(Icons.cloud_off_rounded, size: 18, color: AppTheme.amber),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Offline mode — showing cached schedule. Local alarms remain active.',
                        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: AppTheme.amber),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          if (!hasTimetable) ...[
            const SizedBox(height: 36),
            GlassCard(
              padding: const EdgeInsets.all(28),
              child: Column(
                children: [
                  Container(
                    width: 60,
                    height: 60,
                    decoration: BoxDecoration(
                      color: AppTheme.accentSoft,
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: const Icon(Icons.upload_file_rounded, color: AppTheme.accent, size: 30),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Upload your timetable PDF',
                    style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Upload once to extract classes, sync with the cloud backend, and schedule exact daily alarms + WhatsApp/SMS alerts.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 13.5, color: AppTheme.textSecondary, height: 1.45),
                  ),
                  const SizedBox(height: 20),
                  FilledButton.icon(
                    onPressed: onGoUpload,
                    icon: const Icon(Icons.picture_as_pdf_rounded),
                    label: const Text('Upload Timetable PDF'),
                  ),
                ],
              ),
            ),
          ] else ...[
            // Next Upcoming Class Hero
            GlassCard(
              tintColor: const Color(0xE6EFF6FF),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      StatusBadge(
                        label: dashboard!.nextClass != null ? 'Up Next' : 'All Clear',
                        color: dashboard!.nextClass != null ? AppTheme.accent : AppTheme.green,
                        background: dashboard!.nextClass != null ? AppTheme.accentSoft : AppTheme.greenSoft,
                        icon: dashboard!.nextClass != null ? Icons.schedule_rounded : Icons.check_circle_outline_rounded,
                      ),
                      StatusBadge(
                        label: '$scheduledAlarmCount alarms set',
                        color: AppTheme.green,
                        background: AppTheme.greenSoft,
                        icon: Icons.alarm_on_rounded,
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (dashboard!.nextClass != null) ...[
                    Text(
                      dashboard!.nextClass!.subject,
                      style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800, letterSpacing: -0.4),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${dashboard!.nextClass!.startDisplay} – ${dashboard!.nextClass!.endDisplay}  ·  ${dashboard!.nextClass!.classroom.isNotEmpty ? dashboard!.nextClass!.classroom : "As assigned"}',
                      style: const TextStyle(fontSize: 13.5, color: AppTheme.textSecondary, fontWeight: FontWeight.w500),
                    ),
                  ] else ...[
                    const Text(
                      'No remaining classes today',
                      style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      dashboard!.today.isHoliday
                          ? 'Holiday: ${dashboard!.today.holidayTitle}'
                          : 'Review tomorrow’s schedule below or enjoy your free time.',
                      style: const TextStyle(fontSize: 13.5, color: AppTheme.textSecondary),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 14),

            // KPI Metrics Row
            Row(
              children: [
                Expanded(
                  child: _KpiTile(
                    label: 'Today',
                    value: '${dashboard!.totalClassesToday}',
                    sub: 'classes',
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _KpiTile(
                    label: 'Breaks',
                    value: '${dashboard!.freePeriodsToday}',
                    sub: 'free slots',
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _KpiTile(
                    label: 'Version',
                    value: 'v${dashboard!.timetableVersion}',
                    sub: '${dashboard!.totalSubjects} subj.',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),

            // Today's Schedule List
            const Text('Today’s Schedule', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
            const SizedBox(height: 10),
            if (dashboard!.today.isHoliday && !dashboard!.today.isSpecialWorkingDay)
              GlassCard(
                tintColor: AppTheme.amberSoft,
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
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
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

class _KpiTile extends StatelessWidget {
  const _KpiTile({required this.label, required this.value, required this.sub});
  final String label;
  final String value;
  final String sub;

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      borderRadius: 18,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: AppTheme.textMuted)),
          const SizedBox(height: 2),
          Text(value, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, letterSpacing: -0.5)),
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
      child: Row(
        children: [
          Container(
            width: 4,
            height: 44,
            decoration: BoxDecoration(
              color: isLab ? AppTheme.accent : AppTheme.green,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          const SizedBox(width: 12),
          SizedBox(
            width: 78,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(cls.startDisplay, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppTheme.accent)),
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
                  style: const TextStyle(fontSize: 12.5, color: AppTheme.textMuted),
                ),
              ],
            ),
          ),
          StatusBadge(
            label: cls.classType.toUpperCase(),
            color: isLab ? AppTheme.accent : AppTheme.textSecondary,
            background: isLab ? AppTheme.accentSoft : const Color(0x100F172A),
          ),
        ],
      ),
    );
  }
}
