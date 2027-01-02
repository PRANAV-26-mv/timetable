import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'app_feedback.dart';
import 'glass_widgets.dart';
import 'theme.dart';

/// Animated circular Daily Progress indicator displaying completed, remaining,
/// total classes, and percentage. Automatically reflects today's live state.
class DailyProgressCard extends StatelessWidget {
  const DailyProgressCard({
    super.key,
    required this.done,
    required this.total,
    required this.ratio,
    this.subtitle,
  });

  final int done;
  final int total;
  final double ratio;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final remaining = (total - done).clamp(0, total);
    final pct = (ratio * 100).round();
    final animDur = AppFeedback.duration(context, 650);

    return GlassCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      borderRadius: 20,
      child: Row(
        children: [
          SizedBox(
            width: 72,
            height: 72,
            child: TweenAnimationBuilder<double>(
              tween: Tween<double>(begin: 0, end: ratio.clamp(0.0, 1.0)),
              duration: animDur,
              curve: Curves.easeOutCubic,
              builder: (context, val, _) => CustomPaint(
                painter: _RingPainter(
                  progress: val,
                  trackColor: AppTheme.accentSoft,
                  progressColor: val >= 0.999 ? AppTheme.green : AppTheme.accent,
                  strokeWidth: 7.5,
                ),
                child: Center(
                  child: Text(
                    '${(val * 100).round()}%',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.inkPrimary(context),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Daily Progress',
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.inkPrimary(context),
                  ),
                ),
                if (subtitle != null && subtitle!.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle!,
                    style: TextStyle(fontSize: 11.6, color: AppTheme.inkMuted(context)),
                  ),
                ],
                const SizedBox(height: 8),
                Wrap(
                  spacing: 10,
                  runSpacing: 4,
                  children: [
                    _MiniStat(label: 'Total', value: '$total', color: AppTheme.inkPrimary(context)),
                    _MiniStat(label: 'Done', value: '$done', color: AppTheme.green),
                    _MiniStat(label: 'Left', value: '$remaining', color: remaining == 0 && total > 0 ? AppTheme.green : AppTheme.accent),
                  ],
                ),
              ],
            ),
          ),
          if (pct == 100 && total > 0)
            const Icon(Icons.verified_rounded, color: AppTheme.green, size: 22),
        ],
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({required this.label, required this.value, required this.color});
  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          value,
          style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: color),
        ),
        const SizedBox(width: 3),
        Text(
          label,
          style: TextStyle(fontSize: 11.2, fontWeight: FontWeight.w600, color: AppTheme.inkMuted(context)),
        ),
      ],
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({
    required this.progress,
    required this.trackColor,
    required this.progressColor,
    required this.strokeWidth,
  });

  final double progress;
  final Color trackColor;
  final Color progressColor;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) - strokeWidth) / 2;

    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;
    canvas.drawCircle(center, radius, trackPaint);

    if (progress > 0) {
      final progPaint = Paint()
        ..color = progressColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        -math.pi / 2,
        math.pi * 2 * progress,
        false,
        progPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _RingPainter old) =>
      old.progress != progress || old.progressColor != progressColor || old.trackColor != trackColor;
}
