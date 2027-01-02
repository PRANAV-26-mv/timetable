import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/services/android_system_service.dart';
import 'theme.dart';

/// Describes one expandable item in [SpeedDialFab].
class SpeedDialAction {
  const SpeedDialAction({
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

/// Battery-efficient, staggered Speed Dial Floating Action Button.
///
/// Uses a single [AnimationController] (300ms forward / 250ms reverse) with zero
/// active tickers when closed. Positioned cleanly above the floating bottom nav bar.
class SpeedDialFab extends StatefulWidget {
  const SpeedDialFab({
    super.key,
    required this.actions,
    this.bottomOffset = 94,
    this.rightOffset = 18,
  });

  final List<SpeedDialAction> actions;
  final double bottomOffset;
  final double rightOffset;

  @override
  State<SpeedDialFab> createState() => SpeedDialFabState();
}

class SpeedDialFabState extends State<SpeedDialFab> with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _backdropAnim;
  late final Animation<double> _rotateAnim;
  bool _isOpen = false;

  bool get isOpen => _isOpen;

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

  void toggle() {
    HapticFeedback.lightImpact();
    AndroidSystemService().playSound('click');
    if (_isOpen) {
      close();
    } else {
      setState(() => _isOpen = true);
      _ctrl.forward();
    }
  }

  void close({bool animate = true}) {
    if (!_isOpen && _ctrl.isDismissed) return;
    setState(() => _isOpen = false);
    if (animate) {
      _ctrl.reverse();
    } else {
      _ctrl.reset();
    }
  }

  void _selectAction(SpeedDialAction action) {
    HapticFeedback.lightImpact();
    AndroidSystemService().playSound('click');
    close();
    action.onTap();
  }

  @override
  Widget build(BuildContext context) {
    final actions = widget.actions;
    if (actions.isEmpty) return const SizedBox.shrink();

    final isDark = AppTheme.isDark(context);
    final bottomPad = widget.bottomOffset + MediaQuery.viewPaddingOf(context).bottom;
    final count = actions.length;

    return Stack(
      fit: StackFit.expand,
      children: [
        // Subtle dimmed backdrop when expanded; tap anywhere outside to dismiss.
        AnimatedBuilder(
          animation: _backdropAnim,
          builder: (context, _) {
            final alpha = _backdropAnim.value;
            if (alpha <= 0.001 && !_isOpen) {
              return const SizedBox.shrink();
            }
            return IgnorePointer(
              ignoring: !_isOpen,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  HapticFeedback.selectionClick();
                  AndroidSystemService().playSound('click');
                  close();
                },
                child: ColoredBox(
                  color: Color.fromRGBO(
                    8,
                    8,
                    18,
                    (isDark ? 0.62 : 0.44) * alpha,
                  ),
                ),
              ),
            );
          },
        ),

        // Vertically expanding staggered menu + main circular "+" button
        Positioned(
          right: widget.rightOffset,
          bottom: bottomPad,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              // Build items from top (last staggered) down to bottom (first staggered)
              AnimatedBuilder(
                animation: _ctrl,
                builder: (context, _) {
                  if (_ctrl.isDismissed && !_isOpen) {
                    return const SizedBox.shrink();
                  }
                  return IgnorePointer(
                    ignoring: !_isOpen,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        for (int i = count - 1; i >= 0; i--)
                          _buildActionRow(context, actions[i], i, count, isDark),
                        const SizedBox(height: 6),
                      ],
                    ),
                  );
                },
              ),

              // Main circular "+" FAB rotating 45° to "×"
              RepaintBoundary(
                child: Semantics(
                  button: true,
                  label: _isOpen ? 'Close quick actions menu' : 'Open quick actions menu',
                  child: Material(
                    color: AppTheme.accent,
                    shape: const CircleBorder(),
                    elevation: _isOpen ? 10 : 7,
                    shadowColor: AppTheme.accent.withValues(alpha: 0.48),
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: toggle,
                      child: Container(
                        width: 56,
                        height: 56,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: Colors.white.withValues(alpha: isDark ? 0.22 : 0.34),
                            width: 1.2,
                          ),
                        ),
                        child: RotationTransition(
                          turns: _rotateAnim,
                          child: const Icon(
                            Icons.add_rounded,
                            color: Colors.white,
                            size: 28,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildActionRow(
    BuildContext context,
    SpeedDialAction action,
    int index,
    int total,
    bool isDark,
  ) {
    // Stagger earliest item closest to the "+" button upwards across [0.0, 1.0].
    final double step = total > 1 ? 0.42 / (total - 1) : 0.0;
    final double start = (index * step).clamp(0.0, 0.48);
    final double end = (start + 0.52).clamp(0.52, 1.0);

    final curved = CurvedAnimation(
      parent: _ctrl,
      curve: Interval(start, end, curve: Curves.easeOutBack),
      reverseCurve: Interval(
        (0.45 - start).clamp(0.0, 0.45),
        1.0,
        curve: Curves.easeInCubic,
      ),
    );
    final fade = CurvedAnimation(
      parent: _ctrl,
      curve: Interval(start, end, curve: Curves.easeOut),
      reverseCurve: Interval(0.0, (1.0 - start * 0.6).clamp(0.45, 1.0), curve: Curves.easeIn),
    );

    final iconTint = action.color ?? AppTheme.accent;
    final pillBg = isDark ? AppTheme.cardBg(context) : Colors.white;
    final pillBorder = isDark ? AppTheme.cardBorder(context) : AppTheme.accent.withValues(alpha: 0.16);

    return RepaintBoundary(
      child: Padding(
        padding: const EdgeInsets.only(right: 6, bottom: 12),
        child: FadeTransition(
          opacity: fade,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0, 0.42),
              end: Offset.zero,
            ).animate(curved),
            child: ScaleTransition(
              scale: Tween<double>(begin: 0.55, end: 1.0).animate(curved),
              alignment: Alignment.centerRight,
              child: GestureDetector(
                onTap: () => _selectAction(action),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Label pill
                    Material(
                      color: pillBg,
                      borderRadius: BorderRadius.circular(12),
                      elevation: isDark ? 4 : 5,
                      shadowColor: Colors.black.withValues(alpha: isDark ? 0.45 : 0.16),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: pillBorder, width: 1),
                        ),
                        child: Text(
                          action.label,
                          style: TextStyle(
                            fontSize: 12.6,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.1,
                            color: AppTheme.inkPrimary(context),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    // Small circular icon
                    Material(
                      color: pillBg,
                      shape: const CircleBorder(),
                      elevation: isDark ? 4 : 6,
                      shadowColor: iconTint.withValues(alpha: isDark ? 0.35 : 0.25),
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: () => _selectAction(action),
                        child: Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: iconTint.withValues(alpha: isDark ? 0.5 : 0.25),
                              width: 1.1,
                            ),
                          ),
                          child: Icon(action.icon, size: 20, color: iconTint),
                        ),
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
