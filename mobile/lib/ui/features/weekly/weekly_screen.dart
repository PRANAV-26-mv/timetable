import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../data/models/timetable_models.dart';
import '../../../data/services/api_service.dart';
import '../../core/app_feedback.dart';
import '../../core/glass_widgets.dart';
import '../../core/theme.dart';
import '../../core/venue_detail_sheet.dart';

class WeeklyScreen extends StatefulWidget {
  const WeeklyScreen({
    super.key,
    required this.api,
    required this.dashboard,
    required this.onTimetableChanged,
    this.initialMonthly = false,
  });

  final ApiService api;
  final DashboardData? dashboard;
  final Future<void> Function() onTimetableChanged;
  final bool initialMonthly;

  @override
  State<WeeklyScreen> createState() => _WeeklyScreenState();
}

class _WeeklyScreenState extends State<WeeklyScreen> {
  String _selectedDay = 'Monday';
  late final PageController _dayPageCtrl;
  bool _monthlyMode = false;

  late int _calYear;
  late int _calMonth;
  String _selectedDateIso = '';
  bool _loadingMonth = false;
  bool _loadingDate = false;
  String? _monthError;
  MonthCalendarData? _monthData;
  DaySchedule? _selectedDateSchedule;

  @override
  void initState() {
    super.initState();
    final todayName = widget.dashboard?.today.dayName ?? '';
    if (kCollegeDays.contains(todayName)) {
      _selectedDay = todayName;
    }
    _dayPageCtrl = PageController(
      initialPage: kCollegeDays.indexOf(_selectedDay).clamp(0, kCollegeDays.length - 1),
    );
    final now = DateTime.now();
    _calYear = now.year;
    _calMonth = now.month;
    final todayIso = widget.dashboard?.today.date ?? '';
    _selectedDateIso = todayIso.isNotEmpty
        ? todayIso
        : '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    if (widget.initialMonthly) {
      _monthlyMode = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _loadMonth(_calYear, _calMonth, focusDate: _selectedDateIso);
      });
    }
  }

  @override
  void dispose() {
    _dayPageCtrl.dispose();
    super.dispose();
  }

  void _selectWeekDay(String day, {bool animate = true}) {
    final idx = kCollegeDays.indexOf(day);
    if (idx < 0) return;
    setState(() => _selectedDay = day);
    if (_dayPageCtrl.hasClients) {
      if (animate && !AppFeedback.shouldReduceMotion(context)) {
        _dayPageCtrl.animateToPage(
          idx,
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
        );
      } else {
        _dayPageCtrl.jumpToPage(idx);
      }
    }
  }

  @override
  void didUpdateWidget(covariant WeeklyScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialMonthly != oldWidget.initialMonthly) {
      setState(() => _monthlyMode = widget.initialMonthly);
      if (widget.initialMonthly && _monthData == null) {
        _loadMonth(_calYear, _calMonth, focusDate: _selectedDateIso);
      }
    }
  }

  Future<void> _loadMonth(int year, int month, {String? focusDate}) async {
    setState(() {
      _calYear = year;
      _calMonth = month;
      _loadingMonth = true;
      _monthError = null;
    });
    try {
      final data = await widget.api.fetchMonthCalendar(year, month);
      final target = focusDate ??
          (data.todayIso.startsWith('${year.toString().padLeft(4, '0')}-${month.toString().padLeft(2, '0')}')
              ? data.todayIso
              : '${year.toString().padLeft(4, '0')}-${month.toString().padLeft(2, '0')}-01');
      if (mounted) {
        setState(() {
          _monthData = data;
          _selectedDateIso = target;
          _loadingMonth = false;
        });
      }
      await _loadDateSchedule(target);
    } catch (e) {
      if (mounted) {
        setState(() {
          _monthError = e.toString();
          _loadingMonth = false;
        });
      }
    }
  }

  Future<void> _loadDateSchedule(String dateIso) async {
    setState(() {
      _selectedDateIso = dateIso;
      _loadingDate = true;
    });
    try {
      final sched = await widget.api.fetchScheduleForDate(dateIso);
      if (mounted) {
        setState(() {
          _selectedDateSchedule = sched;
          _loadingDate = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loadingDate = false);
    }
  }

  void _stepMonth(int delta) {
    var y = _calYear;
    var m = _calMonth + delta;
    if (m < 1) {
      m = 12;
      y -= 1;
    } else if (m > 12) {
      m = 1;
      y += 1;
    }
    _loadMonth(y, m);
  }

  void _jumpToday() {
    final iso = _monthData?.todayIso ?? '';
    if (iso.length == 10) {
      final p = iso.split('-');
      _loadMonth(int.parse(p[0]), int.parse(p[1]), focusDate: iso);
    } else {
      final now = DateTime.now();
      final fallback =
          '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
      _loadMonth(now.year, now.month, focusDate: fallback);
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
      if (_monthlyMode) {
        await _loadMonth(_calYear, _calMonth, focusDate: _selectedDateIso);
      }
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
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 118),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _monthlyMode ? 'MONTHLY CALENDAR' : 'WEEKLY SCHEDULE',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.0,
                    color: AppTheme.textMuted,
                  ),
                ),
                const Text(
                  'Timetable',
                  style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, letterSpacing: -0.6),
                ),
              ],
            ),
            IconButton.filledTonal(
              tooltip: 'Add Class',
              onPressed: () => _openEditor(),
              icon: const Icon(Icons.add_rounded),
            ),
          ],
        ),
        const SizedBox(height: 12),

        // Weekly / Monthly Segmented Toggle
        SegmentedButton<bool>(
          segments: const [
            ButtonSegment(value: false, icon: Icon(Icons.view_week_rounded, size: 17), label: Text('Weekly')),
            ButtonSegment(value: true, icon: Icon(Icons.calendar_month_rounded, size: 17), label: Text('Monthly')),
          ],
          selected: {_monthlyMode},
          onSelectionChanged: (s) {
            final goMonthly = s.first;
            HapticFeedback.selectionClick();
            setState(() => _monthlyMode = goMonthly);
            if (goMonthly && _monthData == null) {
              _loadMonth(_calYear, _calMonth, focusDate: _selectedDateIso);
            }
          },
        ),
        const SizedBox(height: 14),

        if (!_monthlyMode) ..._buildWeeklyView() else ..._buildMonthlyView(),
      ],
    );
  }

  List<Widget> _buildWeeklyView() {
    final nowIst = DateTime.now().toUtc().add(const Duration(hours: 5, minutes: 30));
    final monday = nowIst.subtract(Duration(days: nowIst.weekday - 1));
    final todayName = widget.dashboard?.today.dayName ?? '';

    return [
      // Horizontal weekly date selector highlighting today + "Today" return button
      Row(
        children: [
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: List.generate(kCollegeDays.length, (i) {
                  final day = kCollegeDays[i];
                  final dateObj = monday.add(Duration(days: i));
                  final isToday = day == todayName ||
                      (dateObj.day == nowIst.day && dateObj.month == nowIst.month && dateObj.year == nowIst.year);
                  final selected = day == _selectedDay;
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () {
                        AppFeedback.selection();
                        _selectWeekDay(day);
                      },
                      child: AnimatedContainer(
                        duration: AppFeedback.duration(context, 180),
                        width: 52,
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        decoration: BoxDecoration(
                          color: selected
                              ? AppTheme.accent
                              : (isToday ? AppTheme.accentSoft : AppTheme.cardBg(context)),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: selected
                                ? AppTheme.accent
                                : (isToday ? AppTheme.accent.withValues(alpha: 0.65) : AppTheme.cardBorder(context)),
                            width: isToday && !selected ? 1.5 : 1.0,
                          ),
                        ),
                        child: Column(
                          children: [
                            Text(
                              day.substring(0, 3),
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: selected ? Colors.white : AppTheme.inkMuted(context),
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${dateObj.day}',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                                color: selected ? Colors.white : AppTheme.inkPrimary(context),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }),
              ),
            ),
          ),
          if (kCollegeDays.contains(todayName) && _selectedDay != todayName)
            TextButton(
              onPressed: () {
                AppFeedback.tap();
                _selectWeekDay(todayName);
              },
              child: const Text('Today', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
            ),
        ],
      ),
      const SizedBox(height: 8),
      Text(
        'Swipe left or right to switch days · $_selectedDay',
        style: TextStyle(fontSize: 11.4, color: AppTheme.inkMuted(context), fontWeight: FontWeight.w600),
      ),
      const SizedBox(height: 10),
      SizedBox(
        height: 520,
        child: PageView.builder(
          controller: _dayPageCtrl,
          itemCount: kCollegeDays.length,
          onPageChanged: (idx) {
            AppFeedback.selection();
            setState(() => _selectedDay = kCollegeDays[idx]);
          },
          itemBuilder: (_, idx) {
            final day = kCollegeDays[idx];
            final sessions = widget.dashboard?.weekly[day] ?? [];
            if (sessions.isEmpty) {
              return Padding(
                padding: const EdgeInsets.only(right: 4),
                child: Align(
                  alignment: Alignment.topCenter,
                  child: GlassCard(
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 28),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.event_available_rounded, size: 36, color: AppTheme.accent.withValues(alpha: 0.7)),
                            const SizedBox(height: 8),
                            Text('No classes scheduled on $day.', style: TextStyle(color: AppTheme.inkMuted(context))),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              );
            }
            return ListView.builder(
              padding: const EdgeInsets.only(bottom: 120),
              itemCount: sessions.length,
              itemBuilder: (_, i) => _buildSlotCard(sessions[i]),
            );
          },
        ),
      ),
    ];
  }

  List<Widget> _buildMonthlyView() {
    if (_loadingMonth) {
      return const [
        Padding(
          padding: EdgeInsets.all(42),
          child: Center(child: CircularProgressIndicator()),
        ),
      ];
    }
    if (_monthError != null) {
      return [
        GlassCard(
          tintColor: AppTheme.redSoft,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(_monthError!, style: const TextStyle(color: AppTheme.red)),
              const SizedBox(height: 10),
              OutlinedButton(onPressed: () => _loadMonth(_calYear, _calMonth), child: const Text('Retry')),
            ],
          ),
        ),
      ];
    }
    final data = _monthData;
    if (data == null) {
      return const [SizedBox.shrink()];
    }

    const weekdays = ['S', 'M', 'T', 'W', 'T', 'F', 'S'];
    final totalCells = data.firstWeekday + data.days.length;
    final rowsCount = (totalCells / 7).ceil();
    final sched = _selectedDateSchedule;

    return [
      // Emerald Aurora Month Header + Interactive Grid
      GlassCard(
        padding: const EdgeInsets.all(14),
        borderRadius: 22,
        child: Column(
          children: [
            Row(
              children: [
                IconButton.filledTonal(
                  onPressed: () => _stepMonth(-1),
                  icon: const Icon(Icons.chevron_left_rounded),
                ),
                Expanded(
                  child: Column(
                    children: [
                      Text(
                        '${data.monthName} ${data.year}',
                        style: const TextStyle(fontSize: 17.5, fontWeight: FontWeight.w800, letterSpacing: -0.3),
                      ),
                      Text(
                        data.hasDatedTimetable ? 'Tap any date · Day-Order' : 'Tap any date to view schedule',
                        style: const TextStyle(fontSize: 11, color: AppTheme.textMuted),
                      ),
                    ],
                  ),
                ),
                IconButton.filledTonal(
                  onPressed: () => _stepMonth(1),
                  icon: const Icon(Icons.chevron_right_rounded),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: _jumpToday,
                icon: const Icon(Icons.today_rounded, size: 16),
                label: const Text('Jump to Today', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
              ),
            ),
            // Weekday Headers
            Row(
              children: weekdays
                  .map(
                    (w) => Expanded(
                      child: Center(
                        child: Text(
                          w,
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.textMuted,
                          ),
                        ),
                      ),
                    ),
                  )
                  .toList(),
            ),
            const SizedBox(height: 6),
            // 7-Column Animated Calendar Grid (smooth fade + slide between months)
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 240),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              transitionBuilder: (child, anim) => FadeTransition(
                opacity: anim,
                child: SlideTransition(
                  position: Tween<Offset>(begin: const Offset(0, 0.04), end: Offset.zero).animate(anim),
                  child: child,
                ),
              ),
              child: Column(
                key: ValueKey('cal_${data.year}_${data.month}'),
                children: [
                  for (int r = 0; r < rowsCount; r++)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Row(
                        children: List.generate(7, (c) {
                          final idx = r * 7 + c - data.firstWeekday;
                          if (idx < 0 || idx >= data.days.length) {
                            return const Expanded(child: SizedBox(height: 48));
                          }
                          final d = data.days[idx];
                          final isSelected = d.date == _selectedDateIso;
                          final isToday = d.date == data.todayIso;
                          final bg = isSelected
                              ? AppTheme.accent
                              : d.isHoliday
                                  ? AppTheme.amberSoft
                                  : d.isSpecialWorkingDay
                                      ? AppTheme.greenSoft
                                      : (d.totalClasses > 0 ? AppTheme.accentSoft : Colors.transparent);
                          final borderColor = isSelected
                              ? AppTheme.accent
                              : isToday
                                  ? AppTheme.gold
                                  : Colors.transparent;
                          return Expanded(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 2),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(12),
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  _loadDateSchedule(d.date);
                                },
                                child: AnimatedScale(
                                  duration: const Duration(milliseconds: 160),
                                  scale: isSelected ? 1.05 : 1.0,
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 180),
                                    height: 48,
                                    decoration: BoxDecoration(
                                      color: bg,
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(
                                        color: borderColor,
                                        width: isToday && !isSelected ? 1.8 : 1.0,
                                      ),
                                    ),
                                    child: Column(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        Text(
                                          '${d.day}',
                                          style: TextStyle(
                                            fontSize: 13.5,
                                            fontWeight: isSelected || isToday ? FontWeight.w800 : FontWeight.w600,
                                            color: isSelected
                                                ? Colors.white
                                                : d.isHoliday
                                                    ? AppTheme.amber
                                                    : AppTheme.inkPrimary(context),
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        if (d.isHoliday)
                                          Container(
                                            width: 5,
                                            height: 5,
                                            decoration: BoxDecoration(
                                              shape: BoxShape.circle,
                                              color: isSelected ? AppTheme.gold : AppTheme.amber,
                                            ),
                                          )
                                        else if (d.totalClasses > 0)
                                          Text(
                                            '${d.totalClasses}',
                                            style: TextStyle(
                                              fontSize: 9.5,
                                              fontWeight: FontWeight.w800,
                                              color: isSelected ? const Color(0xFFFFE0AD) : AppTheme.accent,
                                            ),
                                          )
                                        else
                                          const SizedBox(height: 11),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          );
                        }),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 4),
            Wrap(
              spacing: 12,
              runSpacing: 4,
              alignment: WrapAlignment.center,
              children: [
                _LegendDot(color: AppTheme.accent, label: 'Classes'),
                const _LegendDot(color: AppTheme.amber, label: 'Holiday'),
                const _LegendDot(color: AppTheme.green, label: 'Special Day'),
                const _LegendDot(color: AppTheme.gold, label: 'Today'),
              ],
            ),
          ],
        ),
      ),
      const SizedBox(height: 16),

      // Selected Date Schedule Output
      Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  sched != null ? '${sched.dayName} · ${sched.date}' : _selectedDateIso,
                  style: const TextStyle(fontSize: 17.5, fontWeight: FontWeight.w800),
                ),
                if (sched != null)
                  Text(
                    sched.isHoliday && !sched.isSpecialWorkingDay
                        ? 'Holiday: ${sched.holidayTitle.isNotEmpty ? sched.holidayTitle : "No classes"}'
                        : sched.isSpecialWorkingDay
                            ? 'Following ${sched.effectiveDay} timetable'
                            : 'Schedule: ${sched.effectiveDay}',
                    style: const TextStyle(fontSize: 12, color: AppTheme.textMuted),
                  ),
              ],
            ),
          ),
          if (sched != null)
            StatusBadge(
              label: '${sched.totalClasses} class${sched.totalClasses == 1 ? '' : 'es'}',
              color: AppTheme.accent,
              background: AppTheme.accentSoft,
            ),
        ],
      ),
      const SizedBox(height: 10),

      if (_loadingDate)
        const Padding(
          padding: EdgeInsets.all(24),
          child: Center(child: CircularProgressIndicator()),
        )
      else if (sched == null)
        const GlassCard(child: Text('Tap any date above to view its classes.', style: TextStyle(color: AppTheme.textSecondary)))
      else if (sched.isHoliday && !sched.isSpecialWorkingDay)
        GlassCard(
          tintColor: AppTheme.amberSoft,
          borderColor: const Color(0x33D97706),
          child: Text(
            'Holiday: ${sched.holidayTitle.isNotEmpty ? sched.holidayTitle : "No classes scheduled on this date."}',
            style: const TextStyle(fontWeight: FontWeight.w700, color: AppTheme.amber),
          ),
        )
      else if (sched.classes.isEmpty)
        GlassCard(
          child: Text(
            'No scheduled classes on ${sched.date}.',
            style: const TextStyle(color: AppTheme.textSecondary),
          ),
        )
      else
        ...sched.classes.map((c) => _buildSlotCard(c)),
    ];
  }

  Widget _buildSlotCard(ClassSession c) {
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
              onEdit: c.id > 0 ? () => _openEditor(existing: c) : null,
            ),
      child: Row(
        children: [
          SizedBox(
            width: 82,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(c.startDisplay, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: AppTheme.accent)),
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
          const Icon(Icons.chevron_right_rounded, size: 19, color: AppTheme.textMuted),
        ],
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});
  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 7, height: 7, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 4),
        Text(label, style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: AppTheme.textMuted)),
      ],
    );
  }
}
