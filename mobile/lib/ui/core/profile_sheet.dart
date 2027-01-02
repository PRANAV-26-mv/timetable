import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/models/festival_garden_models.dart';
import '../../data/models/timetable_models.dart';
import '../../data/services/android_system_service.dart';
import 'glass_widgets.dart';
import 'theme.dart';

/// Round monogram user profile button shown in the top-right header.
class ProfileAvatarButton extends StatelessWidget {
  const ProfileAvatarButton({
    super.key,
    required this.name,
    required this.onTap,
    this.isSuperAdmin = false,
    this.isAdmin = false,
  });

  final String name;
  final VoidCallback onTap;
  final bool isSuperAdmin;
  final bool isAdmin;

  @override
  Widget build(BuildContext context) {
    final initial = name.trim().isNotEmpty ? name.trim()[0].toUpperCase() : 'U';
    return Semantics(
      button: true,
      label: 'Profile',
      child: Material(
        color: Colors.transparent,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: () {
            HapticFeedback.lightImpact();
            AndroidSystemService().playSound('click');
            onTap();
          },
          child: Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: AppTheme.heroGradient,
              border: Border.all(
                color: (isSuperAdmin || isAdmin) ? AppTheme.gold : const Color(0x99FFFFFF),
                width: 2.0,
              ),
              boxShadow: const [
                BoxShadow(color: Color(0x28062422), blurRadius: 10, offset: Offset(0, 4)),
              ],
            ),
            child: Center(
              child: Text(
                initial,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Opens a crisp Profile Details modal sheet with one-tap access to every APK feature.
Future<void> showProfileSheet(
  BuildContext context, {
  required UserProfile user,
  required DashboardData? dashboard,
  required int scheduledAlarmCount,
  required VoidCallback onOpenCard,
  required VoidCallback onAddReminder,
  required VoidCallback onGoMonthly,
  required VoidCallback onGoUpload,
  required VoidCallback onGoSettings,
  required VoidCallback onGoHistory,
  VoidCallback? onGoAdmin,
  Future<void> Function(String themeKey)? onSetOwnTheme,
  required Future<void> Function() onLogout,
}) async {
  final initial = user.name.trim().isNotEmpty ? user.name.trim()[0].toUpperCase() : 'U';
  final roleLabel = user.isSuperAdmin
      ? 'SUPER ADMIN'
      : user.isAdmin
          ? 'ADMIN'
          : 'STUDENT';
  final roleColor = user.isSuperAdmin
      ? AppTheme.gold
      : user.isAdmin
          ? AppTheme.accentBright
          : const Color(0xFF99F6E4);

  await showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Close profile',
    barrierColor: const Color(0x73000000),
    transitionDuration: const Duration(milliseconds: 280),
    transitionBuilder: (ctx, anim, _, child) {
      final curved = CurvedAnimation(parent: anim, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic);
      return SlideTransition(
        position: Tween<Offset>(begin: const Offset(1, 0), end: Offset.zero).animate(curved),
        child: child,
      );
    },
    pageBuilder: (ctx, _, _) => Align(
      alignment: Alignment.centerRight,
      child: Material(
        color: Colors.transparent,
        child: Container(
          width: (MediaQuery.of(ctx).size.width * 0.86).clamp(280.0, 360.0),
          height: MediaQuery.of(ctx).size.height,
          decoration: BoxDecoration(
            color: AppTheme.sheetBg(ctx),
            borderRadius: const BorderRadius.horizontal(left: Radius.circular(28)),
            boxShadow: const [BoxShadow(color: Color(0x44000000), blurRadius: 28, offset: Offset(-8, 0))],
          ),
          child: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Profile', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                      IconButton(
                        tooltip: 'Close',
                        onPressed: () => Navigator.pop(ctx),
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),

            // Profile Header Card
            GlassCard(
              gradient: AppTheme.cardGradientDark,
              padding: const EdgeInsets.all(20),
              borderRadius: 24,
              child: Row(
                children: [
                  Container(
                    width: 60,
                    height: 60,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: const Color(0x28FFFFFF),
                      border: Border.all(color: AppTheme.gold, width: 2.0),
                    ),
                    child: Center(
                      child: Text(
                        initial,
                        style: const TextStyle(color: Colors.white, fontSize: 25, fontWeight: FontWeight.w900),
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          user.name,
                          style: const TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w800),
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          user.email,
                          style: const TextStyle(color: Color(0xCCFFFFFF), fontSize: 12.4),
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            StatusBadge(
                              label: roleLabel,
                              color: roleColor,
                              background: const Color(0x26FFFFFF),
                            ),
                            StatusBadge(
                              label: user.isServiceStopped ? 'STOPPED' : 'ACTIVE',
                              color: user.isServiceStopped ? const Color(0xFFFCA5A5) : const Color(0xFF6EE7B7),
                              background: user.isServiceStopped ? const Color(0x33EF4444) : const Color(0x2B10B981),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // Details Grid
            GlassCard(
              padding: const EdgeInsets.all(14),
              borderRadius: 18,
              child: Column(
                children: [
                  _DetailRow(
                    icon: Icons.phone_outlined,
                    label: 'Phone',
                    value: user.phoneNumber.isNotEmpty ? user.phoneNumber : 'Not set',
                    trailing: user.phoneVerified
                        ? const StatusBadge(label: 'Verified', color: AppTheme.green, background: AppTheme.greenSoft)
                        : null,
                  ),
                  const Divider(height: 14),
                  _DetailRow(
                    icon: Icons.public_rounded,
                    label: 'Timezone',
                    value: user.timezone,
                  ),
                  const Divider(height: 14),
                  _DetailRow(
                    icon: Icons.layers_outlined,
                    label: 'Timetable',
                    value: (dashboard?.timetableVersion ?? 0) > 0
                        ? 'v${dashboard!.timetableVersion} · ${dashboard.totalSubjects} subjects'
                        : 'None',
                  ),
                  const Divider(height: 14),
                  _DetailRow(
                    icon: Icons.alarm_on_rounded,
                    label: 'Alarms',
                    value: '$scheduledAlarmCount active',
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Appearance: Light / Dark / Auto + AMOLED Black + Custom Colour Themes
            ValueListenableBuilder<int>(
              valueListenable: AppTheme.revisionNotifier,
              builder: (ctx, _, _) {
                final mode = AppTheme.themeModeNotifier.value;
                final amoled = AppTheme.amoledNotifier.value;
                final preset = AppTheme.accentPreset;
                return GlassCard(
                  padding: const EdgeInsets.all(14),
                  borderRadius: 18,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Icon(
                            mode == ThemeMode.dark ? Icons.dark_mode_rounded : Icons.palette_rounded,
                            size: 19,
                            color: AppTheme.accent,
                          ),
                          const SizedBox(width: 8),
                          const Text('Appearance', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800)),
                          const Spacer(),
                          SegmentedButton<ThemeMode>(
                            showSelectedIcon: false,
                            style: ButtonStyle(
                              visualDensity: VisualDensity.compact,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              padding: WidgetStateProperty.all(const EdgeInsets.symmetric(horizontal: 8)),
                            ),
                            segments: const [
                              ButtonSegment(value: ThemeMode.light, label: Text('Light', style: TextStyle(fontSize: 11))),
                              ButtonSegment(value: ThemeMode.dark, label: Text('Dark', style: TextStyle(fontSize: 11))),
                              ButtonSegment(value: ThemeMode.system, label: Text('Auto', style: TextStyle(fontSize: 11))),
                            ],
                            selected: {mode},
                            onSelectionChanged: (s) {
                              HapticFeedback.selectionClick();
                              AppTheme.setThemeMode(s.first);
                            },
                          ),
                        ],
                      ),
                      const Divider(height: 18),
                      Row(
                        children: [
                          const Icon(Icons.contrast_rounded, size: 18, color: AppTheme.textMuted),
                          const SizedBox(width: 8),
                          const Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('AMOLED Pure Black', style: TextStyle(fontSize: 12.8, fontWeight: FontWeight.w700)),
                                Text('True #000000 battery-saving dark', style: TextStyle(fontSize: 10.8, color: AppTheme.textMuted)),
                              ],
                            ),
                          ),
                          Switch.adaptive(
                            value: amoled,
                            onChanged: (v) {
                              HapticFeedback.selectionClick();
                              AppTheme.setAmoled(v);
                            },
                          ),
                        ],
                      ),
                      const Divider(height: 18),
                      ValueListenableBuilder<bool>(
                        valueListenable: FestivalGardenCache.animationsEnabled,
                        builder: (_, animOn, _) => Row(
                          children: [
                            const Icon(Icons.auto_awesome_rounded, size: 18, color: AppTheme.textMuted),
                            const SizedBox(width: 8),
                            const Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('Festive Animations', style: TextStyle(fontSize: 12.8, fontWeight: FontWeight.w700)),
                                  Text('Fireworks, petals & garden sway', style: TextStyle(fontSize: 10.8, color: AppTheme.textMuted)),
                                ],
                              ),
                            ),
                            Switch.adaptive(
                              value: animOn,
                              onChanged: (v) {
                                HapticFeedback.selectionClick();
                                FestivalGardenCache.setAnimationsEnabled(v);
                              },
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                      if (user.isSuperAdmin) ...[
                        const Text('Colour Theme (Super Admin)', style: TextStyle(fontSize: 11.8, fontWeight: FontWeight.w700, color: AppTheme.textMuted)),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: AccentPreset.values.map((p) {
                            final active = preset == p;
                            return GestureDetector(
                              onTap: () async {
                                HapticFeedback.selectionClick();
                                await AppTheme.setAccentPreset(p);
                                if (onSetOwnTheme != null) {
                                  try {
                                    await onSetOwnTheme(p.name);
                                  } catch (_) {}
                                }
                              },
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 180),
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                decoration: BoxDecoration(
                                  color: active ? p.swatch.withValues(alpha: 0.16) : Colors.transparent,
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(
                                    color: active ? p.swatch : AppTheme.cardBorder(ctx),
                                    width: active ? 1.8 : 1.0,
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      width: 14,
                                      height: 14,
                                      decoration: BoxDecoration(color: p.swatch, shape: BoxShape.circle),
                                      child: active
                                          ? const Icon(Icons.check_rounded, size: 10, color: Colors.white)
                                          : null,
                                    ),
                                    const SizedBox(width: 5),
                                    Text(
                                      p.label,
                                      style: TextStyle(
                                        fontSize: 11.2,
                                        fontWeight: active ? FontWeight.w800 : FontWeight.w600,
                                        color: AppTheme.inkPrimary(ctx),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                      ] else ...[
                        Row(
                          children: [
                            Container(
                              width: 12,
                              height: 12,
                              decoration: BoxDecoration(color: AppTheme.accent, shape: BoxShape.circle),
                            ),
                            const SizedBox(width: 7),
                            Expanded(
                              child: Text(
                                'Colour theme (${preset.label}) · Managed by Super Admin',
                                style: const TextStyle(fontSize: 11.2, color: AppTheme.textMuted, fontWeight: FontWeight.w600),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                );
              },
            ),
            const SizedBox(height: 14),

            // Quick Access Grid (everything in 1 tap!)
            const Text(
              'Quick Access',
              style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: AppTheme.textSecondary),
            ),
            const SizedBox(height: 10),
            GridView.count(
              crossAxisCount: 3,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              childAspectRatio: 1.15,
              children: [
                _QuickTile(Icons.credit_card_rounded, 'Pass', () {
                  Navigator.pop(ctx);
                  onOpenCard();
                }),
                _QuickTile(Icons.add_alarm_rounded, 'Remind', () {
                  Navigator.pop(ctx);
                  onAddReminder();
                }),
                _QuickTile(Icons.calendar_month_rounded, 'Month', () {
                  Navigator.pop(ctx);
                  onGoMonthly();
                }),
                _QuickTile(Icons.upload_file_rounded, 'Upload', () {
                  Navigator.pop(ctx);
                  onGoUpload();
                }),
                _QuickTile(Icons.tune_rounded, 'Settings', () {
                  Navigator.pop(ctx);
                  onGoSettings();
                }),
                _QuickTile(Icons.history_rounded, 'History', () {
                  Navigator.pop(ctx);
                  onGoHistory();
                }),
              ],
            ),

            if (onGoAdmin != null) ...[
              const SizedBox(height: 10),
              FilledButton.tonalIcon(
                onPressed: () {
                  Navigator.pop(ctx);
                  onGoAdmin();
                },
                style: FilledButton.styleFrom(
                  backgroundColor: AppTheme.accentSoft,
                  foregroundColor: AppTheme.accent,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
                icon: Icon(user.isSuperAdmin ? Icons.admin_panel_settings_rounded : Icons.share_rounded, size: 18),
                label: Text(user.isSuperAdmin ? 'Super Admin Panel' : 'Share Timetable'),
              ),
            ],
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: () async {
                Navigator.pop(ctx);
                await onLogout();
              },
              style: OutlinedButton.styleFrom(
                foregroundColor: AppTheme.red,
                side: const BorderSide(color: Color(0x44DC2626)),
              ),
              icon: const Icon(Icons.logout_rounded, size: 18),
              label: const Text('Sign Out'),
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

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.icon, required this.label, required this.value, this.trailing});
  final IconData icon;
  final String label;
  final String value;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 18, color: AppTheme.accent),
        const SizedBox(width: 10),
        Text(label, style: const TextStyle(fontSize: 13, color: AppTheme.textMuted, fontWeight: FontWeight.w600)),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: AppTheme.inkPrimary(context)),
            overflow: TextOverflow.ellipsis,
          ),
        ),
        if (trailing != null) ...[
          const SizedBox(width: 6),
          trailing!,
        ],
      ],
    );
  }
}

class _QuickTile extends StatelessWidget {
  const _QuickTile(this.icon, this.label, this.onTap);
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
      borderRadius: 16,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 22, color: AppTheme.accent),
          const SizedBox(height: 6),
          Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppTheme.inkPrimary(context))),
        ],
      ),
    );
  }
}
