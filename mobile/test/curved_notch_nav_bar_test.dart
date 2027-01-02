import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_timetable_app/ui/core/curved_notch_nav_bar.dart';

void main() {
  testWidgets('CurvedNotchBottomBar switches tabs, rotates + 45deg, zero overlap on 360dp screen',
      (tester) async {
    // Narrow Android phone viewport to catch any tight crowding or overlap!
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    int activePage = 0;
    int uploadTaps = 0;
    final key = GlobalKey<CurvedNotchBottomBarState>();

    final labels = ['Upload', 'Reminder', 'Pass', 'Monthly', 'Mess Menu', 'Garden', 'Admin'];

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
                    FanMenuAction(icon: Icons.park_rounded, label: 'Garden', onTap: () {}),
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

    final fabIconFinder = find.byIcon(Icons.add_rounded);
    final fabRect = tester.getRect(fabIconFinder).inflate(14); // full 58x58 button rect

    final fabRot = find.descendant(
      of: find.byType(CurvedNotchBottomBar),
      matching: find.byType(RotationTransition),
    );
    expect(key.currentState!.isMenuOpen, isFalse);
    expect(tester.widget<RotationTransition>(fabRot).turns.value, closeTo(0.0, 0.001));

    // Tap central "+" -> rotates 45 deg and expands ALL 7 actions above it
    await tester.tap(fabIconFinder);
    await tester.pumpAndSettle();
    expect(key.currentState!.isMenuOpen, isTrue);
    expect(tester.widget<RotationTransition>(fabRot).turns.value, closeTo(0.125, 0.001));

    // Assert NO fan item overlaps the "+" button OR any other fan item!
    final itemRects = <String, Rect>{};
    for (final lbl in labels) {
      final f = find.text(lbl);
      expect(f, findsOneWidget);
      final r = tester.getRect(f);
      expect(r.overlaps(fabRect), isFalse, reason: 'Label "$lbl" ($r) overlapped "+" button ($fabRect)');
      expect(r.bottom < fabRect.top, isTrue, reason: 'Label "$lbl" ($r) must sit strictly above "+" button ($fabRect)');
      for (final other in itemRects.entries) {
        expect(
          r.overlaps(other.value),
          isFalse,
          reason: 'Label "$lbl" ($r) overlapped "${other.key}" (${other.value})',
        );
      }
      itemRects[lbl] = r;
    }

    // Selecting Upload invokes callback & closes menu
    await tester.tap(find.text('Upload'));
    await tester.pumpAndSettle();
    expect(uploadTaps, 1);
    expect(key.currentState!.isMenuOpen, isFalse);

    // Re-open and dismiss by tapping dimmed backdrop outside
    await tester.tap(fabIconFinder);
    await tester.pumpAndSettle();
    expect(key.currentState!.isMenuOpen, isTrue);

    await tester.tapAt(const Offset(30, 80));
    await tester.pumpAndSettle();
    expect(key.currentState!.isMenuOpen, isFalse);
  });
}
