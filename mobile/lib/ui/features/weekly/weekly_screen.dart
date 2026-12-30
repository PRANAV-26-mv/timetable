import 'package:flutter/material.dart';

import '../../../data/models/timetable_models.dart';
import '../../../data/services/api_service.dart';
import '../../core/glass_widgets.dart';
import '../../core/theme.dart';
import '../../core/venue_detail_sheet.dart';

class WeeklyScreen extends StatefulWidget {
  const WeeklyScreen({
    super.key,
    required this.api,
    required this.dashboard,
    required this.onTimetableChanged,
  });

  final ApiService api;
  final DashboardData? dashboard;
  final Future<void> Function() onTimetableChanged;

  @override
  State<WeeklyScreen> createState() => _WeeklyScreenState();
}

class _WeeklyScreenState extends State<WeeklyScreen> {
  String _selectedDay = 'Monday';

  @override
  void initState() {
    super.initState();
    final todayName = widget.dashboard?.today.dayName ?? '';
    if (kCollegeDays.contains(todayName)) {
      _selectedDay = todayName;
    }
  }

  Future<void> _openEditor({ClassSession? existing}) async {
    final subjCtrl = TextEditingController(text: existing?.subject ?? '');
    final codeCtrl = TextEditingController(text: existing?.subjectCode ?? '');
    final roomCtrl = TextEditingController(text: existing?.classroom ?? '');
    final facCtrl = TextEditingController(text: existing?.faculty ?? '');
    var day = existing?.day ?? _selectedDay;
    var type = existing?.classType ?? 'lecture';
    var start = existing?.startTime ?? '09:00';
    var end = existing?.endTime ?? '10:00';

    Future<String?> pickTime(BuildContext ctx, String initial) async {
      final p = initial.split(':');
      final res = await showTimePicker(
        context: ctx,
        initialTime: TimeOfDay(
          hour: int.tryParse(p.isNotEmpty ? p[0] : '9') ?? 9,
          minute: int.tryParse(p.length > 1 ? p[1] : '0') ?? 0,
        ),
      );
      if (res == null) return null;
      return '${res.hour.toString().padLeft(2, '0')}:${res.minute.toString().padLeft(2, '0')}';
    }

    final action = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.surfaceSolid,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Padding(
          padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(ctx).viewInsets.bottom + 24),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(existing == null ? 'Add Class' : 'Edit Class', style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
                const SizedBox(height: 14),
                DropdownButtonFormField<String>(
                  initialValue: day,
                  decoration: const InputDecoration(labelText: 'Day'),
                  items: kCollegeDays.map((d) => DropdownMenuItem(value: d, child: Text(d))).toList(),
                  onChanged: (v) => setModalState(() => day = v ?? day),
                ),
                const SizedBox(height: 10),
                TextField(controller: subjCtrl, decoration: const InputDecoration(labelText: 'Subject Name')),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(child: TextField(controller: codeCtrl, decoration: const InputDecoration(labelText: 'Code'))),
                    const SizedBox(width: 10),
                    Expanded(child: TextField(controller: roomCtrl, decoration: const InputDecoration(labelText: 'Classroom'))),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(controller: facCtrl, decoration: const InputDecoration(labelText: 'Faculty')),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () async {
                          final t = await pickTime(ctx, start);
                          if (t != null) setModalState(() => start = t);
                        },
                        child: Text('Start: ${formatTime12h(start)}'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () async {
                          final t = await pickTime(ctx, end);
                          if (t != null) setModalState(() => end = t);
                        },
                        child: Text('End: ${formatTime12h(end)}'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: type,
                  decoration: const InputDecoration(labelText: 'Type'),
                  items: const ['lecture', 'lab', 'tutorial', 'free', 'break']
                      .map((t) => DropdownMenuItem(value: t, child: Text(t.toUpperCase())))
                      .toList(),
                  onChanged: (v) => setModalState(() => type = v ?? type),
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    if (existing != null) ...[
                      OutlinedButton(
                        onPressed: () => Navigator.pop(ctx, 'delete'),
                        style: OutlinedButton.styleFrom(foregroundColor: AppTheme.red),
                        child: const Text('Delete'),
                      ),
                      const SizedBox(width: 10),
                    ],
                    Expanded(
                      child: FilledButton(
                        onPressed: () => Navigator.pop(ctx, 'save'),
                        child: const Text('Save & Reschedule'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );

    if (action == null) return;
    try {
      if (action == 'delete' && existing != null) {
        await widget.api.deleteClass(existing.id);
      } else if (action == 'save') {
        if (subjCtrl.text.trim().isEmpty) return;
        if (existing == null) {
          await widget.api.addClass(
            ClassSession(
              id: 0,
              day: day,
              subject: subjCtrl.text.trim(),
              subjectCode: codeCtrl.text.trim(),
              startTime: start,
              endTime: end,
              startDisplay: formatTime12h(start),
              endDisplay: formatTime12h(end),
              classroom: roomCtrl.text.trim(),
              faculty: facCtrl.text.trim(),
              classType: type,
              isFree: type == 'free' || type == 'break',
            ),
          );
        } else {
          await widget.api.updateClass(existing.id, {
            'day': day,
            'subject': subjCtrl.text.trim(),
            'subject_code': codeCtrl.text.trim(),
            'start_time': start,
            'end_time': end,
            'classroom': roomCtrl.text.trim(),
            'faculty': facCtrl.text.trim(),
            'class_type': type,
            'is_free': type == 'free' || type == 'break',
          });
        }
      }
      await widget.onTimetableChanged();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Timetable updated & local alarms rescheduled.')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final sessions = widget.dashboard?.weekly[_selectedDay] ?? [];

    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 110),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'Weekly Timetable',
              style: TextStyle(fontSize: 25, fontWeight: FontWeight.w800, letterSpacing: -0.5),
            ),
            IconButton.filledTonal(
              tooltip: 'Add Class',
              onPressed: () => _openEditor(),
              icon: const Icon(Icons.add_rounded),
            ),
          ],
        ),
        const SizedBox(height: 12),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: kCollegeDays.map((day) {
              final selected = day == _selectedDay;
              return Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text(day.substring(0, 3)),
                  selected: selected,
                  onSelected: (_) => setState(() => _selectedDay = day),
                  selectedColor: AppTheme.textPrimary,
                  labelStyle: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: selected ? Colors.white : AppTheme.textSecondary,
                  ),
                ),
              );
            }).toList(),
          ),
        ),
        const SizedBox(height: 14),
        if (sessions.isEmpty)
          GlassCard(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 20),
                child: Text('No classes scheduled on $_selectedDay.', style: const TextStyle(color: AppTheme.textSecondary)),
              ),
            ),
          )
        else
          ...sessions.map((c) {
            final isFree = c.isFree || c.classType == 'break';
            return GlassCard(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(15),
              borderRadius: 18,
              tintColor: isFree ? const Color(0x99F1F5F9) : AppTheme.surface,
              onTap: () => isFree
                  ? _openEditor(existing: c)
                  : showVenueDetailSheet(
                      context,
                      c,
                      onEdit: () => _openEditor(existing: c),
                    ),
              child: Row(
                children: [
                  SizedBox(
                    width: 82,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(c.startDisplay, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppTheme.accent)),
                        Text(c.endDisplay, style: const TextStyle(fontSize: 11.5, color: AppTheme.textMuted)),
                      ],
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(c.subject, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                        const SizedBox(height: 2),
                        Text(
                          isFree
                              ? c.classType.toUpperCase()
                              : '${c.classroom.isNotEmpty ? c.classroom : "As assigned"}${c.faculty.isNotEmpty ? " · ${c.faculty}" : ""}',
                          style: const TextStyle(fontSize: 12.5, color: AppTheme.textMuted),
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.edit_outlined, size: 18, color: AppTheme.textMuted),
                ],
              ),
            );
          }),
      ],
    );
  }
}
