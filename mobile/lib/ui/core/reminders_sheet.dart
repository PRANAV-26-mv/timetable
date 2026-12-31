import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/models/timetable_models.dart';
import '../../data/services/api_service.dart';
import 'glass_widgets.dart';
import 'theme.dart';

const List<(String, String, IconData)> kReminderCategories = [
  ('extra_class', 'Extra Class', Icons.add_alert_rounded),
  ('exam', 'Exam / Quiz', Icons.edit_note_rounded),
  ('assignment', 'Assignment', Icons.assignment_outlined),
  ('meeting', 'Meeting', Icons.groups_outlined),
  ('general', 'General', Icons.notifications_none_rounded),
];

/// Opens a sleek Emerald Aurora bottom sheet to create a Custom Reminder
/// choosing **Specific Date**, **Daily**, or **Weekly** right at creation time.
Future<bool> showCreateReminderSheet(
  BuildContext context, {
  required ApiService api,
}) async {
  final titleCtrl = TextEditingController();
  final noteCtrl = TextEditingController();
  String category = 'extra_class';
  String repeatMode = 'once'; // once | daily | weekly
  final now = DateTime.now();
  DateTime selectedDate = now;
  TimeOfDay selectedTime = const TimeOfDay(hour: 16, minute: 30);
  int leadMinutes = 15;
  final Set<String> selectedDays = {'Monday', 'Wednesday'};
  bool saving = false;
  String? error;

  String fmtDate(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  String fmtTime(TimeOfDay t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  final saved = await showGeneralDialog<bool>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Close reminder',
    barrierColor: const Color(0x73000000),
    transitionDuration: const Duration(milliseconds: 280),
    transitionBuilder: (ctx, anim, _, child) {
      final curved = CurvedAnimation(parent: anim, curve: Curves.easeOutBack, reverseCurve: Curves.easeInCubic);
      return FadeTransition(
        opacity: anim,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.88, end: 1.0).animate(curved),
          child: child,
        ),
      );
    },
    pageBuilder: (ctx, _, _) => StatefulBuilder(
      builder: (ctx, setModal) => AnimatedPadding(
        duration: const Duration(milliseconds: 160),
        padding: EdgeInsets.fromLTRB(18, 24, 18, MediaQuery.of(ctx).viewInsets.bottom + 24),
        child: Center(
          child: Material(
            color: Colors.transparent,
            child: Container(
              constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.84, maxWidth: 460),
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
              decoration: BoxDecoration(
                color: AppTheme.sheetBg(ctx),
                borderRadius: BorderRadius.circular(26),
                border: Border.all(color: const Color(0x28FFFFFF)),
                boxShadow: const [BoxShadow(color: Color(0x44000000), blurRadius: 30, offset: Offset(0, 14))],
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'Create Reminder',
                            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, letterSpacing: -0.4),
                          ),
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          tooltip: 'Close',
                          onPressed: () => Navigator.pop(ctx, false),
                          icon: const Icon(Icons.close_rounded),
                        ),
                      ],
                    ),
              const SizedBox(height: 4),
              const Text(
                'Add extra class, exam, or daily alert.',
                style: TextStyle(fontSize: 12.5, color: AppTheme.textMuted),
              ),
              const SizedBox(height: 14),

              // Category chips
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: kReminderCategories.map((cat) {
                    final active = category == cat.$1;
                    return Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        avatar: Icon(cat.$3, size: 15, color: active ? Colors.white : AppTheme.accent),
                        label: Text(cat.$2),
                        selected: active,
                        selectedColor: AppTheme.midnight,
                        labelStyle: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: active ? Colors.white : AppTheme.textSecondary,
                        ),
                        onSelected: (_) => setModal(() => category = cat.$1),
                      ),
                    );
                  }).toList(),
                ),
              ),
              const SizedBox(height: 12),

              TextField(
                controller: titleCtrl,
                decoration: const InputDecoration(
                  labelText: 'Reminder Title',
                  hintText: 'e.g., Extra DBMS Class',
                  prefixIcon: Icon(Icons.title_rounded),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: noteCtrl,
                decoration: const InputDecoration(
                  labelText: 'Venue / Note (optional)',
                  hintText: 'e.g., ME301 · Prof. Rao',
                  prefixIcon: Icon(Icons.room_outlined),
                ),
              ),
              const SizedBox(height: 14),

              // Repeat Mode (Chosen right when creating!)
              const Text('Schedule Repeat', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppTheme.textSecondary)),
              const SizedBox(height: 8),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'once', label: Text('Specific Date')),
                  ButtonSegment(value: 'daily', label: Text('Daily')),
                  ButtonSegment(value: 'weekly', label: Text('Weekly')),
                ],
                selected: {repeatMode},
                onSelectionChanged: (s) {
                  HapticFeedback.selectionClick();
                  setModal(() => repeatMode = s.first);
                },
              ),
              const SizedBox(height: 12),

              // Date & Time Pickers
              Row(
                children: [
                  if (repeatMode == 'once') ...[
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          final picked = await showDatePicker(
                            context: ctx,
                            initialDate: selectedDate,
                            firstDate: now.subtract(const Duration(days: 1)),
                            lastDate: now.add(const Duration(days: 730)),
                          );
                          if (picked != null) setModal(() => selectedDate = picked);
                        },
                        icon: const Icon(Icons.calendar_today_rounded, size: 16),
                        label: Text(fmtDate(selectedDate)),
                      ),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        final picked = await showTimePicker(context: ctx, initialTime: selectedTime);
                        if (picked != null) setModal(() => selectedTime = picked);
                      },
                      icon: const Icon(Icons.schedule_rounded, size: 17),
                      label: Text(formatTime12h(fmtTime(selectedTime))),
                    ),
                  ),
                ],
              ),

              if (repeatMode == 'weekly') ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: const ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday']
                      .map((d) {
                    final on = selectedDays.contains(d);
                    return FilterChip(
                      label: Text(d.substring(0, 3)),
                      selected: on,
                      selectedColor: AppTheme.accentSoft,
                      checkmarkColor: AppTheme.accent,
                      onSelected: (v) => setModal(() {
                        if (v) {
                          selectedDays.add(d);
                        } else {
                          selectedDays.remove(d);
                        }
                      }),
                    );
                  }).toList(),
                ),
              ],

              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('Alert Before', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: AppTheme.textSecondary)),
                  DropdownButton<int>(
                    value: leadMinutes,
                    items: const [
                      DropdownMenuItem(value: 0, child: Text('At exact time')),
                      DropdownMenuItem(value: 5, child: Text('5 min before')),
                      DropdownMenuItem(value: 10, child: Text('10 min before')),
                      DropdownMenuItem(value: 15, child: Text('15 min before')),
                      DropdownMenuItem(value: 30, child: Text('30 min before')),
                      DropdownMenuItem(value: 60, child: Text('1 hour before')),
                    ],
                    onChanged: (v) => setModal(() => leadMinutes = v ?? 0),
                  ),
                ],
              ),

              if (error != null) ...[
                const SizedBox(height: 8),
                Text(error!, style: const TextStyle(color: AppTheme.red, fontSize: 12.5, fontWeight: FontWeight.w600)),
              ],

              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: saving
                    ? null
                    : () async {
                        final title = titleCtrl.text.trim();
                        if (title.isEmpty) {
                          setModal(() => error = 'Please enter a reminder title.');
                          return;
                        }
                        if (repeatMode == 'weekly' && selectedDays.isEmpty) {
                          setModal(() => error = 'Pick at least one weekday.');
                          return;
                        }
                        setModal(() {
                          saving = true;
                          error = null;
                        });
                        try {
                          await api.createReminder(
                            CustomReminderItem(
                              id: 0,
                              title: title,
                              category: category,
                              note: noteCtrl.text.trim(),
                              repeatMode: repeatMode,
                              reminderDate: repeatMode == 'once' ? fmtDate(selectedDate) : '',
                              weekdays: repeatMode == 'weekly' ? selectedDays.join(',') : '',
                              reminderTime: fmtTime(selectedTime),
                              leadMinutes: leadMinutes,
                              isActive: true,
                            ),
                          );
                          if (ctx.mounted) Navigator.pop(ctx, true);
                        } catch (e) {
                          if (ctx.mounted) {
                            setModal(() {
                              saving = false;
                              error = e.toString();
                            });
                          }
                        }
                      },
                icon: saving
                    ? const SizedBox(width: 17, height: 17, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.alarm_add_rounded),
                label: const Text('Save Reminder & Set Alarm'),
              ),
            ],
          ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  return saved == true;
}

class CustomRemindersSection extends StatelessWidget {
  const CustomRemindersSection({
    super.key,
    required this.reminders,
    required this.onAdd,
    required this.onToggle,
    required this.onDelete,
  });

  final List<CustomReminderItem> reminders;
  final VoidCallback onAdd;
  final void Function(CustomReminderItem item, bool active) onToggle;
  final void Function(CustomReminderItem item) onDelete;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text('Custom Reminders', style: TextStyle(fontSize: 17.5, fontWeight: FontWeight.w800)),
            TextButton.icon(
              onPressed: onAdd,
              icon: const Icon(Icons.add_alarm_rounded, size: 17),
              label: const Text('Add'),
            ),
          ],
        ),
        const SizedBox(height: 6),
        if (reminders.isEmpty)
          GlassCard(
            onTap: onAdd,
            padding: const EdgeInsets.all(14),
            borderRadius: 18,
            child: Row(
              children: [
                Icon(Icons.add_alert_rounded, color: AppTheme.accent, size: 22),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('No reminders', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                      Text('Tap to add extra class or daily alert', style: TextStyle(fontSize: 12, color: AppTheme.textMuted)),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right_rounded, color: AppTheme.textMuted),
              ],
            ),
          )
        else
          ...reminders.map(
            (r) => GlassCard(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              borderRadius: 16,
              child: Opacity(
                opacity: r.isActive ? 1.0 : 0.55,
                child: Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(color: AppTheme.accentSoft, borderRadius: BorderRadius.circular(11)),
                      child: Icon(
                        r.repeatMode == 'daily' ? Icons.repeat_rounded : Icons.event_available_rounded,
                        color: AppTheme.accent,
                        size: 18,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(r.title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                          Text(
                            '${r.scheduleLabel} · ${formatTime12h(r.reminderTime)}${r.leadMinutes > 0 ? " (${r.leadMinutes}m before)" : ""}${r.note.isNotEmpty ? " · ${r.note}" : ""}',
                            style: const TextStyle(fontSize: 11.6, color: AppTheme.textMuted),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    Switch(
                      value: r.isActive,
                      onChanged: (v) => onToggle(r, v),
                    ),
                    IconButton(
                      tooltip: 'Delete reminder',
                      icon: const Icon(Icons.delete_outline_rounded, size: 19, color: AppTheme.red),
                      onPressed: () => onDelete(r),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}
