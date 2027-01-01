import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/models/festival_garden_models.dart';
import '../../data/services/android_system_service.dart';

/// Launches a battery-efficient full-screen overlay matching any Festival Mode effect:
/// `fireworks`, `confetti`, `snow`, `petals`, `lanterns`, `sparkles`.
/// Automatically respects the user's "Festive Animations" toggle!
void launchFestivalEffect(BuildContext context, String effectType, {Color accent = const Color(0xFFFFD670), bool withSound = true}) {
  if (!FestivalGardenCache.animationsEnabled.value || effectType == 'none') return;
  if (withSound) {
    HapticFeedback.lightImpact();
    AndroidSystemService().playSound('celebrate');
  }
  final overlay = Overlay.maybeOf(context);
  if (overlay == null) return;
  late OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => IgnorePointer(
      child: _FestivalEffectOverlay(
        effectType: effectType,
        accent: accent,
        onFinished: () {
          if (entry.mounted) entry.remove();
        },
      ),
    ),
  );
  overlay.insert(entry);
}

class _FestivalEffectOverlay extends StatefulWidget {
  const _FestivalEffectOverlay({
    required this.effectType,
    required this.accent,
    required this.onFinished,
  });

  final String effectType;
  final Color accent;
  final VoidCallback onFinished;

  @override
  State<_FestivalEffectOverlay> createState() => _FestivalEffectOverlayState();
}

class _FestivalEffectOverlayState extends State<_FestivalEffectOverlay> with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final List<_Particle> _particles;

  @override
  void initState() {
    super.initState();
    final rng = math.Random();
    final palette = switch (widget.effectType) {
      'snow' => [Colors.white, const Color(0xFFE0F2FE), const Color(0xFFBAE6FD)],
      'petals' => [const Color(0xFFFFB7C5), const Color(0xFFFF8FA3), const Color(0xFFFFD6E0), widget.accent],
      'lanterns' => [const Color(0xFFFFC857), const Color(0xFFFF9F1C), const Color(0xFFFFE59E), const Color(0xFFFF6B35)],
      'sparkles' => [widget.accent, Colors.white, const Color(0xFFFFE59E)],
      _ => [widget.accent, const Color(0xFFFF8FA3), const Color(0xFFA78BFA), const Color(0xFF6EE7B7), Colors.white, const Color(0xFFFFB703)],
    };

    _particles = List.generate(48, (i) {
      final angle = rng.nextDouble() * math.pi * 2;
      final speed = 60 + rng.nextDouble() * 145;
      return _Particle(
        fx: rng.nextDouble(),
        fy: widget.effectType == 'lanterns' ? 0.95 + rng.nextDouble() * 0.2 : -0.05 - rng.nextDouble() * 0.2,
        dx: math.cos(angle) * speed,
        dy: math.sin(angle) * speed - 20,
        drift: (rng.nextDouble() - 0.5) * 48,
        speed: 0.7 + rng.nextDouble() * 0.65,
        size: 3.5 + rng.nextDouble() * 5.0,
        phase: rng.nextDouble() * math.pi * 2,
        color: palette[i % palette.length],
        burstIdx: i % 3,
      );
    });

    _ctrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 2400))
      ..addStatusListener((s) {
        if (s == AnimationStatus.completed) widget.onFinished();
      })
      ..forward();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (_, _) => CustomPaint(
        size: Size.infinite,
        painter: _FestivalEffectPainter(
          progress: _ctrl.value,
          effectType: widget.effectType,
          particles: _particles,
        ),
      ),
    );
  }
}

class _Particle {
  const _Particle({
    required this.fx,
    required this.fy,
    required this.dx,
    required this.dy,
    required this.drift,
    required this.speed,
    required this.size,
    required this.phase,
    required this.color,
    required this.burstIdx,
  });

  final double fx;
  final double fy;
  final double dx;
  final double dy;
  final double drift;
  final double speed;
  final double size;
  final double phase;
  final Color color;
  final int burstIdx;
}

class _FestivalEffectPainter extends CustomPainter {
  const _FestivalEffectPainter({
    required this.progress,
    required this.effectType,
    required this.particles,
  });

  final double progress;
  final String effectType;
  final List<_Particle> particles;

  @override
  void paint(Canvas canvas, Size size) {
    if (effectType == 'fireworks') {
      const origins = [Offset(0.24, 0.24), Offset(0.76, 0.20), Offset(0.50, 0.36)];
      const delays = [0.0, 0.18, 0.36];
      for (final p in particles) {
        final d = delays[p.burstIdx];
        final lt = ((progress - d) / (1 - d)).clamp(0.0, 1.0);
        if (lt <= 0 || lt >= 1) continue;
        final eased = Curves.easeOutQuart.transform(lt);
        final op = (1 - Curves.easeIn.transform(lt)).clamp(0.0, 1.0);
        final o = Offset(size.width * origins[p.burstIdx].dx, size.height * origins[p.burstIdx].dy);
        final x = o.dx + p.dx * eased;
        final y = o.dy + p.dy * eased + 90 * lt * lt;
        canvas.drawCircle(Offset(x, y), p.size * 0.55, Paint()..color = p.color.withValues(alpha: op));
      }
      return;
    }

    final op = progress > 0.8 ? ((1 - progress) / 0.2).clamp(0.0, 1.0) : 1.0;
    for (final p in particles) {
      final t = (progress * p.speed).clamp(0.0, 1.2);
      final x = p.fx * size.width + math.sin(t * 5 + p.phase) * p.drift;
      final y = effectType == 'lanterns'
          ? (p.fy - t * 1.15) * size.height
          : (p.fy + t * 1.15) * size.height;
      final paint = Paint()..color = p.color.withValues(alpha: op * (effectType == 'lanterns' ? 0.92 : 0.88));
      if (effectType == 'snow') {
        canvas.drawCircle(Offset(x, y), p.size * 0.65, paint);
      } else if (effectType == 'lanterns') {
        canvas.drawCircle(Offset(x, y), p.size * 1.7, Paint()..color = p.color.withValues(alpha: op * 0.22));
        canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(x, y), width: p.size * 1.3, height: p.size * 1.8), const Radius.circular(4)),
          paint,
        );
      } else if (effectType == 'sparkles') {
        final r = p.size * (0.6 + 0.5 * math.sin(progress * 10 + p.phase).abs());
        canvas.drawLine(Offset(x - r, y), Offset(x + r, y), Paint()..color = paint.color..strokeWidth = 1.6);
        canvas.drawLine(Offset(x, y - r), Offset(x, y + r), Paint()..color = paint.color..strokeWidth = 1.6);
      } else {
        canvas.save();
        canvas.translate(x, y);
        canvas.rotate(progress * 6 + p.phase);
        canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromCenter(center: Offset.zero, width: p.size * 1.4, height: p.size * 0.85), const Radius.circular(3)),
          paint,
        );
        canvas.restore();
      }
    }
  }

  @override
  bool shouldRepaint(covariant _FestivalEffectPainter old) => old.progress != progress;
}
