import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Returns the celebration year if current IST date is within Dec 31 – Jan 7, else null.
int? activeNewYearCelebrationYear() {
  final nowIst = DateTime.now().toUtc().add(const Duration(hours: 5, minutes: 30));
  if (nowIst.month == 12 && nowIst.day == 31) return nowIst.year + 1;
  if (nowIst.month == 1 && nowIst.day <= 7) return nowIst.year;
  return null;
}

/// Lightweight, festive New Year banner with zero image assets & a pure CustomPainter
/// golden confetti/sparkle burst. Auto-shows Dec 31 – Jan 7 (IST) and remembers dismissal.
class NewYearBanner extends StatefulWidget {
  const NewYearBanner({super.key});

  @override
  State<NewYearBanner> createState() => _NewYearBannerState();
}

class _NewYearBannerState extends State<NewYearBanner> with SingleTickerProviderStateMixin {
  int? _year;
  bool _visible = false;
  late final AnimationController _burstCtrl;
  late final List<_Spark> _sparks;

  @override
  void initState() {
    super.initState();
    _year = activeNewYearCelebrationYear();
    _burstCtrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400));
    final rng = math.Random(2027);
    const palette = [
      Color(0xFFFFD670),
      Color(0xFFFF8FA3),
      Color(0xFF9B87FF),
      Color(0xFF6EE7B7),
      Color(0xFFFFFFFF),
      Color(0xFFFFB703),
    ];
    _sparks = List.generate(34, (i) {
      final angle = rng.nextDouble() * math.pi * 2;
      final speed = 45 + rng.nextDouble() * 145;
      return _Spark(
        dx: math.cos(angle) * speed,
        dy: math.sin(angle) * speed - 30,
        size: 3 + rng.nextDouble() * 4.5,
        color: palette[i % palette.length],
        spin: (rng.nextDouble() - 0.5) * 6,
      );
    });
    _checkVisibility();
  }

  Future<void> _checkVisibility() async {
    if (_year == null) return;
    final prefs = await SharedPreferences.getInstance();
    final dismissedYear = prefs.getInt('daymark_ny_dismissed_year') ?? 0;
    if (dismissedYear != _year && mounted) {
      setState(() => _visible = true);
      _burstCtrl.forward(from: 0);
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
    _burstCtrl.forward(from: 0);
  }

  @override
  void dispose() {
    _burstCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_visible || _year == null) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF1A103B), Color(0xFF4833B5), Color(0xFF8C3B75)],
            ),
            boxShadow: [
              BoxShadow(color: Color(0x3823164C), blurRadius: 20, offset: Offset(0, 8)),
            ],
          ),
          child: Stack(
            children: [
              Positioned.fill(
                child: IgnorePointer(
                  child: AnimatedBuilder(
                    animation: _burstCtrl,
                    builder: (_, _) => CustomPaint(
                      painter: _SparkleBurstPainter(
                        progress: _burstCtrl.value,
                        sparks: _sparks,
                      ),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 10, 14),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
                      decoration: BoxDecoration(
                        color: const Color(0x28FFD670),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: const Color(0x88FFD670), width: 1.2),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.auto_awesome_rounded, color: Color(0xFFFFD670), size: 18),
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
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Happy New Year $_year! 🎉',
                            style: const TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                              letterSpacing: -0.2,
                            ),
                          ),
                          const SizedBox(height: 2),
                          const Text(
                            'Fresh goals, clean schedules, great semester ahead.',
                            style: TextStyle(fontSize: 11.6, color: Color(0xDDFFFFFF), height: 1.25),
                          ),
                          const SizedBox(height: 8),
                          GestureDetector(
                            onTap: _celebrate,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFFD670),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: const Text(
                                'Celebrate ✨',
                                style: TextStyle(
                                  fontSize: 11.2,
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
            ],
          ),
        ),
      ),
    );
  }
}

class _Spark {
  const _Spark({required this.dx, required this.dy, required this.size, required this.color, required this.spin});
  final double dx;
  final double dy;
  final double size;
  final Color color;
  final double spin;
}

class _SparkleBurstPainter extends CustomPainter {
  const _SparkleBurstPainter({required this.progress, required this.sparks});
  final double progress;
  final List<_Spark> sparks;

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0 || progress >= 1) return;
    final eased = Curves.easeOutCubic.transform(progress);
    final opacity = (1.0 - progress).clamp(0.0, 1.0);
    final origin = Offset(size.width * 0.28, size.height * 0.5);

    for (final s in sparks) {
      final px = origin.dx + s.dx * eased;
      final py = origin.dy + s.dy * eased + (55 * progress * progress);
      final paint = Paint()..color = s.color.withValues(alpha: opacity);
      canvas.save();
      canvas.translate(px, py);
      canvas.rotate(s.spin * progress);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset.zero, width: s.size * 1.4, height: s.size * 0.75),
          const Radius.circular(2),
        ),
        paint,
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _SparkleBurstPainter oldDelegate) => oldDelegate.progress != progress;
}
