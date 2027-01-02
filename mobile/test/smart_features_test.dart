import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smart_timetable_app/data/services/local_cache_service.dart';
import 'package:smart_timetable_app/ui/core/animated_nav_bar.dart';
import 'package:smart_timetable_app/ui/core/daily_progress_ring.dart';

void main() {
  test('LocalCacheService muted subjects and holiday/leave suppression work offline', () async {
    SharedPreferences.setMockInitialValues({});
    final cache = LocalCacheService();

    // Per-subject mute/unmute
    expect(await cache.getMutedSubjects(), isEmpty);
    expect(await cache.toggleMutedSubject('Maths'), isTrue);
    expect(await cache.getMutedSubjects(), contains('maths'));
    expect(await cache.toggleMutedSubject('Maths'), isFalse);
    expect(await cache.getMutedSubjects(), isEmpty);

    // Holiday & Personal Leave suppression
    expect(
      LocalCacheService.isDateSuppressedSync(
        enabled: true,
        dates: ['2027-01-15'],
        leaveStart: '2027-01-20',
        leaveEnd: '2027-01-22',
        dateIso: '2027-01-15',
      ),
      isTrue,
    );
    expect(
      LocalCacheService.isDateSuppressedSync(
        enabled: false,
        dates: ['2027-01-15'],
        leaveStart: '2027-01-20',
        leaveEnd: '2027-01-22',
        dateIso: '2027-01-15',
      ),
      isFalse,
    );
    expect(
      LocalCacheService.isDateSuppressedSync(
        enabled: false,
        dates: const [],
        leaveStart: '2027-01-20',
        leaveEnd: '2027-01-22',
        dateIso: '2027-01-21',
      ),
      isTrue,
    );
    expect(
      LocalCacheService.isDateSuppressedSync(
        enabled: false,
        dates: const [],
        leaveStart: '2027-01-20',
        leaveEnd: '2027-01-22',
        dateIso: '2027-01-23',
      ),
      isFalse,
    );
  });

  testWidgets('DailyProgressCard shows total, done, left, and percentage', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: DailyProgressCard(done: 3, total: 5, ratio: 0.6),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('60%'), findsOneWidget);
    expect(find.text('5'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(find.text('Daily Progress'), findsOneWidget);
  });

  testWidgets('AnimatedBottomNavBar switches tabs smoothly', (tester) async {
    int selected = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: StatefulBuilder(
          builder: (ctx, setState) => Scaffold(
            bottomNavigationBar: AnimatedBottomNavBar(
              selectedIndex: selected,
              onSelected: (i) => setState(() => selected = i),
              items: const [
                AnimatedNavItem(icon: Icons.today_outlined, selectedIcon: Icons.today_rounded, label: 'Today'),
                AnimatedNavItem(icon: Icons.tune_outlined, selectedIcon: Icons.tune_rounded, label: 'Settings'),
              ],
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    expect(selected, 1);
  });
}
