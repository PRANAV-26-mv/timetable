import 'package:flutter/material.dart';

import '../../../data/models/notification_studio_models.dart';
import '../../../data/services/android_system_service.dart';
import '../../../data/services/api_service.dart';
import '../../core/glass_widgets.dart';
import '../../core/theme.dart';

/// Super Admin centralized Notification Studio screen:
/// - Default card theme, accent colour, lock-override toggle
/// - Lead time, quiet hours, lock-screen privacy, sound/vibration policy
/// - Editable templates for all 10 notification types
/// - Send typed targeted notifications (Exam, Holiday, Cancellation, Emergency, etc.)
/// - Live delivery report by channel, status, and notification type
class AdminNotificationStudioScreen extends StatefulWidget {
  const AdminNotificationStudioScreen({super.key, required this.api});

  final ApiService api;

  @override
  State<AdminNotificationStudioScreen> createState() => _AdminNotificationStudioScreenState();
}

class _AdminNotificationStudioScreenState extends State<AdminNotificationStudioScreen> {
  bool _loading = true;
  bool _saving = false;
  bool _sending = false;
  String? _error;

  String _styleMode = 'rich'; // rich (custom RemoteViews) | standard (native Android)
  String _defaultTheme = 'premium_purple';
  String _accentHex = '#5942D4';
  bool _allowOverride = true;
  int _leadMinutes = 10;
  bool _quietEnabled = true;
  String _quietStart = '22:30';
  String _quietEnd = '06:30';
  String _privacy = 'public';
  String _sound = 'default';
  String _vibration = 'default';
  bool _autoRemove = true;
  Map<String, dynamic> _templates = {};
  Map<String, dynamic> _report = {};

  String _sendType = 'exam';
  String _sendScope = 'all';
  bool _sendPush = true;
  bool _sendWa = false;
  bool _sendSms = false;
  final _sendTitleCtrl = TextEditingController();
  final _sendMsgCtrl = TextEditingController();
  final _sendEmailsCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _sendTitleCtrl.dispose();
    _sendMsgCtrl.dispose();
    _sendEmailsCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        widget.api.fetchNotificationStudioPolicy(),
        widget.api.adminFetchDeliveryReport(),
      ]);
      final p = results[0];
      final r = results[1];
      if (!mounted) return;
      setState(() {
        _styleMode = p['notification_style'] as String? ?? 'rich';
        _defaultTheme = p['default_theme'] as String? ?? 'premium_purple';
        _accentHex = p['custom_accent_hex'] as String? ?? '#5942D4';
        _allowOverride = p['allow_user_theme_override'] as bool? ?? true;
        _leadMinutes = (p['default_lead_minutes'] as num?)?.toInt() ?? 10;
        _quietEnabled = p['quiet_hours_enabled'] as bool? ?? true;
        _quietStart = p['quiet_start'] as String? ?? '22:30';
        _quietEnd = p['quiet_end'] as String? ?? '06:30';
        _privacy = p['lock_screen_privacy'] as String? ?? 'public';
        _sound = p['sound_profile'] as String? ?? 'default';
        _vibration = p['vibration_pattern'] as String? ?? 'default';
        _autoRemove = p['auto_remove_completed'] as bool? ?? true;
        _templates = Map<String, dynamic>.from((p['templates'] as Map?) ?? {});
        _report = r;
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _loading = false;
        });
      }
    }
  }

  Future<void> _savePolicy() async {
    setState(() => _saving = true);
    try {
      await widget.api.adminUpdateStudioPolicy({
        'notification_style': _styleMode,
        'default_theme': _defaultTheme,
        'custom_accent_hex': _accentHex,
        'allow_user_theme_override': _allowOverride,
        'default_lead_minutes': _leadMinutes,
        'quiet_hours_enabled': _quietEnabled,
        'quiet_start': _quietStart,
        'quiet_end': _quietEnd,
        'lock_screen_privacy': _privacy,
        'sound_profile': _sound,
        'vibration_pattern': _vibration,
        'auto_remove_completed': _autoRemove,
        'templates': _templates,
      });
      await AndroidSystemService().setNotificationStyleMode(_styleMode);
      final cur = await NotificationStudioPrefs.load();
      await cur.copyWith(styleMode: _styleMode).save();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _styleMode == 'standard'
                  ? 'Switched ALL notifications to Standard Android style!'
                  : 'Switched ALL notifications to Custom Rich Cards!',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _sendTyped() async {
    if (_sendTitleCtrl.text.trim().isEmpty || _sendMsgCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enter title and message.')));
      return;
    }
    setState(() => _sending = true);
    try {
      final res = await widget.api.adminSendTypedNotification(
        notificationType: _sendType,
        title: _sendTitleCtrl.text.trim(),
        message: _sendMsgCtrl.text.trim(),
        targetScope: _sendScope,
        targetEmails: _sendEmailsCtrl.text.trim(),
        sendPush: _sendPush,
        sendWhatsapp: _sendWa,
        sendSms: _sendSms,
      );
      _sendTitleCtrl.clear();
      _sendMsgCtrl.clear();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Sent to ${res['target_users']} user(s) · WA ${res['whatsapp_sent']} · SMS ${res['sms_sent']}')),
        );
      }
      await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _editTemplate(NotifCardType t) async {
    final cur = Map<String, dynamic>.from((_templates[t.id] as Map?) ?? {});
    final titleCtrl = TextEditingController(text: cur['title'] as String? ?? '');
    final bodyCtrl = TextEditingController(text: cur['body'] as String? ?? '');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${t.label} Template', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: titleCtrl, decoration: const InputDecoration(labelText: 'Title Template')),
            const SizedBox(height: 10),
            TextField(controller: bodyCtrl, maxLines: 2, decoration: const InputDecoration(labelText: 'Body Template')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Update')),
        ],
      ),
    );
    if (ok == true) {
      setState(() {
        _templates[t.id] = {'title': titleCtrl.text.trim(), 'body': bodyCtrl.text.trim()};
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final totals = Map<String, dynamic>.from((_report['totals'] as Map?) ?? {});
    final byChannel = Map<String, dynamic>.from((_report['by_channel'] as Map?) ?? {});
    return Scaffold(
      appBar: AppBar(title: const Text('Super Admin Notification Studio')),
      body: LiquidBackground(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? Center(child: Text(_error!, style: const TextStyle(color: AppTheme.red)))
                : ListView(
                    padding: const EdgeInsets.fromLTRB(18, 8, 18, 40),
                    children: [
                      // 1. Live Delivery Report
                      GlassCard(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('Delivery Report', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                _ReportPill('Total', '${totals['all'] ?? 0}', AppTheme.accent),
                                const SizedBox(width: 6),
                                _ReportPill('Sent', '${totals['sent'] ?? 0}', AppTheme.green),
                                const SizedBox(width: 6),
                                _ReportPill('Sim', '${totals['simulated'] ?? 0}', AppTheme.amber),
                                const SizedBox(width: 6),
                                _ReportPill('Fail', '${totals['failed'] ?? 0}', AppTheme.red),
                              ],
                            ),
                            if (byChannel.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: byChannel.entries
                                    .map((e) => StatusBadge(label: '${e.key.toUpperCase()}: ${e.value}', color: AppTheme.accent, background: AppTheme.accentSoft))
                                    .toList(),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),

                      // 2. Send Typed Targeted Notification
                      GlassCard(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const Text('Send Typed / Targeted Alert', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                            const SizedBox(height: 10),
                            DropdownButtonFormField<String>(
                              initialValue: _sendType,
                              decoration: const InputDecoration(labelText: 'Card Type'),
                              items: NotifCardType.values
                                  .map((t) => DropdownMenuItem(value: t.id, child: Text(t.label)))
                                  .toList(),
                              onChanged: (v) => setState(() => _sendType = v ?? _sendType),
                            ),
                            const SizedBox(height: 8),
                            TextField(controller: _sendTitleCtrl, decoration: const InputDecoration(labelText: 'Title')),
                            const SizedBox(height: 8),
                            TextField(controller: _sendMsgCtrl, maxLines: 2, decoration: const InputDecoration(labelText: 'Message')),
                            const SizedBox(height: 8),
                            SegmentedButton<String>(
                              segments: const [
                                ButtonSegment(value: 'all', label: Text('All Users')),
                                ButtonSegment(value: 'emails', label: Text('Specific Emails')),
                              ],
                              selected: {_sendScope},
                              onSelectionChanged: (s) => setState(() => _sendScope = s.first),
                            ),
                            if (_sendScope == 'emails') ...[
                              const SizedBox(height: 8),
                              TextField(controller: _sendEmailsCtrl, decoration: const InputDecoration(hintText: 'a@college.edu, b@college.edu')),
                            ],
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 6,
                              children: [
                                FilterChip(label: const Text('Push/FCM'), selected: _sendPush, onSelected: (v) => setState(() => _sendPush = v)),
                                FilterChip(label: const Text('WhatsApp'), selected: _sendWa, onSelected: (v) => setState(() => _sendWa = v)),
                                FilterChip(label: const Text('SMS'), selected: _sendSms, onSelected: (v) => setState(() => _sendSms = v)),
                              ],
                            ),
                            const SizedBox(height: 8),
                            FilledButton.icon(
                              onPressed: _sending ? null : _sendTyped,
                              style: FilledButton.styleFrom(backgroundColor: AppTheme.accent),
                              icon: const Icon(Icons.send_rounded, size: 17),
                              label: Text(_sending ? 'Sending…' : 'Send Alert'),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),

                      // 3. Centralized Policy Controls
                      GlassCard(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const Text('Global Notification Policy', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                            const SizedBox(height: 10),
                            const Text('Notification Layout Mode', style: TextStyle(fontSize: 12.2, fontWeight: FontWeight.w700, color: AppTheme.textMuted)),
                            const SizedBox(height: 6),
                            SegmentedButton<String>(
                              segments: const [
                                ButtonSegment(value: 'rich', icon: Icon(Icons.auto_awesome_rounded, size: 16), label: Text('Rich Cards')),
                                ButtonSegment(value: 'standard', icon: Icon(Icons.notifications_rounded, size: 16), label: Text('Standard')),
                              ],
                              selected: {_styleMode},
                              onSelectionChanged: (s) => setState(() => _styleMode = s.first),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              _styleMode == 'standard'
                                  ? 'Classic Android InboxStyle / BigTextStyle for all alerts'
                                  : 'Custom Daymark RemoteViews cards with progress bar & theme',
                              style: const TextStyle(fontSize: 11, color: AppTheme.textMuted),
                            ),
                            const SizedBox(height: 12),
                            DropdownButtonFormField<String>(
                              initialValue: _defaultTheme,
                              decoration: const InputDecoration(labelText: 'Default Theme'),
                              items: NotifThemeId.values
                                  .map((t) => DropdownMenuItem(value: t.id, child: Text(t.label)))
                                  .toList(),
                              onChanged: (v) => setState(() => _defaultTheme = v ?? _defaultTheme),
                            ),
                            const SizedBox(height: 8),
                            SwitchListTile(
                              contentPadding: EdgeInsets.zero,
                              title: const Text('Allow Users to Override Card Theme', style: TextStyle(fontSize: 13.2, fontWeight: FontWeight.w600)),
                              value: _allowOverride,
                              onChanged: (v) => setState(() => _allowOverride = v),
                            ),
                            SwitchListTile(
                              contentPadding: EdgeInsets.zero,
                              title: const Text('Quiet Hours Enabled', style: TextStyle(fontSize: 13.2, fontWeight: FontWeight.w600)),
                              subtitle: Text('$_quietStart – $_quietEnd IST', style: const TextStyle(fontSize: 11, color: AppTheme.textMuted)),
                              value: _quietEnabled,
                              onChanged: (v) => setState(() => _quietEnabled = v),
                            ),
                            SwitchListTile(
                              contentPadding: EdgeInsets.zero,
                              title: const Text('Auto-Remove Completed Classes', style: TextStyle(fontSize: 13.2, fontWeight: FontWeight.w600)),
                              value: _autoRemove,
                              onChanged: (v) => setState(() => _autoRemove = v),
                            ),
                            const SizedBox(height: 6),
                            FilledButton(
                              onPressed: _saving ? null : _savePolicy,
                              child: Text(_saving ? 'Saving…' : 'Save Central Policy'),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),

                      // 4. Templates Editor (all 10 types)
                      GlassCard(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('Notification Templates', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                            const SizedBox(height: 8),
                            ...NotifCardType.values.map(
                              (t) => ListTile(
                                dense: true,
                                contentPadding: EdgeInsets.zero,
                                leading: Icon(t.icon, color: t.color, size: 19),
                                title: Text(t.label, style: const TextStyle(fontSize: 13.2, fontWeight: FontWeight.w700)),
                                subtitle: Text(
                                  ((_templates[t.id] as Map?)?['title'] as String?) ?? '',
                                  style: const TextStyle(fontSize: 11, color: AppTheme.textMuted),
                                  overflow: TextOverflow.ellipsis,
                                ),
                                trailing: const Icon(Icons.edit_outlined, size: 17),
                                onTap: () => _editTemplate(t),
                              ),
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

class _ReportPill extends StatelessWidget {
  const _ReportPill(this.label, this.value, this.color);
  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          children: [
            Text(value, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: color)),
            Text(label, style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: AppTheme.textMuted)),
          ],
        ),
      ),
    );
  }
}
