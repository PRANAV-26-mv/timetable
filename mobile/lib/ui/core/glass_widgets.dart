import 'dart:ui';

import 'package:flutter/material.dart';

import '../../data/services/android_system_service.dart';
import 'theme.dart';

/// Clean elevated pearl card tuned for silky 60/120fps scrolling.
/// Enable [useBlur] only for fixed overlays (floating bottom nav bar).
class GlassCard extends StatelessWidget {
  const GlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.margin,
    this.borderRadius = 22,
    this.tintColor,
    this.gradient,
    this.borderColor,
    this.useBlur = false,
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;
  final double borderRadius;
  final Color? tintColor;
  final Gradient? gradient;
  final Color? borderColor;
  final bool useBlur;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(borderRadius);
    final dark = AppTheme.isDark(context);
    final box = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: gradient != null
            ? null
            : (tintColor ?? (useBlur ? AppTheme.navTint : AppTheme.cardBg(context))),
        gradient: gradient,
        borderRadius: radius,
        border: Border.all(
          color: borderColor ?? (gradient != null ? const Color(0x28FFFFFF) : AppTheme.cardBorder(context)),
          width: 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: gradient != null
                ? const Color(0x30052320)
                : (dark ? const Color(0x33000000) : const Color(0x0D062422)),
            blurRadius: gradient != null ? 26 : 18,
            offset: Offset(0, gradient != null ? 11 : 5),
          ),
        ],
      ),
      child: child,
    );

    final content = useBlur
        ? ClipRRect(
            borderRadius: radius,
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
              child: box,
            ),
          )
        : box;

    return Container(
      margin: margin,
      child: onTap != null
          ? Material(
              color: Colors.transparent,
              borderRadius: radius,
              child: InkWell(
                borderRadius: radius,
                onTap: () {
                  AndroidSystemService().playSound('click');
                  onTap!();
                },
                child: content,
              ),
            )
          : content,
    );
  }
}

class StatusBadge extends StatelessWidget {
  const StatusBadge({
    super.key,
    required this.label,
    this.color = AppTheme.textSecondary,
    this.background = const Color(0x120F172A),
    this.icon,
  });

  final String label;
  final Color color;
  final Color background;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: color),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: color),
          ),
        ],
      ),
    );
  }
}

/// Dynamic role-aware soft canvas matching Student (blue), Admin (teal), or Super Admin (violet-gold).
class LiquidBackground extends StatelessWidget {
  const LiquidBackground({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final dark = AppTheme.isDark(context);
    if (AppTheme.isAmoled(context)) {
      return ColoredBox(color: const Color(0xFF000000), child: child);
    }
    final colors = dark
        ? [AppTheme.sheetBg(context), Theme.of(context).scaffoldBackgroundColor, AppTheme.sheetBg(context)]
        : [AppTheme.bgTop, AppTheme.bg, AppTheme.bgBottom];
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: colors,
        ),
      ),
      child: child,
    );
  }
}

String formatTime12h(String hhmm) {
  final parts = hhmm.split(':');
  if (parts.length != 2) return hhmm;
  final h = int.tryParse(parts[0]);
  final m = int.tryParse(parts[1]);
  if (h == null || m == null) return hhmm;
  final suffix = h < 12 ? 'AM' : 'PM';
  final h12 = h % 12 == 0 ? 12 : h % 12;
  return '$h12:${m.toString().padLeft(2, '0')} $suffix';
}

const List<String> kCollegeDays = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
];
