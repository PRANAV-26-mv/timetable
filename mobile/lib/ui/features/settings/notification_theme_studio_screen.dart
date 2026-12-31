import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../data/models/notification_studio_models.dart';
import '../../../data/models/timetable_models.dart';
import '../../../data/services/api_service.dart';
import '../../../data/services/notification_service.dart';
import '../../core/glass_widgets.dart';
import '../../core/theme.dart';

/// Premium Notification Theme Studio with live preview across all 8 themes
/// and all 10 typed notification card designs, custom accent swatches,
/// sound/vibration profiles, quiet hours, lock-screen privacy, and real
/// native Kotlin RemoteViews lock-screen test button.
class NotificationThemeStudioScreen extends StatefulWidget {
  const NotificationThemeStudioScreen({
    super.key,
    required this.api,
    this.dashboard,
    this.isSuperAdmin = false,
  });

  final ApiService api;
  final DashboardData? dashboard;
  final bool isSuperAdmin;

  @override
  State<NotificationThemeStudioScreen> createState() => _NotificationThemeStudioScreenState();
}

class _NotificationThemeStudioScreenState extends State<NotificationThemeStudioScreen> {
  NotificationStudioPrefs _prefs = const NotificationStudioPrefs();
  NotifCardType _previewType = NotifCardType.ongoingClass;
  bool _loading = true;
  bool _sending = false;
  bool _lockedByAdmin = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final local = await NotificationStudioPrefs.load();
    bool locked = false;
    NotificationStudioPrefs effective = local;
    try {
      final policy = await widget.api.fetchNotificationStudioPolicy();
      final allowOverride = policy['allow_user_theme_override'] as bool? ?? true;
      if (!allowOverride && !widget.isSuperAdmin) {
        locked = true;
        effective = NotificationStudioPrefs.fromJson(policy);
      }
    } catch (_) {}
    if (mounted) {
      setState(() {
        _prefs = effective;
        _lockedByAdmin = locked;
        _loading = false;
      });
    }
  }

  Future<void> _update(NotificationStudioPrefs next) async {
    setState(() => _prefs = next);
    await next.save();
  }

  Future<void> _pickQuietTime(bool isStart) async {
    final raw = isStart ? _prefs.quietStart : _prefs.quietEnd;
    final p = raw.split(':');
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: int.tryParse(p.isNotEmpty ? p[0] : '22') ?? 22,
        minute: int.tryParse(p.length > 1 ? p[1] : '30') ?? 30,
      ),
    );
    if (picked == null) return;
    final hhmm = '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
    await _update(isStart ? _prefs.copyWith(quietStart: hhmm) : _prefs.copyWith(quietEnd: hhmm));
  }

  Future<void> _sendLivePreview() async {
    HapticFeedback.mediumImpact();
    setState(() => _sending = true);
    try {
      final ok = await NotificationService.instance.showRichPreview(
        prefs: _prefs,
        type: _previewType,
        dashboard: widget.dashboard,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              ok
                  ? 'Live ${_previewType.label} card sent to your notification panel!'
                  : 'Enable notification permission to preview outside the app.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = _prefs.theme;
    final accent = _prefs.accentColor;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Notification Theme Studio'),
      ),
      body: LiquidBackground(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.fromLTRB(18, 8, 18, 40),
                children: [
                  if (_lockedByAdmin)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: GlassCard(
                        tintColor: AppTheme.amberSoft,
                        padding: const EdgeInsets.all(12),
                        borderRadius: 14,
                        child: const Text(
                          'Theme defaults are currently locked by Super Admin.',
                          style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppTheme.amber),
                        ),
                      ),
                    ),

                  // 1. Live Preview Card
                  const Text('LIVE PREVIEW', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1.0, color: AppTheme.textMuted)),
                  const SizedBox(height: 8),
                  _LiveNotifPreviewCard(
                    theme: t,
                    accent: accent,
                    type: _previewType,
                    showCountdown: _prefs.showCountdown,
                    showProgress: _prefs.showProgressBar,
                    showNext: _prefs.showNextClass,
                  ),
                  const SizedBox(height: 10),

                  // Card Type Switcher (10 distinct designs)
                  SizedBox(
                    height: 36,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: NotifCardType.values.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 6),
                      itemBuilder: (_, i) {
                        final ct = NotifCardType.values[i];
                        final sel = ct == _previewType;
                        return ChoiceChip(
                          avatar: Icon(ct.icon, size: 15, color: sel ? Colors.white : ct.color),
                          label: Text(ct.label, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: sel ? Colors.white : AppTheme.inkPrimary(context))),
                          selected: sel,
                          selectedColor: ct.color,
                          onSelected: (_) {
                            HapticFeedback.selectionClick();
                            setState(() => _previewType = ct);
                          },
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 12),

                  FilledButton.icon(
                    onPressed: _sending ? null : _sendLivePreview,
                    style: FilledButton.styleFrom(backgroundColor: accent),
                    icon: _sending
                        ? const SizedBox(width: 17, height: 17, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                        : const Icon(Icons.notifications_active_rounded, size: 19),
                    label: const Text('Send Live Lock-Screen Preview'),
                  ),
                  const SizedBox(height: 18),

                  // 2. Notification Themes (8 presets)
                  GlassCard(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Card Theme', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                        const SizedBox(height: 10),
                        GridView.count(
                          crossAxisCount: 2,
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          mainAxisSpacing: 8,
                          crossAxisSpacing: 8,
                          childAspectRatio: 2.8,
                          children: NotifThemeId.values.map((item) {
                            final active = _prefs.themeId == item.id;
                            return InkWell(
                              borderRadius: BorderRadius.circular(12),
                              onTap: _lockedByAdmin
                                  ? null
                                  : () {
                                      HapticFeedback.selectionClick();
                                      _update(_prefs.copyWith(themeId: item.id));
                                    },
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 180),
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                decoration: BoxDecoration(
                                  color: item.cardBg,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: active ? accent : const Color(0x33888888),
                                    width: active ? 2.4 : 1.0,
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 10,
                                      height: 10,
                                      decoration: BoxDecoration(color: item.defaultAccent, shape: BoxShape.circle),
                                    ),
                                    const SizedBox(width: 7),
                                    Expanded(
                                      child: Text(
                                        item.label,
                                        style: TextStyle(fontSize: 11.4, fontWeight: FontWeight.w700, color: item.textColor),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    if (active) Icon(Icons.check_circle_rounded, size: 15, color: item.defaultAccent),
                                  ],
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                        const SizedBox(height: 14),
                        const Text('Accent Colour', style: TextStyle(fontSize: 12.8, fontWeight: FontWeight.w700)),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 10,
                          runSpacing: 10,
                          children: kStudioAccentSwatches.map((hex) {
                            final c = Color(int.parse('FF${hex.substring(1)}', radix: 16));
                            final active = _prefs.accentHex.toUpperCase() == hex.toUpperCase();
                            return GestureDetector(
                              onTap: _lockedByAdmin
                                  ? null
                                  : () {
                                      HapticFeedback.selectionClick();
                                      _update(_prefs.copyWith(accentHex: hex));
                                    },
                              child: Container(
                                width: 30,
                                height: 30,
                                decoration: BoxDecoration(
                                  color: c,
                                  shape: BoxShape.circle,
                                  border: Border.all(color: active ? Colors.white : Colors.transparent, width: 2.5),
                                  boxShadow: active ? [BoxShadow(color: c.withValues(alpha: 0.55), blurRadius: 8)] : null,
                                ),
                                child: active ? const Icon(Icons.check_rounded, size: 16, color: Colors.white) : null,
                              ),
                            );
                          }).toList(),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),

                  // 3. Card Elements
                  GlassCard(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                    child: Column(
                      children: [
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Live Countdown', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13.8)),
                          value: _prefs.showCountdown,
                          onChanged: (v) => _update(_prefs.copyWith(showCountdown: v)),
                        ),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Class Progress Bar', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13.8)),
                          value: _prefs.showProgressBar,
                          onChanged: (v) => _update(_prefs.copyWith(showProgressBar: v)),
                        ),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Next Class Row', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13.8)),
                          value: _prefs.showNextClass,
                          onChanged: (v) => _update(_prefs.copyWith(showNextClass: v)),
                        ),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Auto-Remove Completed Classes', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13.8)),
                          value: _prefs.autoRemoveCompleted,
                          onChanged: (v) => _update(_prefs.copyWith(autoRemoveCompleted: v)),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),

                  // 4. Sound, Vibration, Quiet Hours & Lock-Screen Privacy
                  GlassCard(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Sound, Vibration & Privacy', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                        const SizedBox(height: 10),
                        DropdownButtonFormField<String>(
                          initialValue: _prefs.soundProfile,
                          decoration: const InputDecoration(labelText: 'Sound Profile'),
                          items: const [
                            DropdownMenuItem(value: 'default', child: Text('Default System')),
                            DropdownMenuItem(value: 'chime', child: Text('Soft Chime')),
                            DropdownMenuItem(value: 'gentle', child: Text('Gentle Alert')),
                            DropdownMenuItem(value: 'urgent', child: Text('Urgent Alarm Tone')),
                            DropdownMenuItem(value: 'silent', child: Text('Silent')),
                          ],
                          onChanged: (v) => _update(_prefs.copyWith(soundProfile: v ?? 'default')),
                        ),
                        const SizedBox(height: 10),
                        DropdownButtonFormField<String>(
                          initialValue: _prefs.vibrationPattern,
                          decoration: const InputDecoration(labelText: 'Vibration Pattern'),
                          items: const [
                            DropdownMenuItem(value: 'default', child: Text('Default')),
                            DropdownMenuItem(value: 'short', child: Text('Short Tap')),
                            DropdownMenuItem(value: 'double', child: Text('Double Buzz')),
                            DropdownMenuItem(value: 'pulse', child: Text('Pulse (Strong)')),
                            DropdownMenuItem(value: 'off', child: Text('Off')),
                          ],
                          onChanged: (v) => _update(_prefs.copyWith(vibrationPattern: v ?? 'default')),
                        ),
                        const SizedBox(height: 10),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Hide Details on Lock Screen', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5)),
                          subtitle: const Text('Respects Android private visibility', style: TextStyle(fontSize: 11.2, color: AppTheme.textMuted)),
                          value: _prefs.lockScreenPrivacy == 'private',
                          onChanged: (v) => _update(_prefs.copyWith(lockScreenPrivacy: v ? 'private' : 'public')),
                        ),
                        const Divider(height: 14),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Quiet Hours', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5)),
                          subtitle: const Text('Suppresses non-emergency alerts overnight', style: TextStyle(fontSize: 11.2, color: AppTheme.textMuted)),
                          value: _prefs.quietHoursEnabled,
                          onChanged: (v) => _update(_prefs.copyWith(quietHoursEnabled: v)),
                        ),
                        if (_prefs.quietHoursEnabled)
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton(
                                  onPressed: () => _pickQuietTime(true),
                                  child: Text('Start: ${_prefs.quietStart}'),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: OutlinedButton(
                                  onPressed: () => _pickQuietTime(false),
                                  child: Text('End: ${_prefs.quietEnd}'),
                                ),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

class _LiveNotifPreviewCard extends StatelessWidget {
  const _LiveNotifPreviewCard({
    required this.theme,
    required this.accent,
    required this.type,
    required this.showCountdown,
    required this.showProgress,
    required this.showNext,
  });

  final NotifThemeId theme;
  final Color accent;
  final NotifCardType type;
  final bool showCountdown;
  final bool showProgress;
  final bool showNext;

  @override
  Widget build(BuildContext context) {
    final isLight = theme == NotifThemeId.minimalWhite;
    final subColor = isLight ? const Color(0xFF475569) : Colors.white.withValues(alpha: 0.78);
    final btnBg = isLight ? const Color(0x140F172A) : Colors.white.withValues(alpha: 0.16);
    final badgeColor = (type == NotifCardType.emergencyAlert || type == NotifCardType.exam || type == NotifCardType.cancellation)
        ? type.color
        : accent;

    final (title, timing, faculty, count, prog, next) = switch (type) {
      NotifCardType.upcomingClass => ('Data Structures', '8:45 AM – 10:25 AM · IT-204', 'Dr. Arun Kumar', 'in 10m', null, 'Next: Python · 10:40 AM'),
      NotifCardType.ongoingClass => ('Data Structures', '8:45 AM – 10:25 AM · IT-204', 'Dr. Arun Kumar', '24m left', 0.62, 'Next: Web Tech · 10:40 AM'),
      NotifCardType.exam => ('Mid-Sem Exam · DBMS', '9:30 AM – 12:30 PM · Hall B-12', 'Carry ID Card & Hall Ticket', 'Tomorrow', null, 'Seat: IT-42'),
      NotifCardType.assignment => ('Lab Record Due', '5:00 PM Today · CS304', 'Upload PDF on portal', '3h left', 0.75, 'Unit 3 · Graphs'),
      NotifCardType.messMenu => ('Lunch · Special', '12:30 – 2:00 PM · Mess Hall', 'Saffron Rice, Paneer, Roti', 'Lunch', null, 'Dinner 7:30 PM'),
      NotifCardType.holiday => ('Holiday Today', 'No classes scheduled', 'Campus closed', 'Free Day', null, 'Resumes tomorrow'),
      NotifCardType.cancellation => ('Cancelled · OS Lab', '1:40 – 3:10 PM off', 'Faculty away', 'Off', null, 'Next: SE · 3:25 PM'),
      NotifCardType.personalReminder => ('Extra Class', '4:30 – 5:30 PM · Lab 2', 'Bring laptop', 'in 30m', null, 'Daily active'),
      NotifCardType.announcement => ('Seminar at 3 PM', 'Auditorium Block A', 'Mandatory attendance', 'NEW', null, 'Super Admin'),
      NotifCardType.emergencyAlert => ('Weather Advisory', 'Shifted online today', 'Heavy rain alert', 'URGENT', null, 'Check dashboard'),
    };

    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: theme.cardBg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: isLight ? const Color(0xFFE2E8F0) : Colors.white.withValues(alpha: 0.14)),
        boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 18, offset: Offset(0, 8))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Image.asset('assets/images/daymark_logo.webp', width: 34, height: 34, fit: BoxFit.cover),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(color: badgeColor, borderRadius: BorderRadius.circular(99)),
                          child: Text(
                            type.label.toUpperCase(),
                            style: const TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.w800),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text('Daymark · IST', style: TextStyle(fontSize: 9.8, color: subColor)),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(title, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: theme.textColor), overflow: TextOverflow.ellipsis),
                  ],
                ),
              ),
              if (showCountdown)
                Text(count, style: TextStyle(fontSize: 11.8, fontWeight: FontWeight.w800, color: accent)),
            ],
          ),
          const SizedBox(height: 8),
          Text(timing, style: TextStyle(fontSize: 11.8, color: theme.textColor.withValues(alpha: 0.9))),
          Text(faculty, style: TextStyle(fontSize: 11.2, color: subColor)),
          if (showProgress && prog != null) ...[
            const SizedBox(height: 9),
            ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: LinearProgressIndicator(
                value: prog,
                minHeight: 5,
                backgroundColor: btnBg,
                valueColor: AlwaysStoppedAnimation<Color>(accent),
              ),
            ),
          ],
          if (showNext) ...[
            const SizedBox(height: 7),
            Text(next, style: TextStyle(fontSize: 10.8, fontWeight: FontWeight.w700, color: accent)),
          ],
          const SizedBox(height: 10),
          Row(
            children: ['View', 'Snooze', 'Done', 'Dismiss']
                .map(
                  (lbl) => Expanded(
                    child: Container(
                      margin: EdgeInsets.only(right: lbl == 'Dismiss' ? 0 : 6),
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      decoration: BoxDecoration(color: btnBg, borderRadius: BorderRadius.circular(99)),
                      alignment: Alignment.center,
                      child: Text(lbl, style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: theme.textColor)),
                    ),
                  ),
                )
                .toList(),
          ),
        ],
      ),
    );
  }
}
