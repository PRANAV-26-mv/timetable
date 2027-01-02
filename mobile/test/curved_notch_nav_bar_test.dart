import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_timetable_app/ui/core/curved_notch_nav_bar.dart';

void main() {
  testWidgets('CurvedNotchBottomBar switches tabs, rotates + 45deg, fans out actions, and closes cleanly',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    int activePage = 0;
    int uploadTaps = 0;
    final key = GlobalKey<CurvedNotchBottomBarState>();

    await tester.pumpWidget(
      MaterialApp(
        home: StatefulBuilder(
          builder: (ctx, setState) => Scaffold(
            body: Stack(
              fit: StackFit.expand,
              children: [
                Center(child: Text('Page $activePage')),
                CurvedNotchBottomBar(
                  key: key,
                  activePageIndex: activePage,
                  onSelectPage: (p) => setState(() => activePage = p),
                  leftItems: const [
                    NotchNavDestination(icon: Icons.today_outlined, selectedIcon: Icons.today_rounded, label: 'Today', pageIndex: 0),
                    NotchNavDestination(icon: Icons.calendar_view_week_outlined, selectedIcon: Icons.calendar_view_week_rounded, label: 'Weekly', pageIndex: 1),
                  ],
                  rightItems: const [
                    NotchNavDestination(icon: Icons.history_outlined, selectedIcon: Icons.history_rounded, label: 'History', pageIndex: 4),
                    NotchNavDestination(icon: Icons.tune_outlined, selectedIcon: Icons.tune_rounded, label: 'Settings', pageIndex: 3),
                  ],
                  fanActions: [
                    FanMenuAction(icon: Icons.upload_file_rounded, label: 'Upload', onTap: () => uploadTaps++),
                    FanMenuAction(icon: Icons.add_alarm_rounded, label: 'Reminder', onTap: () {}),
                    FanMenuAction(icon: Icons.credit_card_rounded, label: 'Pass', onTap: () {}),
                    FanMenuAction(icon: Icons.calendar_month_rounded, label: 'Monthly', onTap: () {}),
                    FanMenuAction(icon: Icons.restaurant_menu_rounded, label: 'Mess Menu', onTap: () {}),
                    FanMenuAction(icon: Icons.admin_panel_settings_rounded, label: 'Admin', onTap: () {}),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );

    // Tab navigation works
    await tester.tap(find.text('Weekly'));
    await tester.pumpAndSettle();
    expect(activePage, 1);

    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    expect(activePage, 3);

    // Center "+" rotation starts at 0.0 and fan menu is hidden
    final fabRot = find.descendant(
      of: find.byType(CurvedNotchBottomBar),
      matching: find.byType(RotationTransition),
    );
    expect(key.currentState!.isMenuOpen, isFalse);
    expect(find.text('Upload'), findsNothing);
    expect(tester.widget<RotationTransition>(fabRot).turns.value, closeTo(0.0, 0.001));

    // Tap central "+" -> rotates 45 deg (0.125 turns) and expands fan menu
    await tester.tap(find.byIcon(Icons.add_rounded));
    await tester.pumpAndSettle();
    expect(key.currentState!.isMenuOpen, isTrue);
    expect(tester.widget<RotationTransition>(fabRot).turns.value, closeTo(0.125, 0.001));
    expect(find.text('Upload'), findsOneWidget);
    expect(find.text('Admin'), findsOneWidget);

    // Selecting Upload invokes callback & closes menu
    await tester.tap(find.text('Upload'));
    await tester.pumpAndSettle();
    expect(uploadTaps, 1);
    expect(key.currentState!.isMenuOpen, isFalse);

    // Re-open and dismiss by tapping dimmed backdrop outside
    await tester.tap(find.byIcon(Icons.add_rounded));
    await tester.pumpAndSettle();
    expect(key.currentState!.isMenuOpen, isTrue);

    await tester.tapAt(const Offset(30, 80));
    await tester.pumpAndSettle();
    expect(key.currentState!.isMenuOpen, isFalse);
  });
}
