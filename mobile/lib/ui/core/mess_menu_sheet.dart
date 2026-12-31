import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/services/api_service.dart';
import 'glass_widgets.dart';
import 'theme.dart';

const List<String> _kWeekdays = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

/// Opens a focused Mess Menu sheet showing **ONLY** the specifically selected meal
/// (**Breakfast**, **Lunch**, or **Dinner**) for the chosen day (defaults to today in IST).
Future<void> showMessMenuSheet(
  BuildContext context, {
  required ApiService api,
  required String initialMeal, // 'breakfast' | 'lunch' | 'dinner'
  String? initialDay,
}) async {
  await showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Close menu',
    barrierColor: const Color(0x66000000),
    transitionDuration: const Duration(milliseconds: 280),
    transitionBuilder: (ctx, anim, _, child) {
      final curved = CurvedAnimation(parent: anim, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic);
      return SlideTransition(
        position: Tween<Offset>(begin: const Offset(0, -1), end: Offset.zero).animate(curved),
        child: child,
      );
    },
    pageBuilder: (ctx, _, _) => Align(
      alignment: Alignment.topCenter,
      child: Material(
        color: Colors.transparent,
        child: _MessMenuModal(
          api: api,
          initialMeal: initialMeal,
          initialDay: initialDay,
        ),
      ),
    ),
  );
}

class _MessMenuModal extends StatefulWidget {
  const _MessMenuModal({
    required this.api,
    required this.initialMeal,
    this.initialDay,
  });

  final ApiService api;
  final String initialMeal;
  final String? initialDay;

  @override
  State<_MessMenuModal> createState() => _MessMenuModalState();
}

class _MessMenuModalState extends State<_MessMenuModal> {
  late String _day;
  late String _meal;
  bool _loading = true;
  String? _error;
  Map<String, dynamic>? _entry;

  @override
  void initState() {
    super.initState();
    final nowIst = DateTime.now().toUtc().add(const Duration(hours: 5, minutes: 30));
    final todayName = _kWeekdays[(nowIst.weekday - 1).clamp(0, 6)];
    _day = (widget.initialDay != null && _kWeekdays.contains(widget.initialDay))
        ? widget.initialDay!
        : todayName;
    _meal = widget.initialMeal;
    _fetch();
  }

  Future<void> _fetch() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await widget.api.fetchMessMenu(day: _day, mealType: _meal);
      final meals = (data['meals'] as List<dynamic>? ?? []);
      if (mounted) {
        setState(() {
          _entry = meals.isNotEmpty ? (meals.first as Map<String, dynamic>) : null;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _loading = false;
        });
      }
    }
  }

  IconData _mealIcon(String meal) => switch (meal) {
        'breakfast' => Icons.free_breakfast_rounded,
        'lunch' => Icons.lunch_dining_rounded,
        _ => Icons.dinner_dining_rounded,
      };

  @override
  Widget build(BuildContext context) {
    final itemsStr = _entry?['items'] as String? ?? '';
    final dishes = itemsStr.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
    final timing = _entry?['timing'] as String? ?? '';

    return Container(
      constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.78),
      decoration: BoxDecoration(
        color: AppTheme.sheetBg(context),
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(28)),
        boxShadow: const [BoxShadow(color: Color(0x3D000000), blurRadius: 28, offset: Offset(0, 12))],
      ),
      child: SafeArea(
        bottom: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(_mealIcon(_meal), color: AppTheme.accent, size: 24),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${_meal[0].toUpperCase()}${_meal.substring(1)} Menu',
                      style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800, letterSpacing: -0.4),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            const SizedBox(height: 12),

            // Specific Meal Switcher (Breakfast / Lunch / Dinner)
            SegmentedButton<String>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: 'breakfast', icon: Icon(Icons.free_breakfast_rounded, size: 16), label: Text('Breakfast')),
                ButtonSegment(value: 'lunch', icon: Icon(Icons.lunch_dining_rounded, size: 16), label: Text('Lunch')),
                ButtonSegment(value: 'dinner', icon: Icon(Icons.dinner_dining_rounded, size: 16), label: Text('Dinner')),
              ],
              selected: {_meal},
              onSelectionChanged: (s) {
                HapticFeedback.selectionClick();
                setState(() => _meal = s.first);
                _fetch();
              },
            ),
            const SizedBox(height: 12),

            // Day pills
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: _kWeekdays.map((d) {
                  final active = d == _day;
                  return Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text(d.substring(0, 3)),
                      selected: active,
                      selectedColor: AppTheme.midnight,
                      labelStyle: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: active ? Colors.white : AppTheme.inkPrimary(context),
                      ),
                      onSelected: (_) {
                        setState(() => _day = d);
                        _fetch();
                      },
                    ),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 14),

            if (_loading)
              const Padding(padding: EdgeInsets.all(28), child: Center(child: CircularProgressIndicator()))
            else if (_error != null)
              GlassCard(
                tintColor: AppTheme.redSoft,
                child: Text(_error!, style: const TextStyle(color: AppTheme.red)),
              )
            else if (_entry == null || dishes.isEmpty)
              GlassCard(
                child: Text(
                  'No $_meal menu uploaded for $_day.',
                  style: TextStyle(color: AppTheme.inkMuted(context)),
                ),
              )
            else
              ClipRRect(
                borderRadius: BorderRadius.circular(22),
                child: Container(
                  decoration: BoxDecoration(
                    gradient: AppTheme.heroGradient,
                    borderRadius: BorderRadius.circular(22),
                  ),
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: Image.asset(
                          'assets/images/mess_menu_banner.webp',
                          fit: BoxFit.cover,
                          alignment: Alignment.centerRight,
                          errorBuilder: (_, _, _) => const SizedBox.shrink(),
                        ),
                      ),
                      Positioned.fill(
                        child: const DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.centerLeft,
                              end: Alignment.centerRight,
                              colors: [
                                Color(0xF00B132B),
                                Color(0xC80F1B33),
                                Color(0x330F1B33),
                              ],
                            ),
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.all(18),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                StatusBadge(
                                  label: '$_day · ${_meal.toUpperCase()}',
                                  color: Colors.white,
                                  background: const Color(0x33FFFFFF),
                                ),
                                if (timing.isNotEmpty)
                                  StatusBadge(
                                    label: timing,
                                    color: const Color(0xFFFDE68A),
                                    background: const Color(0x33F5B942),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 14),
                            ...dishes.map(
                              (dish) => Padding(
                                padding: const EdgeInsets.symmetric(vertical: 5),
                                child: Row(
                                  children: [
                                    const Icon(Icons.circle, size: 7, color: Color(0xFFFDE68A)),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Text(
                                        dish,
                                        style: const TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w700,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
        ),
      ),
    );
  }
}
