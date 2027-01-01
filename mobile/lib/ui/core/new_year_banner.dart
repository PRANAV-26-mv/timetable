import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../data/services/android_system_service.dart';

/// Returns the celebration year if current IST date is within Dec 31 – Jan 7, else null.
int? activeNewYearCelebrationYear() {
  final nowIst = DateTime.now().toUtc().add(const Duration(hours: 5, minutes: 30));
  if (nowIst.month == 12 && nowIst.day == 31) return nowIst.year + 1;
  if (nowIst.month == 1 && nowIst.day <= 7) return nowIst.year;
  return null;
}

/// Launches a lightweight, non-blocking full-screen triple firework + confetti burst
/// using pure Canvas painting (0 KB images, 60/120fps).
void launchNewYearFireworksOverlay(BuildContext context) {
  AndroidSystemService().playSound('celebrate');
  final overlay = Overlay.maybeOf(context);
  if (overlay == null) return;
  late OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => IgnorePointer(
      child: _FullScreenFireworks(
        onFinished: () {
          if (entry.mounted) entry.remove();
        },
      ),
    ),
  );
  overlay.insert(entry);
}

class _FullScreenFireworks extends StatefulWidget {
  const _FullScreenFireworks({required this.onFinished});
  final VoidCallback onFinished;

  @override
  State<_FullScreenFireworks> createState() => _FullScreenFireworksState();
}

class _FullScreenFireworksState extends State<_FullScreenFireworks> with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final List<_FireworkBurst> _bursts;

  @override
  void initState() {
    super.initState();
    final rng = math.Random();
    const palette = [
      Color(0xFFFFD670),
      Color(0xFFFF8FA3),
      Color(0xFFA78BFA),
      Color(0xFF6EE7B7),
      Color(0xFFFFFFFF),
      Color(0xFFFFB703),
      Color(0xFF60A5FA),
    ];

    _bursts = [
      _FireworkBurst.random(rng, const Offset(0.24, 0.24), 0.0, palette, 28),
      _FireworkBurst.random(rng, const Offset(0.76, 0.20), 0.18, palette, 30),
      _FireworkBurst.random(rng, const Offset(0.50, 0.36), 0.36, palette, 36),
    ];

    _ctrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 2200))
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed) widget.onFinished();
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
        painter: _MultiFireworkPainter(progress: _ctrl.value, bursts: _bursts),
      ),
    );
  }
}

class _FireworkBurst {
  _FireworkBurst({required this.originFrac, required this.delay, required this.sparks});
  final Offset originFrac;
  final double delay;
  final List<_Spark> sparks;

  factory _FireworkBurst.random(
    math.Random rng,
    Offset originFrac,
    double delay,
    List<Color> palette,
    int count,
  ) {
    final sparks = List.generate(count, (i) {
      final angle = (i / count) * math.pi * 2 + (rng.nextDouble() - 0.5) * 0.18;
      final speed = 70 + rng.nextDouble() * 145;
      return _Spark(
        dx: math.cos(angle) * speed,
        dy: math.sin(angle) * speed - 20,
        size: 2.8 + rng.nextDouble() * 4.2,
        color: palette[rng.nextInt(palette.length)],
        spin: (rng.nextDouble() - 0.5) * 8,
        isStar: i % 4 == 0,
      );
    });
    return _FireworkBurst(originFrac: originFrac, delay: delay, sparks: sparks);
  }
}

class _MultiFireworkPainter extends CustomPainter {
  const _MultiFireworkPainter({required this.progress, required this.bursts});
  final double progress;
  final List<_FireworkBurst> bursts;

  @override
  void paint(Canvas canvas, Size size) {
    for (final burst in bursts) {
      final localT = ((progress - burst.delay) / (1.0 - burst.delay)).clamp(0.0, 1.0);
      if (localT <= 0 || localT >= 1) continue;
      final eased = Curves.easeOutQuart.transform(localT);
      final opacity = (1.0 - Curves.easeIn.transform(localT)).clamp(0.0, 1.0);
      final origin = Offset(size.width * burst.originFrac.dx, size.height * burst.originFrac.dy);

      // Soft expanding shockwave ring
      if (localT < 0.55) {
        final ringP = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.0 * (1 - localT / 0.55)
          ..color = const Color(0xFFFFD670).withValues(alpha: (0.55 - localT).clamp(0.0, 0.55));
        canvas.drawCircle(origin, 18 + 74 * eased, ringP);
      }

      for (final s in burst.sparks) {
        final px = origin.dx + s.dx * eased;
        final py = origin.dy + s.dy * eased + (95 * localT * localT);
        final paint = Paint()..color = s.color.withValues(alpha: opacity);

        // Glowing spark trail
        if (localT < 0.65) {
          final tailX = origin.dx + s.dx * (eased * 0.86);
          final tailY = origin.dy + s.dy * (eased * 0.86) + (95 * localT * localT * 0.72);
          canvas.drawLine(
            Offset(tailX, tailY),
            Offset(px, py),
            Paint()
              ..color = s.color.withValues(alpha: opacity * 0.45)
              ..strokeWidth = s.size * 0.42
              ..strokeCap = StrokeCap.round,
          );
        }

        canvas.save();
        canvas.translate(px, py);
        canvas.rotate(s.spin * localT);
        if (s.isStar) {
          final r = s.size * 1.15;
          canvas.drawLine(Offset(-r, 0), Offset(r, 0), Paint()..color = paint.color..strokeWidth = 1.6);
          canvas.drawLine(Offset(0, -r), Offset(0, r), Paint()..color = paint.color..strokeWidth = 1.6);
        } else {
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromCenter(center: Offset.zero, width: s.size * 1.5, height: s.size * 0.78),
              const Radius.circular(2),
            ),
            paint,
          );
        }
        canvas.restore();
      }
    }
  }

  @override
  bool shouldRepaint(covariant _MultiFireworkPainter oldDelegate) => oldDelegate.progress != progress;
}

/// Animated New Year celebration card with shimmering aurora gradient,
/// continuously twinkling golden stars, pulsing year badge, and full-screen
/// firework bursts on tap. Auto-shows Dec 31 – Jan 7 (IST) and remembers dismissal.
class NewYearBanner extends StatefulWidget {
  const NewYearBanner({super.key});

  @override
  State<NewYearBanner> createState() => _NewYearBannerState();
}

class _NewYearBannerState extends State<NewYearBanner> with TickerProviderStateMixin {
  int? _year;
  bool _visible = false;
  late final AnimationController _ambientCtrl;
  late final AnimationController _enterCtrl;
  late final List<_TwinkleStar> _stars;

  @override
  void initState() {
    super.initState();
    _year = activeNewYearCelebrationYear();
    _ambientCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3600),
    )..repeat();
    _enterCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    );
    final rng = math.Random(2027);
    _stars = List.generate(
      14,
      (i) => _TwinkleStar(
        fx: rng.nextDouble(),
        fy: rng.nextDouble(),
        size: 2.0 + rng.nextDouble() * 3.0,
        phase: rng.nextDouble() * math.pi * 2,
      ),
    );
    _checkVisibility();
  }

  Future<void> _checkVisibility() async {
    if (_year == null) return;
    final prefs = await SharedPreferences.getInstance();
    final dismissedYear = prefs.getInt('daymark_ny_dismissed_year') ?? 0;
    if (dismissedYear != _year && mounted) {
      setState(() => _visible = true);
      _enterCtrl.forward(from: 0);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) launchNewYearFireworksOverlay(context);
      });
    }
  }

  Future<void> _dismiss() async {
    HapticFeedback.selectionClick();
    if (_year != null) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt('daymark_ny_dismissed_year', _year!);
    }
    if (mounted) setState(() => _visible = false);
  }

  void _celebrate() {
    HapticFeedback.mediumImpact();
    launchNewYearFireworksOverlay(context);
  }

  @override
  void dispose() {
    _ambientCtrl.dispose();
    _enterCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_visible || _year == null) return const SizedBox.shrink();

    final scaleAnim = CurvedAnimation(parent: _enterCtrl, curve: Curves.easeOutBack);
    final fadeAnim = CurvedAnimation(parent: _enterCtrl, curve: Curves.easeOut);

    return FadeTransition(
      opacity: fadeAnim,
      child: ScaleTransition(
        scale: Tween<double>(begin: 0.92, end: 1.0).animate(scaleAnim),
        child: Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(22),
            child: AnimatedBuilder(
              animation: _ambientCtrl,
              builder: (_, child) {
                final t = _ambientCtrl.value;
                final sweep = -1.2 + (t * 2.4);
                return Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment(sweep - 0.8, -1.0),
                      end: Alignment(sweep + 1.0, 1.0),
                      colors: const [
                        Color(0xFF1A103B),
                        Color(0xFF4833B5),
                        Color(0xFF8C3B75),
                        Color(0xFF2D1B69),
                      ],
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFFFFD670).withValues(alpha: 0.14 + 0.10 * math.sin(t * math.pi * 2).abs()),
                        blurRadius: 22,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: IgnorePointer(
                          child: CustomPaint(
                            painter: _TwinkleStarsPainter(phase: t * math.pi * 2, stars: _stars),
                          ),
                        ),
                      ),
                      child!,
                    ],
                  ),
                );
              },
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 10, 14),
                child: Row(
                  children: [
                    AnimatedBuilder(
                      animation: _ambientCtrl,
                      builder: (_, child) {
                        final pulse = 1.0 + 0.045 * math.sin(_ambientCtrl.value * math.pi * 4);
                        return Transform.scale(scale: pulse, child: child);
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
                        decoration: BoxDecoration(
                          color: const Color(0x2EFFD670),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: const Color(0xAAFFD670), width: 1.3),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.auto_awesome_rounded, color: Color(0xFFFFD670), size: 19),
                            const SizedBox(height: 1),
                            Text(
                              '$_year',
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w900,
                                color: Color(0xFFFFE59E),
                                letterSpacing: 0.6,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Happy New Year $_year! 🎉',
                            style: const TextStyle(
                              fontSize: 15.8,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                              letterSpacing: -0.2,
                            ),
                          ),
                          const SizedBox(height: 2),
                          const Text(
                            'Fresh goals, clean schedules, great semester ahead.',
                            style: TextStyle(fontSize: 11.6, color: Color(0xE0FFFFFF), height: 1.25),
                          ),
                          const SizedBox(height: 9),
                          GestureDetector(
                            onTap: _celebrate,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 6),
                              decoration: BoxDecoration(
                                gradient: const LinearGradient(
                                  colors: [Color(0xFFFFE082), Color(0xFFFFB703)],
                                ),
                                borderRadius: BorderRadius.circular(999),
                                boxShadow: const [
                                  BoxShadow(color: Color(0x44FFD670), blurRadius: 10, offset: Offset(0, 3)),
                                ],
                              ),
                              child: const Text(
                                'Fireworks ✨',
                                style: TextStyle(
                                  fontSize: 11.4,
                                  fontWeight: FontWeight.w800,
                                  color: Color(0xFF1E113A),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Dismiss',
                      visualDensity: VisualDensity.compact,
                      onPressed: _dismiss,
                      icon: const Icon(Icons.close_rounded, color: Color(0xBBFFFFFF), size: 19),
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

class _Spark {
  const _Spark({
    required this.dx,
    required this.dy,
    required this.size,
    required this.color,
    required this.spin,
    this.isStar = false,
  });
  final double dx;
  final double dy;
  final double size;
  final Color color;
  final double spin;
  final bool isStar;
}

class _TwinkleStar {
  const _TwinkleStar({required this.fx, required this.fy, required this.size, required this.phase});
  final double fx;
  final double fy;
  final double size;
  final double phase;
}

class _TwinkleStarsPainter extends CustomPainter {
  const _TwinkleStarsPainter({required this.phase, required this.stars});
  final double phase;
  final List<_TwinkleStar> stars;

  @override
  void paint(Canvas canvas, Size size) {
    for (final s in stars) {
      final alpha = (0.18 + 0.72 * ((math.sin(phase + s.phase) + 1) / 2)).clamp(0.0, 0.9);
      final x = s.fx * size.width;
      final y = s.fy * size.height;
      final paint = Paint()..color = const Color(0xFFFFE59E).withValues(alpha: alpha);
      final r = s.size * (0.7 + 0.35 * ((math.cos(phase + s.phase) + 1) / 2));
      canvas.drawCircle(Offset(x, y), r * 0.45, paint);
      if (s.size > 3.6) {
        final cross = Paint()
          ..color = Colors.white.withValues(alpha: alpha * 0.85)
          ..strokeWidth = 1.0;
        canvas.drawLine(Offset(x - r * 1.4, y), Offset(x + r * 1.4, y), cross);
        canvas.drawLine(Offset(x, y - r * 1.4), Offset(x, y + r * 1.4), cross);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _TwinkleStarsPainter oldDelegate) => oldDelegate.phase != phase;
}
