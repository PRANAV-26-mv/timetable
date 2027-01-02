import 'package:flutter/material.dart';

import 'app_feedback.dart';
import 'theme.dart';

/// Battery-friendly pulsing loading skeleton placeholder.
class LoadingSkeletonList extends StatefulWidget {
  const LoadingSkeletonList({super.key, this.count = 3, this.height = 72});
  final int count;
  final double height;

  @override
  State<LoadingSkeletonList> createState() => _LoadingSkeletonListState();
}

class _LoadingSkeletonListState extends State<LoadingSkeletonList> with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 950),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (AppFeedback.shouldReduceMotion(context)) {
      _ctrl.stop();
      _ctrl.value = 0.5;
    } else if (!_ctrl.isAnimating) {
      _ctrl.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final baseColor = AppTheme.isDark(context)
        ? const Color(0xFF1F2233)
        : const Color(0xFFE6E8F2);
    final hiColor = AppTheme.isDark(context)
        ? const Color(0xFF2B2F46)
        : const Color(0xFFF3F4FA);

    return AnimatedBuilder(
      animation: _ctrl,
      builder: (_, _) {
        final color = Color.lerp(baseColor, hiColor, _ctrl.value)!;
        return Column(
          children: List.generate(
            widget.count,
            (_) => Container(
              height: widget.height,
              margin: const EdgeInsets.only(bottom: 10),
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(18),
              ),
            ),
          ),
        );
      },
    );
  }
}
