import 'package:flutter/material.dart';

import '../../../data/models/timetable_models.dart';
import '../../../data/services/api_service.dart';
import '../../core/glass_widgets.dart';
import '../../core/theme.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({
    super.key,
    required this.api,
    required this.onAuthenticated,
  });

  final ApiService api;
  final Future<void> Function(UserProfile user) onAuthenticated;

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  bool _isRegister = false;
  bool _loading = false;
  String? _error;

  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _passCtrl = TextEditingController();

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _phoneCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final UserProfile user = _isRegister
          ? await widget.api.register(
              name: _nameCtrl.text,
              email: _emailCtrl.text,
              password: _passCtrl.text,
              phoneNumber: _phoneCtrl.text,
            )
          : await widget.api.login(
              email: _emailCtrl.text,
              password: _passCtrl.text,
            );
      await widget.onAuthenticated(user);
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _editServerUrl() async {
    final ctrl = TextEditingController(text: widget.api.baseUrl);
    final saved = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Backend Server URL'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Use http://10.0.2.2:8000 for Android emulator, or your PC LAN IP / HTTPS cloud URL on a physical phone.',
              style: TextStyle(fontSize: 13, color: AppTheme.textSecondary),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: ctrl,
              decoration: const InputDecoration(
                labelText: 'FastAPI URL',
                hintText: 'http://192.168.1.10:8000',
              ),
              keyboardType: TextInputType.url,
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, ctrl.text), child: const Text('Save')),
        ],
      ),
    );
    if (saved != null && saved.trim().isNotEmpty) {
      await widget.api.setBaseUrl(saved);
      if (!mounted) return;
      setState(() {});
      try {
        final h = await widget.api.health();
        final dbKind = h['database'] ?? 'OK';
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Saved & connected to ${widget.api.baseUrl} ($dbKind)')),
          );
        }
      } catch (_) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Saved ${widget.api.baseUrl} — waking server or check URL.')),
          );
        }
      }
    }
  }

  Future<void> _openForgotPasswordDialog() async {
    final emailCtrl = TextEditingController(text: _emailCtrl.text.trim());
    final codeCtrl = TextEditingController();
    final newPassCtrl = TextEditingController();
    int step = 1;
    bool busy = false;
    String? devOtp;
    String? errMsg;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: const Text('Reset Password'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (step == 1) ...[
                  const Text(
                    'Enter your registered email to receive a 6-digit password reset OTP.',
                    style: TextStyle(fontSize: 13, color: AppTheme.textSecondary),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: emailCtrl,
                    keyboardType: TextInputType.emailAddress,
                    decoration: const InputDecoration(labelText: 'Email'),
                  ),
                ] else ...[
                  if (devOtp != null) ...[
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppTheme.amberSoft,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        'SMS Test Mode OTP: $devOtp',
                        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: AppTheme.amber),
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                  TextField(
                    controller: codeCtrl,
                    keyboardType: TextInputType.number,
                    maxLength: 6,
                    decoration: const InputDecoration(labelText: '6-digit OTP'),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: newPassCtrl,
                    obscureText: true,
                    decoration: const InputDecoration(labelText: 'New Password (min 6 chars)'),
                  ),
                ],
                if (errMsg != null) ...[
                  const SizedBox(height: 10),
                  Text(errMsg!, style: const TextStyle(fontSize: 12.5, color: AppTheme.red)),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: busy ? null : () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(
              onPressed: busy
                  ? null
                  : () async {
                      setDlg(() {
                        busy = true;
                        errMsg = null;
                      });
                      try {
                        if (step == 1) {
                          final res = await widget.api.requestPasswordReset(emailCtrl.text);
                          devOtp = res['dev_otp'] as String?;
                          if (devOtp != null) codeCtrl.text = devOtp!;
                          setDlg(() => step = 2);
                        } else {
                          await widget.api.confirmPasswordReset(
                            email: emailCtrl.text,
                            code: codeCtrl.text,
                            newPassword: newPassCtrl.text,
                          );
                          if (ctx.mounted) Navigator.pop(ctx);
                          if (mounted) {
                            _emailCtrl.text = emailCtrl.text.trim();
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Password reset! Sign in with your new password.')),
                            );
                          }
                        }
                      } catch (e) {
                        setDlg(() => errMsg = e.toString());
                      } finally {
                        if (ctx.mounted) setDlg(() => busy = false);
                      }
                    },
              child: Text(step == 1 ? 'Send OTP' : 'Reset Password'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: LiquidBackground(
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(22),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 42,
                              height: 42,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(13),
                                gradient: const LinearGradient(
                                  colors: [Color(0xFF0F172A), Color(0xFF2563EB)],
                                ),
                              ),
                              child: const Icon(Icons.calendar_today_rounded, color: Colors.white, size: 20),
                            ),
                            const SizedBox(width: 10),
                            const Text(
                              'Smart Timetable AI',
                              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: AppTheme.textPrimary),
                            ),
                          ],
                        ),
                        IconButton(
                          tooltip: 'Backend Server URL',
                          onPressed: _editServerUrl,
                          icon: const Icon(Icons.dns_rounded, color: AppTheme.textSecondary),
                        ),
                      ],
                    ),
                    const SizedBox(height: 28),
                    const Text(
                      'Upload once.\nWake up prepared.',
                      style: TextStyle(
                        fontSize: 32,
                        fontWeight: FontWeight.w800,
                        height: 1.12,
                        letterSpacing: -0.8,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      'Exact Android alarms, cloud WhatsApp & SMS alerts every morning in IST — even when the app is closed.',
                      style: TextStyle(fontSize: 14.5, color: AppTheme.textSecondary, height: 1.45),
                    ),
                    const SizedBox(height: 24),
                    GlassCard(
                      padding: const EdgeInsets.all(22),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SegmentedButton<bool>(
                            segments: const [
                              ButtonSegment(value: false, label: Text('Sign In')),
                              ButtonSegment(value: true, label: Text('Create Account')),
                            ],
                            selected: {_isRegister},
                            onSelectionChanged: (s) => setState(() {
                              _isRegister = s.first;
                              _error = null;
                            }),
                          ),
                          const SizedBox(height: 18),
                          if (_isRegister) ...[
                            TextField(
                              controller: _nameCtrl,
                              decoration: const InputDecoration(labelText: 'Full Name', prefixIcon: Icon(Icons.person_outline)),
                            ),
                            const SizedBox(height: 12),
                          ],
                          TextField(
                            controller: _emailCtrl,
                            keyboardType: TextInputType.emailAddress,
                            decoration: const InputDecoration(labelText: 'Email', prefixIcon: Icon(Icons.email_outlined)),
                          ),
                          const SizedBox(height: 12),
                          if (_isRegister) ...[
                            TextField(
                              controller: _phoneCtrl,
                              keyboardType: TextInputType.phone,
                              decoration: const InputDecoration(
                                labelText: 'WhatsApp / SMS Number',
                                hintText: '+919876543210',
                                prefixIcon: Icon(Icons.phone_outlined),
                              ),
                            ),
                            const SizedBox(height: 12),
                          ],
                          TextField(
                            controller: _passCtrl,
                            obscureText: true,
                            decoration: const InputDecoration(labelText: 'Password', prefixIcon: Icon(Icons.lock_outline)),
                          ),
                          if (_error != null) ...[
                            const SizedBox(height: 12),
                            Container(
                              padding: const EdgeInsets.all(11),
                              decoration: BoxDecoration(
                                color: AppTheme.redSoft,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(_error!, style: const TextStyle(color: AppTheme.red, fontSize: 13)),
                            ),
                          ],
                          const SizedBox(height: 18),
                          FilledButton(
                            onPressed: _loading ? null : _submit,
                            child: _loading
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                  )
                                : Text(_isRegister ? 'Create Account' : 'Sign In'),
                          ),
                          if (!_isRegister) ...[
                            const SizedBox(height: 6),
                            TextButton(
                              onPressed: _openForgotPasswordDialog,
                              child: const Text('Forgot password?'),
                            ),
                          ],
                          const SizedBox(height: 6),
                          Text(
                            'Server: ${widget.api.baseUrl}',
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontSize: 11.5, color: AppTheme.textMuted),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
