import 'package:flutter/material.dart';

import '../../../data/models/timetable_models.dart';
import '../../../data/services/android_system_service.dart';
import '../../../data/services/api_service.dart';
import '../../../data/services/notification_service.dart';
import '../../core/glass_widgets.dart';
import '../../core/theme.dart';
import 'notification_theme_studio_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    required this.api,
    required this.dashboard,
    required this.settings,
    required this.scheduledAlarmCount,
    required this.onSettingsSaved,
    required this.onOpenHistory,
    required this.onLogout,
  });

  final ApiService api;
  final DashboardData? dashboard;
  final NotificationSettingsModel? settings;
  final int scheduledAlarmCount;
  final Future<void> Function(NotificationSettingsModel updated, {bool syncedToCloud}) onSettingsSaved;
  final VoidCallback onOpenHistory;
  final Future<void> Function() onLogout;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> with WidgetsBindingObserver {
  final _android = AndroidSystemService();
  final _phoneCtrl = TextEditingController();

  bool _androidEnabled = true;
  bool _waEnabled = false;
  bool _smsEnabled = false;
  bool _smsFallback = true;
  bool _consent = false;
  bool _firstReminder = false;
  bool _perClassReminder = false;
  int _perClassMinutes = 10;
  bool _tomorrowPreview = false;
  bool _changeAlert = true;
  String _deliveryMode = 'whatsapp_only';
  String _dailyTime = '07:00';
  String _tomorrowTime = '21:00';
  bool _phoneVerified = false;
  bool _waTestMode = true;
  bool _smsTestMode = true;

  bool _notifPermGranted = false;
  bool _exactAlarmGranted = false;
  bool _batteryIgnored = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _syncFromWidget();
    _refreshPermissions();
  }

  @override
  void didUpdateWidget(covariant SettingsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.settings != widget.settings && widget.settings != null && !_saving) {
      _syncFromWidget();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Re-check permissions automatically whenever user returns from Android Settings!
    if (state == AppLifecycleState.resumed) {
      _refreshPermissions();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _phoneCtrl.dispose();
    super.dispose();
  }

  void _syncFromWidget() {
    final s = widget.settings;
    if (s == null) return;
    _phoneCtrl.text = s.phoneNumber;
    _androidEnabled = s.androidNotificationsEnabled;
    _waEnabled = s.whatsappEnabled;
    _smsEnabled = s.smsEnabled;
    _smsFallback = s.smsFallbackEnabled;
    _consent = s.whatsappConsent;
    _firstReminder = s.firstClassReminderEnabled;
    _perClassReminder = s.perClassReminderEnabled;
    _perClassMinutes = s.perClassReminderMinutes;
    _tomorrowPreview = s.tomorrowPreviewEnabled;
    _changeAlert = s.changeAlertEnabled;
    _deliveryMode = s.deliveryMode;
    _dailyTime = s.notificationTime;
    _tomorrowTime = s.tomorrowPreviewTime;
    _phoneVerified = s.phoneVerified;
    _waTestMode = s.whatsappTestMode;
    _smsTestMode = s.smsTestMode;
  }

  Future<void> _refreshPermissions() async {
    final np = await _android.isNotificationPermissionGranted();
    final ea = await _android.canScheduleExactAlarms();
    final bi = await _android.isIgnoringBatteryOptimizations();
    if (mounted) {
      setState(() {
        _notifPermGranted = np;
        _exactAlarmGranted = ea;
        _batteryIgnored = bi;
      });
    }
  }

  NotificationSettingsModel _buildCurrentModel() => NotificationSettingsModel(
        phoneNumber: _phoneCtrl.text.trim(),
        phoneVerified: _phoneVerified,
        whatsappConsent: _consent,
        timezone: widget.settings?.timezone ?? 'Asia/Kolkata',
        notificationTime: _dailyTime,
        whatsappEnabled: _waEnabled,
        smsEnabled: _smsEnabled,
        smsFallbackEnabled: _smsFallback,
        androidNotificationsEnabled: _androidEnabled,
        deliveryMode: _deliveryMode,
        firstClassReminderEnabled: _firstReminder,
        perClassReminderEnabled: _perClassReminder,
        perClassReminderMinutes: _perClassMinutes,
        changeAlertEnabled: _changeAlert,
        tomorrowPreviewEnabled: _tomorrowPreview,
        tomorrowPreviewTime: _tomorrowTime,
        whatsappTestMode: _waTestMode,
        smsTestMode: _smsTestMode,
        smsConfigured: widget.settings?.smsConfigured ?? false,
        envConfigured: widget.settings?.envConfigured ?? false,
      );

  Future<void> _pickDailyTime() async {
    final parts = _dailyTime.split(':');
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: int.tryParse(parts.isNotEmpty ? parts[0] : '7') ?? 7,
        minute: int.tryParse(parts.length > 1 ? parts[1] : '0') ?? 0,
      ),
    );
    if (picked == null) return;
    final formatted =
        '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
    setState(() => _dailyTime = formatted);

    // Persist immediately on the phone & reschedule exact alarm right away
    // so switching tabs or closing the app NEVER loses the chosen time!
    await _saveSettings(silentIfCloudWarn: true);
  }

  Future<void> _saveSettings({bool silentIfCloudWarn = false}) async {
    setState(() => _saving = true);
    final localModel = _buildCurrentModel();
    // 1. Always persist locally & reschedule Android exact alarms FIRST (mark pending cloud sync)
    await widget.onSettingsSaved(localModel, syncedToCloud: false);

    // 2. Then sync to backend cloud (so WhatsApp/SMS also use the new time)
    try {
      final updated = await widget.api.updateSettings({
        'phone_number': localModel.phoneNumber,
        'whatsapp_consent': localModel.whatsappConsent,
        'notification_time': localModel.notificationTime,
        'android_notifications_enabled': localModel.androidNotificationsEnabled,
        'whatsapp_enabled': localModel.whatsappEnabled,
        'sms_enabled': localModel.smsEnabled,
        'sms_fallback_enabled': localModel.smsFallbackEnabled,
        'delivery_mode': localModel.deliveryMode,
        'first_class_reminder_enabled': localModel.firstClassReminderEnabled,
        'reminder_enabled': localModel.firstClassReminderEnabled,
        'per_class_reminder_enabled': localModel.perClassReminderEnabled,
        'per_class_reminder_minutes': localModel.perClassReminderMinutes,
        'change_alert_enabled': localModel.changeAlertEnabled,
        'tomorrow_preview_enabled': localModel.tomorrowPreviewEnabled,
        'tomorrow_preview_time': localModel.tomorrowPreviewTime,
      });
      await widget.onSettingsSaved(updated, syncedToCloud: true);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Notification time saved (${formatTime12h(updated.notificationTime)}) & alarms updated.',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              silentIfCloudWarn
                  ? 'Saved ${formatTime12h(_dailyTime)} on phone! Cloud sync pending.'
                  : 'Saved ${formatTime12h(_dailyTime)} on phone. Cloud error: $e',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _startPhoneVerification() async {
    try {
      final res = await widget.api.sendPhoneOtp();
      if (!mounted) return;
      final devOtp = res['dev_otp'] as String?;
      final codeCtrl = TextEditingController(text: devOtp ?? '');

      final code = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Verify Mobile Number'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                devOtp != null
                    ? 'SMS Test Mode active. Your 6-digit OTP is: $devOtp'
                    : 'Enter the 6-digit OTP sent via SMS to ${_phoneCtrl.text}.',
                style: const TextStyle(fontSize: 13.5),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: codeCtrl,
                keyboardType: TextInputType.number,
                maxLength: 6,
                decoration: const InputDecoration(labelText: '6-digit OTP'),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, codeCtrl.text.trim()), child: const Text('Verify')),
          ],
        ),
      );
      if (code == null || code.length != 6) return;
      await widget.api.verifyPhoneOtp(code);
      setState(() => _phoneVerified = true);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Phone number verified!')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }

  Future<void> _sendLocalTest() async {
    final granted = await _android.requestNotificationPermission();
    await _refreshPermissions();
    if (!granted) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Notification permission denied. Please enable it in Android Settings.')),
        );
      }
      return;
    }
    await NotificationService.instance.showInstantTestNotification(widget.dashboard);
    await widget.api.recordAndroidAck(
      notificationType: 'test',
      targetDate: widget.dashboard?.today.date ?? '',
      message: 'Local Android test notification fired successfully.',
    );
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Local Android notification triggered!')),
      );
    }
  }

  Future<void> _sendCloudTest(String channel) async {
    try {
      final res = await widget.api.sendTestNotification(channel: channel);
      if (mounted) {
        final msg = res['error'] != null && (res['error'] as String).isNotEmpty
            ? 'Error: ${res['error']}'
            : 'Cloud $channel test: ${res['status']}';
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 110),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'Notification Settings',
              style: TextStyle(fontSize: 25, fontWeight: FontWeight.w800, letterSpacing: -0.5),
            ),
            TextButton.icon(
              onPressed: widget.onOpenHistory,
              icon: const Icon(Icons.history_rounded, size: 18),
              label: const Text('History'),
            ),
          ],
        ),
        const SizedBox(height: 12),

        // Theme Mode (Light / Dark / Auto)
        ValueListenableBuilder<ThemeMode>(
          valueListenable: AppTheme.themeModeNotifier,
          builder: (context, mode, _) => GlassCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            borderRadius: 18,
            child: Row(
              children: [
                Icon(mode == ThemeMode.dark ? Icons.dark_mode_rounded : Icons.light_mode_rounded, color: AppTheme.accent),
                const SizedBox(width: 10),
                const Text('Appearance', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5)),
                const Spacer(),
                SegmentedButton<ThemeMode>(
                  showSelectedIcon: false,
                  style: const ButtonStyle(visualDensity: VisualDensity.compact),
                  segments: const [
                    ButtonSegment(value: ThemeMode.light, label: Text('Light', style: TextStyle(fontSize: 11.5))),
                    ButtonSegment(value: ThemeMode.dark, label: Text('Dark', style: TextStyle(fontSize: 11.5))),
                    ButtonSegment(value: ThemeMode.system, label: Text('Auto', style: TextStyle(fontSize: 11.5))),
                  ],
                  selected: {mode},
                  onSelectionChanged: (s) => AppTheme.setThemeMode(s.first),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),

        // 1. Android Permissions & Battery Restrictions Card
        GlassCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('Android Reliability Status', style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700)),
                  StatusBadge(
                    label: '${widget.scheduledAlarmCount} alarms',
                    color: AppTheme.accent,
                    background: AppTheme.accentSoft,
                  ),
                ],
              ),
              const SizedBox(height: 10),
              _PermissionRow(
                title: 'Notifications Permission',
                granted: _notifPermGranted,
                onFix: () async {
                  final ok = await _android.requestNotificationPermission();
                  if (!ok) await _android.openAppNotificationSettings();
                  await _refreshPermissions();
                },
              ),
              _PermissionRow(
                title: 'Exact Alarm Scheduling',
                granted: _exactAlarmGranted,
                onFix: () async {
                  await _android.openExactAlarmSettings();
                  await _refreshPermissions();
                },
              ),
              _PermissionRow(
                title: 'Unrestricted Battery',
                granted: _batteryIgnored,
                onFix: () async {
                  await _android.requestIgnoreBatteryOptimizations();
                  await _refreshPermissions();
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 2. Channels & Schedule Time
        GlassCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Daily Schedule & Channels', style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700)),
              const SizedBox(height: 10),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Daily Time (IST)', style: TextStyle(fontWeight: FontWeight.w600)),
                subtitle: const Text('Default 7:00 AM'),
                trailing: FilledButton.tonal(
                  onPressed: _pickDailyTime,
                  child: Text(formatTime12h(_dailyTime)),
                ),
              ),
              const Divider(height: 16),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Android Alerts', style: TextStyle(fontWeight: FontWeight.w600)),
                subtitle: const Text('Exact alarms · Auto reboot restore'),
                value: _androidEnabled,
                onChanged: (v) => setState(() => _androidEnabled = v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('WhatsApp', style: TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text(_waTestMode ? 'Test mode' : 'Live API'),
                value: _waEnabled,
                onChanged: (v) => setState(() => _waEnabled = v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('SMS', style: TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text(_smsTestMode ? 'Test mode' : 'Live SMS'),
                value: _smsEnabled,
                onChanged: (v) => setState(() => _smsEnabled = v),
              ),
              const SizedBox(height: 6),
              const Text('Mode', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppTheme.textSecondary)),
              const SizedBox(height: 8),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'whatsapp_only', label: Text('WhatsApp')),
                  ButtonSegment(value: 'sms_only', label: Text('SMS')),
                  ButtonSegment(value: 'both', label: Text('Both')),
                ],
                selected: {_deliveryMode},
                onSelectionChanged: (s) => setState(() => _deliveryMode = s.first),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('SMS Fallback', style: TextStyle(fontWeight: FontWeight.w600)),
                subtitle: const Text('Send SMS if WhatsApp fails'),
                value: _smsFallback,
                onChanged: (v) => setState(() => _smsFallback = v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Consent', style: TextStyle(fontWeight: FontWeight.w600)),
                subtitle: const Text('Allow WhatsApp & SMS alerts'),
                value: _consent,
                onChanged: (v) => setState(() => _consent = v),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 3. Phone Number & Verification Status
        GlassCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('Phone Verification', style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700)),
                  StatusBadge(
                    label: _phoneVerified ? 'Verified' : 'Unverified',
                    color: _phoneVerified ? AppTheme.green : AppTheme.amber,
                    background: _phoneVerified ? AppTheme.greenSoft : AppTheme.amberSoft,
                    icon: _phoneVerified ? Icons.verified_rounded : Icons.pending_outlined,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _phoneCtrl,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                  labelText: 'Mobile Number (with country code)',
                  hintText: '+919876543210',
                  prefixIcon: Icon(Icons.phone_outlined),
                ),
              ),
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerRight,
                child: OutlinedButton.icon(
                  onPressed: _startPhoneVerification,
                  icon: const Icon(Icons.sms_outlined, size: 17),
                  label: Text(_phoneVerified ? 'Re-verify OTP' : 'Verify via OTP'),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 4. Class Reminders
        GlassCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Class Reminders', style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700)),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('First Class (30 min)', style: TextStyle(fontWeight: FontWeight.w600)),
                value: _firstReminder,
                onChanged: (v) => setState(() => _firstReminder = v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Before Each Class', style: TextStyle(fontWeight: FontWeight.w600)),
                value: _perClassReminder,
                onChanged: (v) => setState(() => _perClassReminder = v),
              ),
              if (_perClassReminder)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Reminder lead time', style: TextStyle(fontSize: 13.5, color: AppTheme.textSecondary)),
                      DropdownButton<int>(
                        value: [5, 10, 15, 20, 30, 45, 60].contains(_perClassMinutes) ? _perClassMinutes : 10,
                        items: [5, 10, 15, 20, 30, 45, 60]
                            .map((m) => DropdownMenuItem(value: m, child: Text('$m min before')))
                            .toList(),
                        onChanged: (v) => setState(() => _perClassMinutes = v ?? 10),
                      ),
                    ],
                  ),
                ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Change Alerts', style: TextStyle(fontWeight: FontWeight.w600)),
                value: _changeAlert,
                onChanged: (v) => setState(() => _changeAlert = v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Tomorrow Preview', style: TextStyle(fontWeight: FontWeight.w600)),
                value: _tomorrowPreview,
                onChanged: (v) => setState(() => _tomorrowPreview = v),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        FilledButton(
          onPressed: _saving ? null : _saveSettings,
          child: _saving
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                )
              : const Text('Save Settings'),
        ),
        const SizedBox(height: 14),

        // 5. Notification Theme Studio (Live Lock-Screen Card Designer)
        GlassCard(
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => NotificationThemeStudioScreen(
                api: widget.api,
                dashboard: widget.dashboard,
              ),
            ),
          ),
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  gradient: AppTheme.heroGradient,
                  borderRadius: BorderRadius.circular(13),
                ),
                child: const Icon(Icons.auto_awesome_rounded, color: Colors.white, size: 22),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Notification Theme Studio', style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800)),
                    Text('8 themes · 10 card designs · quiet hours & sounds', style: TextStyle(fontSize: 11.5, color: AppTheme.textMuted)),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 6. Test Notifications
        GlassCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('Test Notifications', style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700)),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: _sendLocalTest,
                icon: const Icon(Icons.notifications_active_outlined),
                label: const Text('Test Android Alert'),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => _sendCloudTest('whatsapp'),
                      child: const Text('Test WhatsApp'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => _sendCloudTest('sms'),
                      child: const Text('Test SMS'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 6. Account
        GlassCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          child: ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.logout_rounded, color: AppTheme.red),
            title: const Text('Sign Out', style: TextStyle(color: AppTheme.red, fontWeight: FontWeight.w600)),
            onTap: widget.onLogout,
          ),
        ),
      ],
    );
  }
}

class _PermissionRow extends StatelessWidget {
  const _PermissionRow({required this.title, required this.granted, required this.onFix});
  final String title;
  final bool granted;
  final VoidCallback onFix;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Icon(
            granted ? Icons.check_circle_rounded : Icons.warning_amber_rounded,
            size: 19,
            color: granted ? AppTheme.green : AppTheme.amber,
          ),
          const SizedBox(width: 10),
          Expanded(child: Text(title, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500))),
          if (!granted)
            TextButton(onPressed: onFix, child: const Text('Enable'))
          else
            const Text('OK', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppTheme.green)),
        ],
      ),
    );
  }
}
