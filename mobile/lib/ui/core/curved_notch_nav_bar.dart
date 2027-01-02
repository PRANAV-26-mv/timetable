import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'app_feedback.dart';
import 'theme.dart';

/// Describes a single navigation destination in [CurvedNotchBottomBar].
class NotchNavDestination {
  const NotchNavDestination({
    required this.icon,
    required this.selectedIcon,
    required this.label,
    required this.pageIndex,
  });

  final IconData icon;
  final IconData selectedIcon;
  final String label;
  final int pageIndex;
}

/// Describes one action option inside the central "+" fan menu.
class FanMenuAction {
  const FanMenuAction({
    required this.icon,
    required this.label,
    required this.onTap,
    this.color,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color? color;
}

/// Modern floating curved bottom navigation bar with a smooth U-shaped centre
/// notch, elevated circular "+" button, and fan-shaped expandable action menu.
///
/// Designed to run as an overlay inside a root [Stack] so the backdrop dim,
/// fan menu, curved bar, and elevated "+" button coordinate seamlessly with
/// zero duplicate bars or floating buttons and low battery usage (single
/// [AnimationController], zero active tickers when closed).
class CurvedNotchBottomBar extends StatefulWidget {
  const CurvedNotchBottomBar({
    super.key,
    required this.leftItems,
    required this.rightItems,
    required this.activePageIndex,
    required this.onSelectPage,
    required this.fanActions,
    this.onFabLongPress,
  });

  final List<NotchNavDestination> leftItems;
  final List<NotchNavDestination> rightItems;
  final int activePageIndex;
  final ValueChanged<int> onSelectPage;
  final List<FanMenuAction> fanActions;
  final VoidCallback? onFabLongPress;

  @override
  State<CurvedNotchBottomBar> createState() => CurvedNotchBottomBarState();
}

class CurvedNotchBottomBarState extends State<CurvedNotchBottomBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _backdropAnim;
  late final Animation<double> _rotateAnim;
  bool _isOpen = false;

  bool get isMenuOpen => _isOpen;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
      reverseDuration: const Duration(milliseconds: 250),
    );
    _backdropAnim = CurvedAnimation(
      parent: _ctrl,
      curve: Curves.easeOut,
      reverseCurve: Curves.easeIn,
    );
    _rotateAnim = Tween<double>(begin: 0.0, end: 0.125).animate(
      CurvedAnimation(
        parent: _ctrl,
        curve: Curves.easeOutBack,
        reverseCurve: Curves.easeInCubic,
      ),
    );
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void toggleMenu() {
    AppFeedback.tap();
    if (_isOpen) {
      closeMenu();
    } else {
      setState(() => _isOpen = true);
      if (AppFeedback.shouldReduceMotion(context)) {
        _ctrl.value = 1.0;
      } else {
        _ctrl.forward();
      }
    }
  }

  void closeMenu({bool animate = true}) {
    if (!_isOpen && _ctrl.isDismissed) return;
    setState(() => _isOpen = false);
    if (animate && mounted && !AppFeedback.shouldReduceMotion(context)) {
      _ctrl.reverse();
    } else {
      _ctrl.reset();
    }
  }

  void _selectAction(FanMenuAction action) {
    AppFeedback.tap();
    closeMenu();
    action.onTap();
  }

  /// Computes guaranteed collision-free fan/arch offsets relative to the center
  /// "+" button (`dx` horizontal from center, `dy` = **negative** upward lift of
  /// the item's bottom edge above `fabCenterBottom`).
  ///
  /// Each item is ~86px wide × 68px tall, and the 58px "+" button top rim sits
  /// at `fabCenterBottom + 29`. Every lowest item starts at `lift >= 64` so
  /// there is always >= 35px of clean breathing room above the "+" button!
  List<Offset> _computeArcOffsets(int count, double screenWidth) {
    if (count == 0) return const [];
    final spread = ((screenWidth - 108) / 2).clamp(96.0, 122.0);

    switch (count) {
      case 1:
        return const [Offset(0, -76)];
      case 2:
        return [Offset(-spread * 0.68, -70), Offset(spread * 0.68, -70)];
      case 3:
        return [Offset(-spread, -64), const Offset(0, -86), Offset(spread, -64)];
      case 4:
        return [
          Offset(-spread, -64),
          Offset(spread, -64),
          Offset(-spread * 0.56, -158),
          Offset(spread * 0.56, -158),
        ];
      case 5:
        return [
          Offset(-spread, -64),
          const Offset(0, -82),
          Offset(spread, -64),
          Offset(-spread * 0.54, -172),
          Offset(spread * 0.54, -172),
        ];
      case 6:
        return [
          Offset(-spread, -64),
          const Offset(0, -82),
          Offset(spread, -64),
          Offset(-spread, -158),
          const Offset(0, -176),
          Offset(spread, -158),
        ];
      default:
        // 7+ items: 3 bottom arch + 3 middle arch + crown rows above
        final out = <Offset>[
          Offset(-spread, -64),
          const Offset(0, -82),
          Offset(spread, -64),
          Offset(-spread, -158),
          const Offset(0, -176),
          Offset(spread, -158),
        ];
        final rem = count - 6;
        if (rem == 1) {
          out.add(const Offset(0, -268));
        } else {
          for (int i = 0; i < rem; i++) {
            final row = i ~/ 3;
            final col = i % 3;
            final colsInRow = math.min(3, rem - row * 3);
            final x = colsInRow == 1
                ? 0.0
                : colsInRow == 2
                    ? (col == 0 ? -spread * 0.54 : spread * 0.54)
                    : (col == 0 ? -spread : (col == 1 ? 0.0 : spread));
            out.add(Offset(x, -(258.0 + row * 94.0)));
          }
        }
        return out;
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = AppTheme.isDark(context);
    final isAmoled = AppTheme.isAmoled(context);
    final safeBottom = MediaQuery.viewPaddingOf(context).bottom;
    final screenWidth = MediaQuery.sizeOf(context).width;

    const double barHeight = 64.0;
    const double outerBottom = 12.0;
    const double sideMargin = 14.0;
    const double fabSize = 58.0;
    // Center of FAB rests just slightly above the top rim of the curved bar
    final double fabBottom = outerBottom + safeBottom + (barHeight - fabSize * 0.5) - 2;
    final double fabCenterBottom = fabBottom + fabSize / 2;

    final barBg = isAmoled
        ? const Color(0xFF0A0A0D)
        : (isDark ? const Color(0xFF171A2B) : Colors.white);
    final barBorder = isDark ? const Color(0x28FFFFFF) : const Color(0x16000000);
    final shadowColor = isDark
        ? Colors.black.withValues(alpha: 0.55)
        : const Color(0x241B1438);

    final actions = widget.fanActions;
    final offsets = _computeArcOffsets(actions.length, screenWidth);

    return Stack(
      fit: StackFit.expand,
      children: [
        // 1. Subtle dimmed backdrop when expanded (tap outside to close)
        AnimatedBuilder(
          animation: _backdropAnim,
          builder: (context, _) {
            final v = _backdropAnim.value;
            if (v <= 0.001 && !_isOpen) return const SizedBox.shrink();
            return IgnorePointer(
              ignoring: !_isOpen,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  AppFeedback.selection();
                  closeMenu();
                },
                child: ColoredBox(
                  color: Color.fromRGBO(
                    8,
                    8,
                    18,
                    (isDark ? 0.64 : 0.44) * v,
                  ),
                ),
              ),
            );
          },
        ),

        // 2. Curved floating bottom navigation bar with U-shaped centre notch
        Positioned(
          left: sideMargin,
          right: sideMargin,
          bottom: outerBottom + safeBottom,
          height: barHeight,
          child: RepaintBoundary(
            child: CustomPaint(
              painter: _CurvedNotchBarPainter(
                color: barBg,
                borderColor: barBorder,
                shadowColor: shadowColor,
                cornerRadius: 26,
                notchRadius: 36,
                notchDepth: 34,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: widget.leftItems
                          .map((item) => _buildNavItem(context, item, isDark))
                          .toList(),
                    ),
                  ),
                  // Breathing room for the centre U-shaped notch & elevated "+" button
                  const SizedBox(width: 82),
                  Expanded(
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: widget.rightItems
                          .map((item) => _buildNavItem(context, item, isDark))
                          .toList(),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),

        // 3. Semicircular / fan-shaped expandable action items above centre "+"
        AnimatedBuilder(
          animation: _ctrl,
          builder: (context, _) {
            if (_ctrl.isDismissed && !_isOpen) {
              return const SizedBox.shrink();
            }
            return IgnorePointer(
              ignoring: !_isOpen,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  for (int i = 0; i < actions.length; i++)
                    _buildFanActionItem(
                      context,
                      action: actions[i],
                      targetOffset: offsets[i],
                      index: i,
                      total: actions.length,
                      centerBottom: fabCenterBottom,
                      isDark: isDark,
                    ),
                ],
              ),
            );
          },
        ),

        // 4. Elevated central circular "+" button (rotates 45° -> "×")
        Positioned(
          bottom: fabBottom,
          left: (screenWidth - fabSize) / 2,
          width: fabSize,
          height: fabSize,
          child: RepaintBoundary(
            child: Semantics(
              button: true,
              label: _isOpen ? 'Close quick actions menu' : 'Open quick actions menu',
              child: GestureDetector(
                onLongPress: widget.onFabLongPress,
                child: Material(
                  color: AppTheme.accent,
                  shape: const CircleBorder(),
                  elevation: _isOpen ? 12 : 8,
                  shadowColor: AppTheme.accent.withValues(alpha: 0.5),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: toggleMenu,
                    child: Container(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: Colors.white.withValues(alpha: isDark ? 0.25 : 0.42),
                          width: 1.8,
                        ),
                      ),
                      child: RotationTransition(
                        turns: _rotateAnim,
                        child: const Icon(
                          Icons.add_rounded,
                          color: Colors.white,
                          size: 30,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildNavItem(BuildContext context, NotchNavDestination item, bool isDark) {
    final active = widget.activePageIndex == item.pageIndex;
    final dur = AppFeedback.duration(context, 260);
    final activeColor = AppTheme.accent;
    final idleColor = isDark ? const Color(0x99FFFFFF) : const Color(0xFF6B7280);

    return Expanded(
      child: Semantics(
        button: true,
        selected: active,
        label: item.label,
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () {
            if (_isOpen) closeMenu();
            if (!active) {
              AppFeedback.selection();
              widget.onSelectPage(item.pageIndex);
            }
          },
          child: SizedBox(
            height: 60,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                AnimatedScale(
                  duration: dur,
                  curve: Curves.easeOutBack,
                  scale: active ? 1.14 : 0.94,
                  child: Icon(
                    active ? item.selectedIcon : item.icon,
                    size: 22,
                    color: active ? activeColor : idleColor,
                  ),
                ),
                const SizedBox(height: 3),
                AnimatedDefaultTextStyle(
                  duration: dur,
                  style: TextStyle(
                    fontSize: 10.2,
                    fontWeight: active ? FontWeight.w800 : FontWeight.w600,
                    color: active ? activeColor : idleColor,
                    letterSpacing: 0.1,
                  ),
                  child: Text(item.label, maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
                const SizedBox(height: 2),
                AnimatedContainer(
                  duration: dur,
                  curve: Curves.easeOutCubic,
                  width: active ? 14 : 0,
                  height: 3,
                  decoration: BoxDecoration(
                    color: active ? activeColor : Colors.transparent,
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFanActionItem(
    BuildContext context, {
    required FanMenuAction action,
    required Offset targetOffset,
    required int index,
    required int total,
    required double centerBottom,
    required bool isDark,
  }) {
    final double step = total > 1 ? 0.34 / (total - 1) : 0.0;
    final double start = (index * step).clamp(0.0, 0.38);
    final double end = (start + 0.62).clamp(0.62, 1.0);

    final curved = CurvedAnimation(
      parent: _ctrl,
      curve: Interval(start, end, curve: Curves.easeOutBack),
      reverseCurve: Interval(
        (0.32 - start).clamp(0.0, 0.32),
        1.0,
        curve: Curves.easeInCubic,
      ),
    );
    final fade = CurvedAnimation(
      parent: _ctrl,
      curve: Interval(start, end, curve: Curves.easeOut),
      reverseCurve: const Interval(0.0, 0.78, curve: Curves.easeIn),
    );

    final screenWidth = MediaQuery.sizeOf(context).width;
    const double slotWidth = 86.0;
    final double t = curved.value;
    final double dx = targetOffset.dx * t;
    final double endLift = -targetOffset.dy; // positive upward distance above FAB center
    // Start centered behind the "+" button (-24) and animate cleanly up to endLift (>= 64)
    final double curBottom = centerBottom + (-24.0 + (endLift + 24.0) * t);

    final iconColor = action.color ?? AppTheme.accent;
    final chipBg = isDark ? const Color(0xFF1E2235) : Colors.white;
    final chipBorder = isDark
        ? iconColor.withValues(alpha: 0.42)
        : iconColor.withValues(alpha: 0.22);

    return Positioned(
      left: (screenWidth / 2) + dx - (slotWidth / 2),
      bottom: curBottom,
      width: slotWidth,
      child: Opacity(
        opacity: fade.value.clamp(0.0, 1.0),
        child: Transform.scale(
          scale: 0.45 + 0.55 * t.clamp(0.0, 1.15),
          child: RepaintBoundary(
            child: GestureDetector(
              onTap: () => _selectAction(action),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Material(
                    color: chipBg,
                    shape: const CircleBorder(),
                    elevation: isDark ? 6 : 8,
                    shadowColor: Colors.black.withValues(alpha: isDark ? 0.5 : 0.2),
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: () => _selectAction(action),
                      child: Container(
                        width: 46,
                        height: 46,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(color: chipBorder, width: 1.25),
                        ),
                        child: Icon(action.icon, size: 21, color: iconColor),
                      ),
                    ),
                  ),
                  const SizedBox(height: 5),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xE6141726) : const Color(0xF5FFFFFF),
                      borderRadius: BorderRadius.circular(8),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.14),
                          blurRadius: 6,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Text(
                      action.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 9.8,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.inkPrimary(context),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Paints a smooth floating rounded pill with a carved U-shaped cubic Bézier
/// notch right at the horizontal centre, plus soft elevation shadow & rim stroke.
class _CurvedNotchBarPainter extends CustomPainter {
  const _CurvedNotchBarPainter({
    required this.color,
    required this.borderColor,
    required this.shadowColor,
    required this.cornerRadius,
    required this.notchRadius,
    required this.notchDepth,
  });

  final Color color;
  final Color borderColor;
  final Color shadowColor;
  final double cornerRadius;
  final double notchRadius;
  final double notchDepth;

  Path _buildPath(Size size) {
    final w = size.width;
    final h = size.height;
    final r = cornerRadius;
    final cx = w / 2;
    final nr = notchRadius;
    final nd = notchDepth;
    // Wide smooth shoulders flowing into a deep rounded U-shaped cradle
    final s = nr * 0.45;

    final path = Path()
      ..moveTo(r, 0)
      ..lineTo(cx - nr - s, 0)
      ..cubicTo(
        cx - nr + 4,
        0,
        cx - nr + 4,
        nd,
        cx,
        nd,
      )
      ..cubicTo(
        cx + nr - 4,
        nd,
        cx + nr - 4,
        0,
        cx + nr + s,
        0,
      )
      ..lineTo(w - r, 0)
      ..quadraticBezierTo(w, 0, w, r)
      ..lineTo(w, h - r)
      ..quadraticBezierTo(w, h, w - r, h)
      ..lineTo(r, h)
      ..quadraticBezierTo(0, h, 0, h - r)
      ..lineTo(0, r)
      ..quadraticBezierTo(0, 0, r, 0)
      ..close();
    return path;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final path = _buildPath(size);

    // Soft floating drop shadow (GPU-friendly blurred path)
    final shadowPaint = Paint()
      ..color = shadowColor
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12);
    canvas.save();
    canvas.translate(0, 4);
    canvas.drawPath(path, shadowPaint);
    canvas.restore();

    // Solid themed surface
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.fill
        ..isAntiAlias = true,
    );

    // Subtle crisp hairline rim border
    canvas.drawPath(
      path,
      Paint()
        ..color = borderColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0
        ..isAntiAlias = true,
    );
  }

  @override
  bool shouldRepaint(covariant _CurvedNotchBarPainter old) =>
      old.color != color ||
      old.borderColor != borderColor ||
      old.shadowColor != shadowColor;
}
