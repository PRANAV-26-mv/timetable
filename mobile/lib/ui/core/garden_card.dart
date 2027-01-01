import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../data/models/festival_garden_models.dart';
import 'glass_widgets.dart';
import 'theme.dart';

/// Pure CustomPainter interactive living plant with 5 growth stages:
/// 0: Seed, 1: Sprout, 2: Plant, 3: Tree, 4: Blossoming Tree.
/// Automatically renders seasonal decorations synced with Festival Mode!
class LivingPlantCanvas extends StatefulWidget {
  const LivingPlantCanvas({
    super.key,
    required this.stageIndex,
    required this.plantType,
    required this.gardenStyle,
    this.seasonalDecor = 'none',
    this.height = 180,
  });

  final int stageIndex;
  final String plantType;
  final String gardenStyle;
  final String seasonalDecor;
  final double height;

  @override
  State<LivingPlantCanvas> createState() => _LivingPlantCanvasState();
}

class _LivingPlantCanvasState extends State<LivingPlantCanvas> with SingleTickerProviderStateMixin {
  late final AnimationController _sway;

  @override
  void initState() {
    super.initState();
    _sway = AnimationController(vsync: this, duration: const Duration(milliseconds: 3200));
    if (FestivalGardenCache.animationsEnabled.value) {
      _sway.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _sway.dispose();
    super.dispose();
  }

  List<Color> _skyColors() => switch (widget.gardenStyle) {
        'zen' => const [Color(0xFF1A3A3A), Color(0xFF2D6A6A), Color(0xFF5FA8A0)],
        'twilight' => const [Color(0xFF1A103B), Color(0xFF4833B5), Color(0xFF8C5391)],
        'campus' => const [Color(0xFF162544), Color(0xFF2B4C7E), Color(0xFF5D7B9D)],
        _ => const [Color(0xFF143528), Color(0xFF226347), Color(0xFF4A9B76)],
      };

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: SizedBox(
        height: widget.height,
        width: double.infinity,
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: _skyColors(),
            ),
          ),
          child: AnimatedBuilder(
            animation: _sway,
            builder: (_, _) => CustomPaint(
              painter: _GardenPainter(
                stage: widget.stageIndex.clamp(0, 4),
                plantType: widget.plantType,
                decor: widget.seasonalDecor,
                sway: math.sin(_sway.value * math.pi),
                phase: _sway.value,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _GardenPainter extends CustomPainter {
  const _GardenPainter({
    required this.stage,
    required this.plantType,
    required this.decor,
    required this.sway,
    required this.phase,
  });

  final int stage;
  final String plantType;
  final String decor;
  final double sway;
  final double phase;

  Color _blossomColor() => switch (plantType) {
        'lotus' => const Color(0xFFF472B6),
        'sunflower' => const Color(0xFFFACC15),
        'oak' => const Color(0xFFFB923C),
        'bonsai' => const Color(0xFFC084FC),
        _ => const Color(0xFFFFB7C5), // cherry
      };

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final groundY = h * 0.78;
    final cx = w * 0.5;

    // Soft moon / sun glow
    canvas.drawCircle(
      Offset(w * 0.78, h * 0.24),
      h * 0.16,
      Paint()..color = const Color(0x26FFE59E),
    );
    canvas.drawCircle(
      Offset(w * 0.78, h * 0.24),
      h * 0.08,
      Paint()..color = const Color(0xCCFFE59E),
    );

    // Rolling ground mound
    final groundPath = Path()
      ..moveTo(0, groundY + 12)
      ..quadraticBezierTo(w * 0.25, groundY - 10, cx, groundY - 4)
      ..quadraticBezierTo(w * 0.78, groundY - 12, w, groundY + 10)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    canvas.drawPath(groundPath, Paint()..color = const Color(0xFF1F3D2A));

    // Soil mound around stem
    canvas.drawOval(
      Rect.fromCenter(center: Offset(cx, groundY + 4), width: 64, height: 18),
      Paint()..color = const Color(0xFF5B3A29),
    );

    // Seasonal Festival Mode background decorations
    if (decor == 'lights' || decor == 'bunting') {
      final colors = [
        const Color(0xFFFFD670),
        const Color(0xFFFF8FA3),
        const Color(0xFF6EE7B7),
        const Color(0xFF9B87FF),
      ];
      final rope = Path()
        ..moveTo(0, h * 0.16)
        ..quadraticBezierTo(cx, h * 0.28, w, h * 0.14);
      canvas.drawPath(
        rope,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4
          ..color = const Color(0x88FFFFFF),
      );
      for (int i = 1; i <= 9; i++) {
        final t = i / 10;
        final x = w * t;
        final y = (1 - t) * (1 - t) * (h * 0.16) + 2 * (1 - t) * t * (h * 0.28) + t * t * (h * 0.14);
        final c = colors[i % colors.length];
        if (decor == 'lights') {
          canvas.drawCircle(Offset(x, y + 3), 7, Paint()..color = c.withValues(alpha: 0.26 + 0.2 * math.sin(phase * 6 + i).abs()));
          canvas.drawCircle(Offset(x, y + 3), 3.4, Paint()..color = c);
        } else {
          final flag = Path()
            ..moveTo(x - 6, y)
            ..lineTo(x + 6, y)
            ..lineTo(x, y + 12)
            ..close();
          canvas.drawPath(flag, Paint()..color = c);
        }
      }
    } else if (decor == 'diyas') {
      for (final ox in [-58.0, 58.0]) {
        final dy = groundY + 6;
        canvas.drawOval(Rect.fromCenter(center: Offset(cx + ox, dy), width: 18, height: 8), Paint()..color = const Color(0xFFC2590A));
        canvas.drawCircle(Offset(cx + ox, dy - 7), 8, Paint()..color = const Color(0x44FFD670));
        canvas.drawOval(Rect.fromCenter(center: Offset(cx + ox, dy - 7), width: 6, height: 10), Paint()..color = const Color(0xFFFFE066));
      }
    } else if (decor == 'pookalam') {
      for (final ring in [(26.0, const Color(0xFFFF8FA3)), (19.0, const Color(0xFFFFD670)), (12.0, const Color(0xFFF97316))]) {
        canvas.drawCircle(Offset(cx + 68, groundY + 12), ring.$1, Paint()..color = ring.$2.withValues(alpha: 0.9));
      }
    } else if (decor == 'balloons') {
      final bxColors = [const Color(0xFFFF8FA3), const Color(0xFFFFD670), const Color(0xFF9B87FF)];
      for (int i = 0; i < 3; i++) {
        final bx = w * (0.16 + i * 0.08);
        final by = h * 0.28 + math.sin(phase * 4 + i) * 5;
        canvas.drawLine(Offset(bx, by + 12), Offset(bx, by + 38), Paint()..color = const Color(0x88FFFFFF)..strokeWidth = 1);
        canvas.drawOval(Rect.fromCenter(center: Offset(bx, by), width: 18, height: 22), Paint()..color = bxColors[i]);
      }
    }

    // Plant growth stage drawing with gentle sway
    final lean = (sway - 0.5) * (stage >= 2 ? 7.0 : 3.0);
    final trunkPaint = Paint()
      ..color = const Color(0xFF6B4423)
      ..strokeCap = StrokeCap.round;
    final leafPaint = Paint()..color = const Color(0xFF34D399);
    final leafDark = Paint()..color = const Color(0xFF059669);

    if (stage == 0) {
      // Seed
      canvas.drawOval(
        Rect.fromCenter(center: Offset(cx, groundY - 2), width: 16, height: 11),
        Paint()..color = const Color(0xFFD99A26),
      );
      canvas.drawCircle(Offset(cx, groundY - 2), 14, Paint()..color = const Color(0x28FFD670));
    } else if (stage == 1) {
      // Sprout
      canvas.drawLine(Offset(cx, groundY + 2), Offset(cx + lean, groundY - 28), trunkPaint..strokeWidth = 4);
      canvas.drawOval(Rect.fromCenter(center: Offset(cx + lean - 11, groundY - 28), width: 20, height: 11), leafPaint);
      canvas.drawOval(Rect.fromCenter(center: Offset(cx + lean + 11, groundY - 28), width: 20, height: 11), leafDark);
    } else if (stage == 2) {
      // Plant
      canvas.drawLine(Offset(cx, groundY + 2), Offset(cx + lean, groundY - 56), trunkPaint..strokeWidth = 6);
      canvas.drawOval(Rect.fromCenter(center: Offset(cx + lean - 18, groundY - 34), width: 26, height: 13), leafDark);
      canvas.drawOval(Rect.fromCenter(center: Offset(cx + lean + 18, groundY - 34), width: 26, height: 13), leafPaint);
      canvas.drawOval(Rect.fromCenter(center: Offset(cx + lean - 14, groundY - 56), width: 24, height: 14), leafPaint);
      canvas.drawOval(Rect.fromCenter(center: Offset(cx + lean + 14, groundY - 56), width: 24, height: 14), leafDark);
      canvas.drawCircle(Offset(cx + lean, groundY - 64), 9, Paint()..color = _blossomColor());
    } else {
      // Tree (3) & Blossoming Tree (4)
      final treeH = stage == 4 ? 86.0 : 76.0;
      canvas.drawLine(Offset(cx, groundY + 4), Offset(cx + lean, groundY - treeH * 0.65), trunkPaint..strokeWidth = 12);
      // Canopy
      final topY = groundY - treeH;
      canvas.drawCircle(Offset(cx + lean - 28, topY + 28), 26, leafDark);
      canvas.drawCircle(Offset(cx + lean + 28, topY + 28), 26, leafDark);
      canvas.drawCircle(Offset(cx + lean, topY + 12), 34, leafPaint);
      canvas.drawCircle(Offset(cx + lean - 16, topY + 18), 22, const Color(0xFF10B981).toPaint());
      if (stage == 4) {
        final bPaint = Paint()..color = _blossomColor();
        const offsets = [
          Offset(-24, 16),
          Offset(20, 12),
          Offset(-6, -8),
          Offset(10, 26),
          Offset(-18, 30),
          Offset(28, 28),
          Offset(2, 6),
        ];
        for (final off in offsets) {
          canvas.drawCircle(Offset(cx + lean + off.dx, topY + off.dy), 6.5, bPaint);
          canvas.drawCircle(Offset(cx + lean + off.dx, topY + off.dy), 2.5, Paint()..color = Colors.white.withValues(alpha: 0.75));
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _GardenPainter old) =>
      old.stage != stage || old.plantType != plantType || old.decor != decor || old.sway != sway;
}

extension on Color {
  Paint toPaint() => Paint()..color = this;
}

/// Compact interactive Grow With Time card placed on the Student Dashboard.
class GrowWithTimeCard extends StatelessWidget {
  const GrowWithTimeCard({
    super.key,
    required this.garden,
    required this.onTap,
  });

  final GardenData garden;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      onTap: onTap,
      padding: const EdgeInsets.all(14),
      borderRadius: 22,
      child: Row(
        children: [
          SizedBox(
            width: 92,
            child: LivingPlantCanvas(
              stageIndex: garden.stageIndex,
              plantType: garden.plantType,
              gardenStyle: garden.gardenStyle,
              seasonalDecor: garden.seasonalDecor,
              height: 82,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      'Grow With Time',
                      style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: AppTheme.inkPrimary(context)),
                    ),
                    const Spacer(),
                    StatusBadge(
                      label: '${garden.streakDays}d streak',
                      color: AppTheme.green,
                      background: AppTheme.greenSoft,
                      icon: Icons.local_fire_department_rounded,
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  '${garden.stageName} · ${garden.xp} XP',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppTheme.accent),
                ),
                const SizedBox(height: 7),
                ClipRRect(
                  borderRadius: BorderRadius.circular(99),
                  child: LinearProgressIndicator(
                    value: garden.stageProgress,
                    minHeight: 6,
                    backgroundColor: AppTheme.accentSoft,
                    valueColor: AlwaysStoppedAnimation<Color>(AppTheme.accent),
                  ),
                ),
                if (garden.activeFestivalName.isNotEmpty) ...[
                  const SizedBox(height: 5),
                  Text(
                    'Seasonal decor: ${garden.activeFestivalName}',
                    style: TextStyle(fontSize: 10.6, color: AppTheme.inkMuted(context)),
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 4),
          const Icon(Icons.chevron_right_rounded, size: 20),
        ],
      ),
    );
  }
}
