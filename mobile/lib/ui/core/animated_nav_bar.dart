import 'package:flutter/material.dart';

import 'app_feedback.dart';
import 'glass_widgets.dart';
import 'theme.dart';

class AnimatedNavItem {
  const AnimatedNavItem({
    required this.icon,
    required this.selectedIcon,
    required this.label,
  });

  final IconData icon;
  final IconData selectedIcon;
  final String label;
}

/// Modern rounded floating bottom navigation bar with a smooth sliding pill
/// indicator, animated icon scale transitions, consistent alignment, and
/// reduced-motion compatibility.
class AnimatedBottomNavBar extends StatelessWidget {
  const AnimatedBottomNavBar({
    super.key,
    required this.items,
    required this.selectedIndex,
    required this.onSelected,
  });

  final List<AnimatedNavItem> items;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final safeIdx = selectedIndex.clamp(0, items.length - 1);
    final animDur = AppFeedback.duration(context, 240);
    final safeBottom = MediaQuery.viewPaddingOf(context).bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(12, 0, 12, 12 + safeBottom),
      child: RepaintBoundary(
        child: GlassCard(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
          borderRadius: 28,
          useBlur: true,
          tintColor: AppTheme.navTint,
          borderColor: AppTheme.ringColor.withValues(alpha: 0.35),
          child: SizedBox(
            height: 58,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final tabWidth = constraints.maxWidth / items.length;
                return Stack(
                  children: [
                    // Smooth sliding active pill indicator
                    AnimatedPositioned(
                      duration: animDur,
                      curve: Curves.easeOutCubic,
                      left: tabWidth * safeIdx + 3,
                      top: 3,
                      bottom: 3,
                      width: tabWidth - 6,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: AppTheme.accent,
                          borderRadius: BorderRadius.circular(20),
                          boxShadow: [
                            BoxShadow(
                              color: AppTheme.accent.withValues(alpha: 0.38),
                              blurRadius: 10,
                              offset: const Offset(0, 3),
                            ),
                          ],
                        ),
                      ),
                    ),
                    // Nav items
                    Row(
                      children: [
                        for (int i = 0; i < items.length; i++)
                          Expanded(
                            child: Semantics(
                              button: true,
                              selected: i == safeIdx,
                              label: items[i].label,
                              child: InkWell(
                                borderRadius: BorderRadius.circular(20),
                                onTap: () {
                                  if (i != safeIdx) {
                                    AppFeedback.selection();
                                    onSelected(i);
                                  }
                                },
                                child: Center(
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      AnimatedScale(
                                        duration: animDur,
                                        curve: Curves.easeOutBack,
                                        scale: i == safeIdx ? 1.12 : 0.94,
                                        child: Icon(
                                          i == safeIdx ? items[i].selectedIcon : items[i].icon,
                                          size: 21,
                                          color: i == safeIdx ? Colors.white : const Color(0xB8FFFFFF),
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      AnimatedDefaultTextStyle(
                                        duration: animDur,
                                        style: TextStyle(
                                          fontSize: 10.4,
                                          fontWeight: i == safeIdx ? FontWeight.w800 : FontWeight.w600,
                                          color: i == safeIdx ? Colors.white : const Color(0xA8FFFFFF),
                                          letterSpacing: 0.1,
                                        ),
                                        child: Text(
                                          items[i].label,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
