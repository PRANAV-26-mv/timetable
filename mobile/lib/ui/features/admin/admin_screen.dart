import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../data/models/timetable_models.dart';
import '../../../data/services/api_service.dart';
import '../../core/glass_widgets.dart';
import '../../core/mess_menu_sheet.dart';
import '../../core/theme.dart';
import 'admin_festival_garden_screen.dart';
import 'admin_notification_studio_sheet.dart';

class AdminScreen extends StatefulWidget {
  const AdminScreen({
    super.key,
    required this.api,
    required this.currentUser,
    this.onServiceStateChanged,
  });

  final ApiService api;
  final UserProfile currentUser;
  final Future<void> Function()? onServiceStateChanged;

  @override
  State<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends State<AdminScreen> {
  String _tab = 'users';
  bool _loading = true;
  String? _error;

  Map<String, dynamic> _stats = {};
  Map<String, dynamic> _system = {};
  bool _globalPaused = false;
  List<Map<String, dynamic>> _users = [];
  List<Map<String, dynamic>> _timetables = [];
  List<Map<String, dynamic>> _logs = [];

  final _searchCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _bcTitleCtrl = TextEditingController();
  final _bcMsgCtrl = TextEditingController();
  final _bcEmailsCtrl = TextEditingController();
  String _bcScope = 'all';
  bool _bcPush = true;
  bool _bcWa = true;
  bool _bcSms = false;
  bool _bcSending = false;
  bool _messEnabled = false;
  int _messCount = 0;
  bool _messUploading = false;
  String _logChannel = 'all';
  String _logStatus = 'all';

  @override
  void initState() {
    super.initState();
    _loadAll();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _emailCtrl.dispose();
    _bcTitleCtrl.dispose();
    _bcMsgCtrl.dispose();
    _bcEmailsCtrl.dispose();
    super.dispose();
  }

  Future<void> _sendBroadcast() async {
    final title = _bcTitleCtrl.text.trim();
    final msg = _bcMsgCtrl.text.trim();
    if (title.isEmpty || msg.isEmpty) {
      _snack('Enter title and message.');
      return;
    }
    setState(() => _bcSending = true);
    try {
      final res = await widget.api.adminBroadcast(
        title: title,
        message: msg,
        targetScope: _bcScope,
        targetEmails: _bcEmailsCtrl.text.trim(),
        sendPush: _bcPush,
        sendWhatsapp: _bcWa,
        sendSms: _bcSms,
      );
      _bcTitleCtrl.clear();
      _bcMsgCtrl.clear();
      _snack('Sent to ${res['target_users']} user(s) · WA:${res['whatsapp_sent']} SMS:${res['sms_sent']} Push:${res['fcm_sent']}');
    } catch (e) {
      _snack(e.toString());
    } finally {
      if (mounted) setState(() => _bcSending = false);
    }
  }

  Future<void> _toggleMessMenu(bool enabled) async {
    try {
      await widget.api.adminToggleMessMenu(enabled);
      setState(() => _messEnabled = enabled);
      _snack(enabled ? 'Mess Menu enabled for ALL users!' : 'Mess Menu disabled.');
      await widget.onServiceStateChanged?.call();
    } catch (e) {
      _snack(e.toString());
    }
  }

  Future<void> _uploadMessMenuFile() async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf', 'xlsx', 'csv'],
    );
    if (files.isEmpty || files.first.path == null) return;
    setState(() => _messUploading = true);
    try {
      final res = await widget.api.adminUploadMessMenu(File(files.first.path!));
      _snack('Uploaded ${res['saved_count']} meal slots from ${res['filename']}!');
      await _loadAll();
    } catch (e) {
      _snack(e.toString());
    } finally {
      if (mounted) setState(() => _messUploading = false);
    }
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  bool get _isSuper => widget.currentUser.isSuperAdmin;

  Future<void> _loadAll() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      if (!_isSuper) {
        // Regular Admins can ONLY view share directory and share their own timetable
        final shareList = await widget.api.fetchShareUsers(search: _searchCtrl.text);
        if (mounted) {
          setState(() {
            _users = shareList;
          });
        }
        return;
      }
      final results = await Future.wait([
        widget.api.fetchAdminOverview(),
        widget.api.fetchAdminUsers(search: _searchCtrl.text),
        widget.api.fetchAdminTimetables(),
        widget.api.fetchAdminNotifications(channel: _logChannel, status: _logStatus),
        widget.api.fetchMessMenuStatus(),
      ]);
      final ov = results[0] as Map<String, dynamic>;
      final messSt = results[4] as Map<String, dynamic>;
      if (mounted) {
        setState(() {
          _stats = (ov['stats'] as Map<String, dynamic>?) ?? {};
          _system = (ov['system'] as Map<String, dynamic>?) ?? {};
          _globalPaused = _system['global_service_paused'] == true;
          _users = results[1] as List<Map<String, dynamic>>;
          _timetables = results[2] as List<Map<String, dynamic>>;
          _logs = results[3] as List<Map<String, dynamic>>;
          _messEnabled = messSt['enabled'] == true;
          _messCount = (messSt['item_count'] as num?)?.toInt() ?? 0;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _toggleGlobalService() async {
    try {
      final res = await widget.api.setGlobalServicePaused(!_globalPaused);
      _snack(res['global_service_paused'] == true
          ? 'Global service STOPPED — cloud sends & APK alarms paused.'
          : 'Global service RESUMED.');
      await _loadAll();
      await widget.onServiceStateChanged?.call();
    } catch (e) {
      _snack(e.toString());
    }
  }

  Future<void> _setServiceByEmail(bool paused) async {
    final email = _emailCtrl.text.trim();
    if (email.isEmpty) {
      _snack('Enter an email address first.');
      return;
    }
    try {
      await widget.api.setUserServiceByEmail(email, paused);
      _emailCtrl.clear();
      _snack(paused ? 'Service STOPPED for $email' : 'Service RESUMED for $email');
      await _loadAll();
      await widget.onServiceStateChanged?.call();
    } catch (e) {
      _snack(e.toString());
    }
  }

  Future<void> _applyTimetableToEmail(String email, {int? userId}) async {
    final cleanEmail = email.trim();
    if (cleanEmail.isEmpty) {
      _snack('Enter or tap an email address first.');
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Apply Your Timetable?'),
        content: Text(
          'This will copy your currently active timetable to:\n\n$cleanEmail\n\nTheir previous timetable will be kept as an archived version.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton.icon(
            onPressed: () => Navigator.pop(ctx, true),
            icon: const Icon(Icons.sync_rounded, size: 18),
            label: const Text('Apply Now'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      final res = userId != null
          ? await widget.api.adminApplyTimetableToUser(userId)
          : await widget.api.adminApplyTimetableByEmail(cleanEmail);
      if (userId == null) _emailCtrl.clear();
      _snack('Applied ${res['filename']} (${res['class_count']} slots) to $cleanEmail!');
      await _loadAll();
    } catch (e) {
      _snack(e.toString());
    }
  }

  Future<void> _resetUserPassword(int userId, String email) async {
    final ctrl = TextEditingController();
    final newPw = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Reset Password'),
        content: TextField(
          controller: ctrl,
          obscureText: true,
          decoration: InputDecoration(
            labelText: 'New password for $email',
            hintText: 'Min 6 characters',
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, ctrl.text), child: const Text('Reset')),
        ],
      ),
    );
    if (newPw == null || newPw.length < 6) {
      if (newPw != null) _snack('Password must be at least 6 characters.');
      return;
    }
    try {
      await widget.api.adminResetUserPassword(userId, newPw);
      _snack('Password reset for $email.');
    } catch (e) {
      _snack(e.toString());
    }
  }

  String _fmtIST(String iso) {
    try {
      final dt = DateTime.parse(iso).toUtc().add(const Duration(hours: 5, minutes: 30));
      return DateFormat('dd MMM, h:mm a').format(dt);
    } catch (_) {
      return iso;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_isSuper) {
      return _buildShareOnlyView();
    }
    return RefreshIndicator(
      onRefresh: _loadAll,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 118),
        children: [
          // Header
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'SUPER ADMIN',
                    style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, letterSpacing: 1.0, color: AppTheme.textMuted),
                  ),
                  Text('Control Panel', style: TextStyle(fontSize: 27, fontWeight: FontWeight.w800, letterSpacing: -0.6)),
                ],
              ),
              IconButton.filledTonal(onPressed: _loadAll, icon: const Icon(Icons.refresh_rounded)),
            ],
          ),
          const SizedBox(height: 14),

          // Global Stop / Resume Service Hero Switch
          GlassCard(
            gradient: _globalPaused
                ? const LinearGradient(colors: [Color(0xFF7F1D1D), Color(0xFFDC2626)])
                : AppTheme.heroGradient,
            padding: const EdgeInsets.all(18),
            borderRadius: 22,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      _globalPaused ? Icons.pause_circle_filled_rounded : Icons.play_circle_filled_rounded,
                      color: Colors.white,
                      size: 28,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _globalPaused ? 'Global Service Stopped' : 'Global Service Active',
                            style: const TextStyle(color: Colors.white, fontSize: 16.5, fontWeight: FontWeight.w800),
                          ),
                          Text(
                            _globalPaused
                                ? 'All scheduled WhatsApp/SMS sends are paused.'
                                : '${_stats['total_users'] ?? 0} users · ${_stats['active_timetables'] ?? 0} timetables · ${_stats['total_notifications'] ?? 0} logs',
                            style: const TextStyle(color: Color(0xCCFFFFFF), fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: _toggleGlobalService,
                        style: FilledButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: _globalPaused ? AppTheme.green : AppTheme.red,
                          padding: const EdgeInsets.symmetric(vertical: 11),
                        ),
                        icon: Icon(_globalPaused ? Icons.play_arrow_rounded : Icons.stop_rounded),
                        label: Text(_globalPaused ? 'Resume Service' : 'Stop Service'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton.tonalIcon(
                      onPressed: () async {
                        try {
                          final res = await widget.api.adminRunSchedulerNow();
                          final s = (res['summary'] as Map<String, dynamic>?) ?? {};
                          _snack('Tick done — daily: ${s['daily_sent'] ?? 0}, reminders: ${s['reminders_sent'] ?? 0}');
                          await _loadAll();
                        } catch (e) {
                          _snack(e.toString());
                        }
                      },
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0x28FFFFFF),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                      ),
                      icon: const Icon(Icons.bolt_rounded, size: 18),
                      label: const Text('Run Tick'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Stop / Resume / Apply Timetable for a Particular Email
          GlassCard(
            padding: const EdgeInsets.all(14),
            borderRadius: 18,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('Control by Email', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                TextField(
                  controller: _emailCtrl,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(
                    hintText: 'student@college.edu',
                    prefixIcon: Icon(Icons.email_outlined, size: 19),
                  ),
                ),
                const SizedBox(height: 8),
                FilledButton.icon(
                  onPressed: () => _applyTimetableToEmail(_emailCtrl.text),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppTheme.accent,
                    padding: const EdgeInsets.symmetric(vertical: 11),
                  ),
                  icon: const Icon(Icons.calendar_month_rounded, size: 18),
                  label: const Text('Apply My Timetable to Email'),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton(
                        onPressed: () => _setServiceByEmail(true),
                        style: FilledButton.styleFrom(
                          backgroundColor: AppTheme.red,
                          padding: const EdgeInsets.symmetric(vertical: 10),
                        ),
                        child: const Text('Stop for Email'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => _setServiceByEmail(false),
                        style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 10)),
                        child: const Text('Resume Email'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // Broadcast Announcement Card (Super Admin)
          GlassCard(
            padding: const EdgeInsets.all(14),
            borderRadius: 18,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Row(
                  children: [
                    Icon(Icons.campaign_rounded, size: 19),
                    SizedBox(width: 6),
                    Text('Broadcast Announcement', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800)),
                  ],
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _bcTitleCtrl,
                  decoration: const InputDecoration(hintText: 'Title (e.g., Rain Holiday)'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _bcMsgCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(hintText: 'Announcement message…'),
                ),
                const SizedBox(height: 8),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'all', label: Text('All Users')),
                    ButtonSegment(value: 'emails', label: Text('Specific Emails')),
                  ],
                  selected: {_bcScope},
                  onSelectionChanged: (s) => setState(() => _bcScope = s.first),
                ),
                if (_bcScope == 'emails') ...[
                  const SizedBox(height: 8),
                  TextField(
                    controller: _bcEmailsCtrl,
                    decoration: const InputDecoration(hintText: 'a@college.edu, b@college.edu'),
                  ),
                ],
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  children: [
                    FilterChip(label: const Text('Push'), selected: _bcPush, onSelected: (v) => setState(() => _bcPush = v)),
                    FilterChip(label: const Text('WhatsApp'), selected: _bcWa, onSelected: (v) => setState(() => _bcWa = v)),
                    FilterChip(label: const Text('SMS'), selected: _bcSms, onSelected: (v) => setState(() => _bcSms = v)),
                  ],
                ),
                const SizedBox(height: 8),
                FilledButton.icon(
                  onPressed: _bcSending ? null : _sendBroadcast,
                  style: FilledButton.styleFrom(backgroundColor: AppTheme.accent, padding: const EdgeInsets.symmetric(vertical: 11)),
                  icon: _bcSending
                      ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : const Icon(Icons.send_rounded, size: 17),
                  label: const Text('Send Broadcast'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // Mess Menu Control (Enable for All Users + Separate PDF/Excel Upload)
          GlassCard(
            padding: const EdgeInsets.all(14),
            borderRadius: 18,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(Icons.restaurant_menu_rounded, size: 20, color: AppTheme.accent),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Mess Menu Control', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800)),
                          Text(
                            '${_messEnabled ? "ON for all users" : "OFF"} · $_messCount entries',
                            style: const TextStyle(fontSize: 11.2, color: AppTheme.textMuted),
                          ),
                        ],
                      ),
                    ),
                    Switch(value: _messEnabled, onChanged: _toggleMessMenu),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: _messUploading ? null : _uploadMessMenuFile,
                        style: FilledButton.styleFrom(backgroundColor: AppTheme.accent, padding: const EdgeInsets.symmetric(vertical: 10)),
                        icon: _messUploading
                            ? const SizedBox(width: 15, height: 15, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                            : const Icon(Icons.upload_file_rounded, size: 17),
                        label: const Text('Upload Menu', style: TextStyle(fontSize: 12.5)),
                      ),
                    ),
                    const SizedBox(width: 8),
                    OutlinedButton.icon(
                      onPressed: () => showMessMenuSheet(context, api: widget.api, initialMeal: 'lunch'),
                      style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10)),
                      icon: const Icon(Icons.visibility_outlined, size: 16),
                      label: const Text('Preview', style: TextStyle(fontSize: 12.5)),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Super Admin Notification Studio (Centralized Themes, Templates, Reports & Typed Alerts)
          GlassCard(
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => AdminNotificationStudioScreen(api: widget.api),
              ),
            ),
            padding: const EdgeInsets.all(14),
            borderRadius: 18,
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    gradient: AppTheme.heroGradient,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(Icons.auto_awesome_rounded, color: Colors.white, size: 20),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Notification Studio & Reports', style: TextStyle(fontSize: 13.8, fontWeight: FontWeight.w800)),
                      Text('Themes · templates · typed alerts · delivery stats', style: TextStyle(fontSize: 11.2, color: AppTheme.textMuted)),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right_rounded),
              ],
            ),
          ),
          const SizedBox(height: 10),

          // Super Admin Festival Mode & Grow With Time Studio
          GlassCard(
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => AdminFestivalGardenScreen(api: widget.api),
              ),
            ),
            padding: const EdgeInsets.all(14),
            borderRadius: 18,
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(colors: [Color(0xFF4833B5), Color(0xFF8C3B75)]),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(Icons.celebration_rounded, color: Color(0xFFFFD670), size: 20),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Festival Mode & Grow Studio', style: TextStyle(fontSize: 13.8, fontWeight: FontWeight.w800)),
                      Text('Banners · schedules · gift boxes · garden rules', style: TextStyle(fontSize: 11.2, color: AppTheme.textMuted)),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right_rounded),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // KPI Strip
          Row(
            children: [
              Expanded(child: _MiniStat('Users', '${_stats['total_users'] ?? 0}')),
              const SizedBox(width: 8),
              Expanded(child: _MiniStat('Classes', '${_stats['total_classes'] ?? 0}')),
              const SizedBox(width: 8),
              Expanded(child: _MiniStat('Sent', '${_stats['notifications_sent'] ?? 0}')),
              const SizedBox(width: 8),
              Expanded(child: _MiniStat('Failed', '${_stats['notifications_failed'] ?? 0}')),
            ],
          ),
          const SizedBox(height: 14),

          // Segmented Sub-tabs
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                ('users', 'Users'),
                ('timetables', 'Timetables'),
                ('logs', 'Logs'),
                ('system', 'System'),
              ].map((entry) {
                final active = _tab == entry.$1;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(entry.$2),
                    selected: active,
                    selectedColor: AppTheme.midnight,
                    labelStyle: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: active ? Colors.white : AppTheme.textSecondary,
                    ),
                    onSelected: (_) => setState(() => _tab = entry.$1),
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 12),

          if (_error != null)
            GlassCard(
              tintColor: AppTheme.redSoft,
              child: Text(_error!, style: const TextStyle(color: AppTheme.red)),
            )
          else if (_loading)
            const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator()))
          else if (_tab == 'users')
            ..._buildUsersSection()
          else if (_tab == 'timetables')
            ..._buildTimetablesSection()
          else if (_tab == 'logs')
            ..._buildLogsSection()
          else
            _buildSystemSection(),
        ],
      ),
    );
  }

  Widget _buildShareOnlyView() {
    return RefreshIndicator(
      onRefresh: _loadAll,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 118),
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'ADMIN · SHARE ONLY',
                    style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, letterSpacing: 1.0, color: AppTheme.textMuted),
                  ),
                  Text('Share Timetable', style: TextStyle(fontSize: 27, fontWeight: FontWeight.w800, letterSpacing: -0.6)),
                ],
              ),
              IconButton.filledTonal(onPressed: _loadAll, icon: const Icon(Icons.refresh_rounded)),
            ],
          ),
          const SizedBox(height: 14),
          GlassCard(
            gradient: AppTheme.heroGradient,
            padding: const EdgeInsets.all(18),
            borderRadius: 22,
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Share Your Active Timetable',
                  style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800),
                ),
                SizedBox(height: 5),
                Text(
                  'Share your active timetable with students.',
                  style: TextStyle(color: Color(0xCCFFFFFF), fontSize: 12.8),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          GlassCard(
            padding: const EdgeInsets.all(14),
            borderRadius: 18,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('Share by Email', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                TextField(
                  controller: _emailCtrl,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(
                    hintText: 'student@college.edu',
                    prefixIcon: Icon(Icons.email_outlined, size: 19),
                  ),
                ),
                const SizedBox(height: 8),
                FilledButton.icon(
                  onPressed: () => _applyTimetableToEmail(_emailCtrl.text),
                  style: FilledButton.styleFrom(backgroundColor: AppTheme.accent, padding: const EdgeInsets.symmetric(vertical: 11)),
                  icon: const Icon(Icons.share_rounded, size: 18),
                  label: const Text('Share My Timetable'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _searchCtrl,
            onSubmitted: (_) => _loadAll(),
            decoration: InputDecoration(
              hintText: 'Search student by name or email…',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: IconButton(icon: const Icon(Icons.arrow_forward_rounded), onPressed: _loadAll),
            ),
          ),
          const SizedBox(height: 10),
          if (_error != null)
            GlassCard(tintColor: AppTheme.redSoft, child: Text(_error!, style: const TextStyle(color: AppTheme.red)))
          else if (_loading)
            const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator()))
          else if (_users.isEmpty)
            const GlassCard(child: Text('No users available to share with.', style: TextStyle(color: AppTheme.textSecondary)))
          else
            ..._users.map((u) {
              final id = (u['id'] as num).toInt();
              final email = u['email'] as String? ?? '';
              return GlassCard(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(14),
                borderRadius: 18,
                onTap: () => _applyTimetableToEmail(email, userId: id),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(u['name'] as String? ?? 'Student', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                          Text(email, style: TextStyle(fontSize: 12.2, color: AppTheme.accent, fontWeight: FontWeight.w600)),
                        ],
                      ),
                    ),
                    FilledButton.tonalIcon(
                      onPressed: () => _applyTimetableToEmail(email, userId: id),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppTheme.accentSoft,
                        foregroundColor: AppTheme.accent,
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        minimumSize: Size.zero,
                      ),
                      icon: const Icon(Icons.share_rounded, size: 14),
                      label: const Text('Share', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                    ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }

  List<Widget> _buildUsersSection() {
    return [
      Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: TextField(
          controller: _searchCtrl,
          onSubmitted: (_) => _loadAll(),
          decoration: InputDecoration(
            hintText: 'Search users by name, email, or phone…',
            prefixIcon: const Icon(Icons.search_rounded),
            suffixIcon: IconButton(icon: const Icon(Icons.arrow_forward_rounded), onPressed: _loadAll),
          ),
        ),
      ),
      if (_users.isEmpty)
        const GlassCard(child: Text('No users found.', style: TextStyle(color: AppTheme.textSecondary))),
      ..._users.map((u) {
        final id = (u['id'] as num).toInt();
        final email = u['email'] as String? ?? '';
        final isSelf = id == widget.currentUser.id;
        final isSuperAdmin = u['is_super_admin'] == true;
        final isAdmin = u['is_admin'] == true;
        final isPaused = u['service_paused'] == true;
        final assignedTheme = (u['assigned_theme'] as String? ?? 'auto').toLowerCase();
        final themePreset = AccentPreset.values.firstWhere(
          (p) => p.name == assignedTheme,
          orElse: () => AccentPreset.auto,
        );
        return GlassCard(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(14),
          borderRadius: 18,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(u['name'] as String? ?? 'User', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                        const SizedBox(height: 2),
                        InkWell(
                          borderRadius: BorderRadius.circular(6),
                          onTap: isSelf ? null : () => _applyTimetableToEmail(email, userId: id),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 2),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Flexible(
                                  child: Text(
                                    email,
                                    style: TextStyle(
                                      fontSize: 12.2,
                                      fontWeight: isSelf ? FontWeight.w500 : FontWeight.w700,
                                      color: isSelf ? AppTheme.textMuted : AppTheme.accent,
                                      decoration: isSelf ? null : TextDecoration.underline,
                                      decorationColor: AppTheme.accent,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                if (!isSelf) ...[
                                  const SizedBox(width: 4),
                                  Icon(Icons.sync_rounded, size: 13, color: AppTheme.accent),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (isSuperAdmin)
                    StatusBadge(label: 'SUPER ADMIN', color: AppTheme.accent, background: AppTheme.accentSoft)
                  else if (isAdmin)
                    const StatusBadge(label: 'ADMIN', color: AppTheme.green, background: AppTheme.greenSoft),
                  if (isPaused) ...[
                    const SizedBox(width: 4),
                    const StatusBadge(label: 'PAUSED', color: AppTheme.red, background: AppTheme.redSoft),
                  ],
                ],
              ),
              const SizedBox(height: 6),
              Text(
                '${(u['phone_number'] as String? ?? '').isNotEmpty ? u['phone_number'] : "No phone"} · ${u['delivery_mode'] ?? 'whatsapp_only'} · ${u['notification_time'] ?? '07:00'} · ${u['active_timetable'] ?? 'None'}',
                style: const TextStyle(fontSize: 11.8, color: AppTheme.textSecondary),
              ),
              if (!isSelf) ...[
                const SizedBox(height: 4),
                const Text(
                  'Tap email to apply timetable',
                  style: TextStyle(fontSize: 10.6, color: AppTheme.textMuted),
                ),
              ],
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  if (!isSelf)
                    FilledButton.tonalIcon(
                      onPressed: () => _applyTimetableToEmail(email, userId: id),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppTheme.accentSoft,
                        foregroundColor: AppTheme.accent,
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        minimumSize: Size.zero,
                      ),
                      icon: const Icon(Icons.calendar_month_rounded, size: 14),
                      label: const Text('Apply TT', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                    ),
                  OutlinedButton(
                    onPressed: () async {
                      try {
                        await widget.api.setUserServicePaused(id, !isPaused);
                        _snack(isPaused ? 'Resumed $email' : 'Stopped $email');
                        await _loadAll();
                        await widget.onServiceStateChanged?.call();
                      } catch (e) {
                        _snack(e.toString());
                      }
                    },
                    style: OutlinedButton.styleFrom(
                      foregroundColor: isPaused ? AppTheme.green : AppTheme.red,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      minimumSize: Size.zero,
                    ),
                    child: Text(isPaused ? 'Resume' : 'Stop Service', style: const TextStyle(fontSize: 12)),
                  ),
                  OutlinedButton.icon(
                    onPressed: () async {
                      final chosen = await showDialog<String>(
                        context: context,
                        builder: (ctx) => SimpleDialog(
                          title: Text('Theme for $email', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                          children: AccentPreset.values.map((p) {
                            final sel = p.name == assignedTheme;
                            return SimpleDialogOption(
                              onPressed: () => Navigator.pop(ctx, p.name),
                              child: Row(
                                children: [
                                  Container(
                                    width: 18,
                                    height: 18,
                                    decoration: BoxDecoration(color: p.swatch, shape: BoxShape.circle),
                                    child: sel ? const Icon(Icons.check_rounded, size: 12, color: Colors.white) : null,
                                  ),
                                  const SizedBox(width: 10),
                                  Text(
                                    '${p.label}${p == AccentPreset.auto ? ' (Role default)' : ''}',
                                    style: TextStyle(fontWeight: sel ? FontWeight.w800 : FontWeight.w500),
                                  ),
                                ],
                              ),
                            );
                          }).toList(),
                        ),
                      );
                      if (chosen == null) return;
                      try {
                        await widget.api.adminSetUserTheme(id, chosen);
                        _snack("Assigned '$chosen' theme to $email");
                        await _loadAll();
                        if (isSelf) {
                          await widget.onServiceStateChanged?.call();
                        }
                      } catch (e) {
                        _snack(e.toString());
                      }
                    },
                    style: OutlinedButton.styleFrom(
                      foregroundColor: themePreset.swatch,
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      minimumSize: Size.zero,
                    ),
                    icon: Icon(Icons.palette_rounded, size: 14, color: themePreset.swatch),
                    label: Text(themePreset.label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                  ),
                  OutlinedButton(
                    onPressed: () => _resetUserPassword(id, email),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      minimumSize: Size.zero,
                    ),
                    child: const Text('Reset PW', style: TextStyle(fontSize: 12)),
                  ),
                  if (!isSelf && !isSuperAdmin) ...[
                    OutlinedButton(
                      onPressed: () async {
                        try {
                          await widget.api.adminUpdateUserRole(id, !isAdmin);
                          _snack(isAdmin ? 'Removed Admin access for $email' : 'Made $email an Admin (share timetable only)');
                          await _loadAll();
                        } catch (e) {
                          _snack(e.toString());
                        }
                      },
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        minimumSize: Size.zero,
                      ),
                      child: Text(isAdmin ? 'Remove Admin' : 'Make Admin', style: const TextStyle(fontSize: 12)),
                    ),
                    OutlinedButton(
                      onPressed: () async {
                        final ok = await showDialog<bool>(
                          context: context,
                          builder: (ctx) => AlertDialog(
                            title: const Text('Delete User?'),
                            content: Text('Delete $email and all their timetables/logs?'),
                            actions: [
                              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
                              FilledButton(
                                onPressed: () => Navigator.pop(ctx, true),
                                style: FilledButton.styleFrom(backgroundColor: AppTheme.red),
                                child: const Text('Delete'),
                              ),
                            ],
                          ),
                        );
                        if (ok != true) return;
                        try {
                          await widget.api.adminDeleteUser(id);
                          _snack('Deleted $email');
                          await _loadAll();
                        } catch (e) {
                          _snack(e.toString());
                        }
                      },
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppTheme.red,
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        minimumSize: Size.zero,
                      ),
                      child: const Text('Delete', style: TextStyle(fontSize: 12)),
                    ),
                  ],
                ],
              ),
            ],
          ),
        );
      }),
    ];
  }

  List<Widget> _buildTimetablesSection() {
    if (_timetables.isEmpty) {
      return const [GlassCard(child: Text('No timetables uploaded yet.', style: TextStyle(color: AppTheme.textSecondary)))];
    }
    return _timetables.map((t) {
      final active = t['is_active'] == true;
      return GlassCard(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        borderRadius: 18,
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(t['filename'] as String? ?? 'Timetable', style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700)),
                  Text(
                    '${t['user_name']} (${t['user_email']}) · v${t['version']} · ${t['class_count']} slots · ${t['extraction_method']}',
                    style: const TextStyle(fontSize: 12, color: AppTheme.textMuted),
                  ),
                ],
              ),
            ),
            StatusBadge(
              label: active ? 'ACTIVE' : 'OLD',
              color: active ? AppTheme.green : AppTheme.textSecondary,
              background: active ? AppTheme.greenSoft : const Color(0x120F172A),
            ),
          ],
        ),
      );
    }).toList();
  }

  List<Widget> _buildLogsSection() {
    return [
      Row(
        children: [
          Expanded(
            child: DropdownButtonFormField<String>(
              initialValue: _logChannel,
              decoration: const InputDecoration(labelText: 'Channel', contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8)),
              items: const ['all', 'whatsapp', 'sms', 'android']
                  .map((c) => DropdownMenuItem(value: c, child: Text(c.toUpperCase())))
                  .toList(),
              onChanged: (v) {
                setState(() => _logChannel = v ?? 'all');
                _loadAll();
              },
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: DropdownButtonFormField<String>(
              initialValue: _logStatus,
              decoration: const InputDecoration(labelText: 'Status', contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8)),
              items: const ['all', 'sent', 'simulated', 'failed', 'skipped']
                  .map((s) => DropdownMenuItem(value: s, child: Text(s.toUpperCase())))
                  .toList(),
              onChanged: (v) {
                setState(() => _logStatus = v ?? 'all');
                _loadAll();
              },
            ),
          ),
        ],
      ),
      const SizedBox(height: 10),
      if (_logs.isEmpty)
        const GlassCard(child: Text('No notification logs found.', style: TextStyle(color: AppTheme.textSecondary))),
      ..._logs.map((n) {
        final st = n['status'] as String? ?? '';
        final color = st == 'sent' ? AppTheme.green : st == 'simulated' ? AppTheme.accent : st == 'failed' ? AppTheme.red : AppTheme.textSecondary;
        final bg = st == 'sent' ? AppTheme.greenSoft : st == 'simulated' ? AppTheme.accentSoft : st == 'failed' ? AppTheme.redSoft : const Color(0x120F172A);
        return GlassCard(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.all(13),
          borderRadius: 16,
          onTap: () => showDialog(
            context: context,
            builder: (ctx) => AlertDialog(
              title: Text('${(n['channel'] ?? '').toString().toUpperCase()} · ${n['user_email']}'),
              content: SingleChildScrollView(child: Text(n['message'] as String? ?? '')),
              actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close'))],
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      '${n['user_name']} · ${(n['channel'] ?? '').toString().toUpperCase()}',
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  StatusBadge(label: st, color: color, background: bg),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                '${_fmtIST(n['sent_at'] as String? ?? '')} IST${(n['error_message'] as String? ?? '').isNotEmpty ? " · ${n['error_message']}" : ""}',
                style: TextStyle(fontSize: 11.5, color: (n['error_message'] as String? ?? '').isNotEmpty ? AppTheme.red : AppTheme.textMuted),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        );
      }),
    ];
  }

  Widget _buildSystemSection() {
    final sched = (_system['scheduler'] as Map<String, dynamic>?) ?? {};
    final rows = [
      ('Database', '${_system['database'] ?? '—'}'),
      ('Timezone', '${_system['timezone'] ?? 'Asia/Kolkata'}'),
      ('Global Service', _globalPaused ? 'STOPPED' : 'ACTIVE'),
      ('Scheduler', sched['running'] == true ? 'Running' : 'Stopped'),
      ('WhatsApp Mode', _system['whatsapp_test_mode'] == true ? 'Test Mode' : 'Live Cloud API'),
      ('SMS Mode', _system['sms_test_mode'] == true ? 'Test Mode' : 'Live SMS'),
      ('OCR (Tesseract)', _system['ocr_available'] == true ? 'Available' : 'Not Installed'),
      ('AI Fallback', _system['ai_configured'] == true ? 'Configured' : 'Optional'),
    ];
    return GlassCard(
      child: Column(
        children: rows
            .map(
              (r) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 7),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(r.$1, style: const TextStyle(color: AppTheme.textMuted, fontSize: 13.5)),
                    Text(r.$2, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                  ],
                ),
              ),
            )
            .toList(),
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat(this.label, this.value);
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
      borderRadius: 15,
      child: Column(
        children: [
          Text(value, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          Text(label, style: const TextStyle(fontSize: 10.5, color: AppTheme.textMuted, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}
