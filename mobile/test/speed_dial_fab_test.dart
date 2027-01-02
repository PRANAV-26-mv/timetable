import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smart_timetable_app/data/services/local_cache_service.dart';
import 'package:smart_timetable_app/ui/core/speed_dial_fab.dart';

void main() {
  testWidgets('SpeedDialFab rotates 45deg, expands actions, runs callback, and dismisses on backdrop tap',
      (tester) async {
    int uploadCalls = 0;
    int reminderCalls = 0;
    final key = GlobalKey<SpeedDialFabState>();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Stack(
            fit: StackFit.expand,
            children: [
              const Center(child: Text('Home Content')),
              SpeedDialFab(
                key: key,
                actions: [
                  SpeedDialAction(
                    icon: Icons.upload_file_rounded,
                    label: 'Upload Timetable',
                    onTap: () => uploadCalls++,
                  ),
                  SpeedDialAction(
                    icon: Icons.add_alarm_rounded,
                    label: 'Add Reminder',
                    onTap: () => reminderCalls++,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );

    final fabRotation = find.descendant(
      of: find.byType(SpeedDialFab),
      matching: find.byType(RotationTransition),
    );

    // Initially closed: labels hidden, rotation at 0.0
    expect(key.currentState!.isOpen, isFalse);
    expect(find.text('Upload Timetable'), findsNothing);
    expect(find.text('Add Reminder'), findsNothing);
    expect(tester.widget<RotationTransition>(fabRotation).turns.value, 0.0);

    // Tap "+" to expand menu
    await tester.tap(find.byIcon(Icons.add_rounded));
    await tester.pumpAndSettle();

    expect(key.currentState!.isOpen, isTrue);
    expect(find.text('Upload Timetable'), findsOneWidget);
    expect(find.text('Add Reminder'), findsOneWidget);
    // 0.125 turns == 45 degrees
    expect(tester.widget<RotationTransition>(fabRotation).turns.value, closeTo(0.125, 0.001));

    // Selecting an option runs callback and closes the menu
    await tester.tap(find.text('Upload Timetable'));
    await tester.pumpAndSettle();

    expect(uploadCalls, 1);
    expect(reminderCalls, 0);
    expect(key.currentState!.isOpen, isFalse);
    expect(tester.widget<RotationTransition>(fabRotation).turns.value, closeTo(0.0, 0.001));

    // Re-open and dismiss by tapping dimmed backdrop outside
    await tester.tap(find.byIcon(Icons.add_rounded));
    await tester.pumpAndSettle();
    expect(key.currentState!.isOpen, isTrue);

    await tester.tapAt(const Offset(40, 40));
    await tester.pumpAndSettle();
    expect(key.currentState!.isOpen, isFalse);
  });

  test('LocalCacheService persists and clears completed upload state', () async {
    SharedPreferences.setMockInitialValues({});
    final cache = LocalCacheService();

    expect(await cache.hasCompletedUpload(), isFalse);
    await cache.setHasCompletedUpload(true);
    expect(await cache.hasCompletedUpload(), isTrue);

    await cache.clearAll();
    expect(await cache.hasCompletedUpload(), isFalse);
  });
}
