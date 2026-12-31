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
    this.initialNotice,
  });

  final ApiService api;
  final Future<void> Function(UserProfile user) onAuthenticated;
  final String? initialNotice;

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  bool _isRegister = false;
  bool _loading = false;
  String? _error;
  String? _pausedNotice;

  @override
  void initState() {
    super.initState();
    _pausedNotice = widget.initialNotice;
  }

  @override
  void didUpdateWidget(covariant AuthScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialNotice != oldWidget.initialNotice && widget.initialNotice != null) {
      _pausedNotice = widget.initialNotice;
    }
  }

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
    } on ApiException catch (e) {
      setState(() {
        if (e.isServicePaused) {
          _pausedNotice = e.message;
          _error = null;
        } else {
          _error = e.message;
        }
      });
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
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
              padding: const EdgeInsets.all(20),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Sleek Daymark Hero Banner with Campus Clock Tower Illustration (no backend URL exposed!)
                    ClipRRect(
                      borderRadius: BorderRadius.circular(26),
                      child: Container(
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [Color(0xFF281957), Color(0xFF5942D4)],
                          ),
                          borderRadius: BorderRadius.circular(26),
                          border: Border.all(color: const Color(0x38FFFFFF)),
                          boxShadow: const [
                            BoxShadow(color: Color(0x33281957), blurRadius: 28, offset: Offset(0, 14)),
                          ],
                        ),
                        child: Stack(
                          children: [
                            Positioned.fill(
                              child: Image.asset(
                                'assets/images/campus_hero.webp',
                                fit: BoxFit.cover,
                                alignment: Alignment.centerRight,
                                errorBuilder: (_, _, _) => const SizedBox.shrink(),
                              ),
                            ),
                            Positioned.fill(
                              child: const DecoratedBox(
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.centerLeft,
                                    end: Alignment.centerRight,
                                    colors: [
                                      Color(0xE823164C),
                                      Color(0xAD3D2A96),
                                      Color(0x285942D4),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.all(24),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      ClipRRect(
                                        borderRadius: BorderRadius.circular(15),
                                        child: Image.asset(
                                          'assets/images/daymark_logo.webp',
                                          width: 50,
                                          height: 50,
                                          fit: BoxFit.cover,
                                          errorBuilder: (_, _, _) => Container(
                                            width: 50,
                                            height: 50,
                                            color: const Color(0xFF5942D4),
                                            alignment: Alignment.center,
                                            child: const Text('D', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: Colors.white)),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      const Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              'Daymark',
                                              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: Colors.white),
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                            Text(
                                              'Smart Campus Schedule',
                                              style: TextStyle(fontSize: 11.8, color: Color(0xDDFFE0AD)),
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 22),
                                  const Text(
                                    'Upload once.\nNever miss a class.',
                                    style: TextStyle(
                                      fontSize: 28,
                                      fontWeight: FontWeight.w800,
                                      height: 1.12,
                                      letterSpacing: -0.7,
                                      color: Colors.white,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  const Text(
                                    'Android alarms · WhatsApp · SMS · IST',
                                    style: TextStyle(fontSize: 12.8, color: Color(0xEEFFFFFF)),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                    GlassCard(
                      padding: const EdgeInsets.all(22),
                      borderRadius: 24,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (_pausedNotice != null && _pausedNotice!.isNotEmpty) ...[
                            Container(
                              padding: const EdgeInsets.all(13),
                              margin: const EdgeInsets.only(bottom: 14),
                              decoration: BoxDecoration(
                                color: AppTheme.redSoft,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: const Color(0x55DC2626), width: 1.2),
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Icon(Icons.block_rounded, color: AppTheme.red, size: 20),
                                  const SizedBox(width: 9),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        const Text(
                                          'Service Stopped by Admin',
                                          style: TextStyle(color: AppTheme.red, fontWeight: FontWeight.w800, fontSize: 13),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          _pausedNotice!,
                                          style: const TextStyle(color: AppTheme.red, fontSize: 12.2, height: 1.35),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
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
