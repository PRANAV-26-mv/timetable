import 'package:flutter/material.dart';

import '../../core/new_year_banner.dart';

/// Full-screen animated **Daymark** welcome screen shown when launching the APK.
class GvnSplashScreen extends StatefulWidget {
  const GvnSplashScreen({super.key});

  @override
  State<GvnSplashScreen> createState() => _GvnSplashScreenState();
}

class _GvnSplashScreenState extends State<GvnSplashScreen> with TickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final AnimationController _pulseCtrl;
  late final Animation<double> _scale;
  late final Animation<double> _fade;
  late final Animation<double> _textSlide;
  late final Animation<double> _bgZoom;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 950),
    )..forward();
    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    )..repeat(reverse: true);
    _scale = CurvedAnimation(parent: _ctrl, curve: Curves.easeOutBack);
    _fade = CurvedAnimation(parent: _ctrl, curve: const Interval(0.0, 0.6, curve: Curves.easeOut));
    _textSlide = CurvedAnimation(parent: _ctrl, curve: const Interval(0.28, 1.0, curve: Curves.easeOutCubic));
    _bgZoom = Tween<double>(begin: 1.08, end: 1.0).animate(
      CurvedAnimation(parent: _ctrl, curve: Curves.easeOutCubic),
    );
    if (activeNewYearCelebrationYear() != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) launchNewYearFireworksOverlay(context);
      });
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    _pulseCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF23164C),
      body: SizedBox.expand(
        child: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF1A103B), Color(0xFF3E299E), Color(0xFF5942D4)],
            ),
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Animated subtle campus parallax backdrop
              Positioned.fill(
                child: ScaleTransition(
                  scale: _bgZoom,
                  child: Opacity(
                    opacity: 0.28,
                    child: Image.asset(
                      'assets/images/campus_hero.webp',
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => const SizedBox.shrink(),
                    ),
                  ),
                ),
              ),
              // Breathing warm peach-gold sunrise halo
              Positioned(
                top: -85,
                right: -65,
                child: IgnorePointer(
                  child: AnimatedBuilder(
                    animation: _pulseCtrl,
                    builder: (_, _) => Transform.scale(
                      scale: 0.94 + (_pulseCtrl.value * 0.14),
                      child: Container(
                        width: 300,
                        height: 300,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: RadialGradient(
                            colors: [
                              const Color(0xFFFFC87A).withValues(alpha: 0.24 + (_pulseCtrl.value * 0.14)),
                              Colors.transparent,
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              SafeArea(
                child: Center(
                  child: FadeTransition(
                    opacity: _fade,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ScaleTransition(
                          scale: _scale,
                          child: AnimatedBuilder(
                            animation: _pulseCtrl,
                            builder: (_, child) => Container(
                              width: 126,
                              height: 126,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(33),
                                boxShadow: [
                                  const BoxShadow(color: Color(0x66000000), blurRadius: 34, offset: Offset(0, 16)),
                                  BoxShadow(
                                    color: const Color(0xFFFFC87A).withValues(alpha: 0.20 + (_pulseCtrl.value * 0.22)),
                                    blurRadius: 24 + (_pulseCtrl.value * 14),
                                    spreadRadius: 1,
                                  ),
                                ],
                              ),
                              child: child,
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(33),
                              child: Image.asset(
                                'assets/images/daymark_logo.webp',
                                fit: BoxFit.cover,
                                errorBuilder: (_, _, _) => Container(
                                  color: const Color(0xFF5942D4),
                                  alignment: Alignment.center,
                                  child: const Text(
                                    'D',
                                    style: TextStyle(fontSize: 52, fontWeight: FontWeight.w900, color: Colors.white),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 24),
                        SlideTransition(
                          position: Tween<Offset>(begin: const Offset(0, 0.35), end: Offset.zero).animate(_textSlide),
                          child: FadeTransition(
                            opacity: _textSlide,
                            child: Column(
                              children: [
                                Text(
                                  activeNewYearCelebrationYear() != null
                                      ? 'Happy New Year ${activeNewYearCelebrationYear()}! ✨'
                                      : 'Welcome to Daymark',
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    fontSize: 25,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -0.6,
                                    color: Colors.white,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                const Text(
                                  'YOUR DAY, CLEARLY MARKED · IST',
                                  style: TextStyle(
                                    fontSize: 11.2,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 1.9,
                                    color: Color(0xFFFFD699),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 34),
                        const SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.4,
                            valueColor: AlwaysStoppedAnimation<Color>(Color(0xFFFFC87A)),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
