import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/models/timetable_models.dart';
import 'glass_widgets.dart';
import 'theme.dart';

class _VenueEntry {
  const _VenueEntry({required this.label, required this.room, required this.faculty, required this.hint});
  final String label;
  final String room;
  final String faculty;
  final String hint;
}

String _inferBuildingHint(String room) {
  final r = room.trim().toUpperCase();
  if (r.isEmpty || r == 'AS ASSIGNED') return 'Check department notice board';
  if (r.contains('AUDITORIUM')) return 'Main Campus · Auditorium Hall';
  if (r.contains('COMPUTER LAB') || r.contains('IT LAB')) return 'Computing / Lab Wing';
  if (r.contains('LAB')) return 'Laboratory Block';
  if (r.contains('SEMINAR') || r.contains('HALL')) return 'Seminar / Lecture Hall';
  final m = RegExp(r'^([A-Z]{2,3})[\s\-]?(\d)(\d{2})').firstMatch(r);
  if (m != null) {
    final block = m.group(1)!;
    final floor = int.tryParse(m.group(2)!);
    final floorLabel = floor == 0
        ? 'Ground Floor'
        : floor == 1
            ? '1st Floor'
            : floor == 2
                ? '2nd Floor'
                : floor == 3
                    ? '3rd Floor'
                    : '${floor}th Floor';
    return '$block Block · $floorLabel';
  }
  return 'Classroom Venue';
}

String _calcDuration(String startHHMM, String endHHMM) {
  final s = startHHMM.split(':');
  final e = endHHMM.split(':');
  if (s.length != 2 || e.length != 2) return '';
  final sm = (int.tryParse(s[0]) ?? 0) * 60 + (int.tryParse(s[1]) ?? 0);
  final em = (int.tryParse(e[0]) ?? 0) * 60 + (int.tryParse(e[1]) ?? 0);
  final diff = em - sm;
  if (diff <= 0) return '';
  final h = diff ~/ 60;
  final m = diff % 60;
  if (h == 0) return '$m min';
  if (m == 0) return '${h}h';
  return '${h}h ${m}m';
}

List<_VenueEntry> _parseVenueSections(ClassSession cls) {
  final rooms = cls.classroom
      .split(',')
      .map((e) => e.trim())
      .where((e) => e.isNotEmpty)
      .toList();
  final faculties = cls.faculty
      .split(',')
      .map((e) => e.trim())
      .where((e) => e.isNotEmpty)
      .toList();

  final count = math.max(rooms.length, faculties.length);
  if (count == 0) {
    return const [
      _VenueEntry(
        label: 'Assigned Venue',
        room: 'As assigned',
        faculty: 'Not listed',
        hint: 'Check department notice board or LMS',
      ),
    ];
  }

  return List.generate(count, (i) {
    final room = i < rooms.length ? rooms[i] : (rooms.isNotEmpty ? rooms.last : 'As assigned');
    final fac = i < faculties.length ? faculties[i] : 'Not listed';
    return _VenueEntry(
      label: count > 1 ? 'Batch / Section ${i + 1}' : 'Primary Venue',
      room: room,
      faculty: fac,
      hint: _inferBuildingHint(room),
    );
  });
}

/// Opens a rich, elaborate modal bottom sheet showing full venue, room/building,
/// faculty, timing, duration, and copy/edit actions for a tapped class slot.
Future<void> showVenueDetailSheet(
  BuildContext context,
  ClassSession cls, {
  VoidCallback? onEdit,
}) async {
  final entries = _parseVenueSections(cls);
  final duration = _calcDuration(cls.startTime, cls.endTime);
  final isLab = cls.classType.toLowerCase() == 'lab';

  final copyText = [
    '${cls.subject}${cls.subjectCode.isNotEmpty ? ' (${cls.subjectCode})' : ''}',
    'Day: ${cls.day}',
    'Time: ${cls.startDisplay} – ${cls.endDisplay}${duration.isNotEmpty ? ' ($duration)' : ''}',
    for (final e in entries) '${e.label}: ${e.room} | Faculty: ${e.faculty}',
  ].join('\n');

  await Navigator.of(context).push<void>(
    PageRouteBuilder<void>(
      transitionDuration: const Duration(milliseconds: 280),
      reverseTransitionDuration: const Duration(milliseconds: 240),
      transitionsBuilder: (ctx, anim, _, child) {
        final curved = CurvedAnimation(parent: anim, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic);
        return SlideTransition(
          position: Tween<Offset>(begin: const Offset(1, 0), end: Offset.zero).animate(curved),
          child: child,
        );
      },
      pageBuilder: (ctx, _, _) => Scaffold(
        backgroundColor: AppTheme.sheetBg(ctx),
        appBar: AppBar(
          title: const Text('Class & Venue'),
          leading: IconButton(
            tooltip: 'Back',
            icon: const Icon(Icons.arrow_back_rounded),
            onPressed: () => Navigator.pop(ctx),
          ),
        ),
        body: LiquidBackground(
          child: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [

            // Premium Dark Hero Header
            GlassCard(
              gradient: AppTheme.heroGradient,
              padding: const EdgeInsets.all(20),
              borderRadius: 22,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      StatusBadge(
                        label: cls.classType.toUpperCase(),
                        color: Colors.white,
                        background: const Color(0x2AFFFFFF),
                        icon: isLab ? Icons.science_outlined : Icons.menu_book_rounded,
                      ),
                      if (cls.subjectCode.isNotEmpty)
                        StatusBadge(
                          label: cls.subjectCode,
                          color: const Color(0xFFFDE68A),
                          background: const Color(0x26F5B942),
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Text(
                    cls.subject,
                    style: const TextStyle(
                      fontSize: 21,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.4,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 10,
                    runSpacing: 6,
                    children: [
                      _PillInfo(Icons.calendar_today_rounded, cls.day),
                      _PillInfo(Icons.schedule_rounded, '${cls.startDisplay} – ${cls.endDisplay}'),
                      if (duration.isNotEmpty) _PillInfo(Icons.timelapse_rounded, duration),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),

            // Elaborate Venue & Section Breakdown
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Venue & Faculty Details',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppTheme.textPrimary),
                ),
                Text(
                  entries.length > 1 ? '${entries.length} batches' : '1 venue',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppTheme.textMuted),
                ),
              ],
            ),
            const SizedBox(height: 10),
            ...entries.map(
              (entry) => GlassCard(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(15),
                borderRadius: 18,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          entry.label.toUpperCase(),
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.7,
                            color: AppTheme.accent,
                          ),
                        ),
                        Text(
                          entry.hint,
                          style: const TextStyle(fontSize: 11.2, color: AppTheme.textMuted, fontWeight: FontWeight.w500),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            color: AppTheme.accentSoft,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(Icons.location_on_rounded, color: AppTheme.accent, size: 20),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                entry.room,
                                style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800, color: AppTheme.textPrimary),
                              ),
                              const SizedBox(height: 2),
                              Row(
                                children: [
                                  const Icon(Icons.person_outline_rounded, size: 14, color: AppTheme.textMuted),
                                  const SizedBox(width: 4),
                                  Expanded(
                                    child: Text(
                                      entry.faculty,
                                      style: const TextStyle(fontSize: 13, color: AppTheme.textSecondary, fontWeight: FontWeight.w500),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),

            if (cls.note.isNotEmpty) ...[
              GlassCard(
                padding: const EdgeInsets.all(13),
                borderRadius: 14,
                tintColor: AppTheme.amberSoft,
                borderColor: const Color(0x33D97706),
                child: Text(
                  'Note: ${cls.note}',
                  style: const TextStyle(fontSize: 12.5, color: AppTheme.amber, fontWeight: FontWeight.w600),
                ),
              ),
              const SizedBox(height: 12),
            ],

            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: copyText));
                      Navigator.pop(ctx);
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Venue details copied to clipboard.')),
                      );
                    },
                    icon: const Icon(Icons.copy_rounded, size: 17),
                    label: const Text('Copy Details'),
                  ),
                ),
                if (onEdit != null) ...[
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () {
                        Navigator.pop(ctx);
                        onEdit();
                      },
                      icon: const Icon(Icons.edit_outlined, size: 17),
                      label: const Text('Edit Slot'),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _PillInfo extends StatelessWidget {
  const _PillInfo(this.icon, this.text);
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: const Color(0x1FFFFFFF),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13.5, color: const Color(0xEEFFFFFF)),
          const SizedBox(width: 5),
          Text(
            text,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.white),
          ),
        ],
      ),
    );
  }
}

/// Opens a premium flippable 3D Virtual Student Timetable Pass Card.
/// Tap the card to smoothly flip between the metallic front pass and today's full schedule back.
Future<void> showVirtualCardSheet(
  BuildContext context, {
  required UserProfile user,
  required DashboardData? dashboard,
  required int scheduledAlarmCount,
}) async {
  await showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Close card',
    barrierColor: const Color(0x88000000),
    transitionDuration: const Duration(milliseconds: 300),
    transitionBuilder: (ctx, anim, _, child) {
      final curved = CurvedAnimation(parent: anim, curve: Curves.easeOutBack, reverseCurve: Curves.easeInCubic);
      return BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 10 * anim.value, sigmaY: 10 * anim.value),
        child: FadeTransition(
          opacity: anim,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.84, end: 1.0).animate(curved),
            child: child,
          ),
        ),
      );
    },
    pageBuilder: (ctx, _, _) => Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
        child: Material(
          color: Colors.transparent,
          child: _VirtualCardModal(
            user: user,
            dashboard: dashboard,
            scheduledAlarmCount: scheduledAlarmCount,
          ),
        ),
      ),
    ),
  );
}

class _VirtualCardModal extends StatefulWidget {
  const _VirtualCardModal({
    required this.user,
    required this.dashboard,
    required this.scheduledAlarmCount,
  });

  final UserProfile user;
  final DashboardData? dashboard;
  final int scheduledAlarmCount;

  @override
  State<_VirtualCardModal> createState() => _VirtualCardModalState();
}

class _VirtualCardModalState extends State<_VirtualCardModal> {
  bool _showBack = false;

  @override
  Widget build(BuildContext context) {
    final dash = widget.dashboard;
    final todayClasses = dash?.today.classes ?? [];

    return Container(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
      decoration: BoxDecoration(
        color: AppTheme.sheetBg(context),
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: const Color(0x33FFFFFF)),
        boxShadow: const [BoxShadow(color: Color(0x55000000), blurRadius: 34, offset: Offset(0, 16))],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'GVN Virtual Card',
                  style: TextStyle(fontSize: 18.5, fontWeight: FontWeight.w800, letterSpacing: -0.4),
                ),
              ),
              StatusBadge(
                label: _showBack ? 'SCHEDULE' : 'TAP TO FLIP',
                color: AppTheme.accent,
                background: AppTheme.accentSoft,
                icon: Icons.flip_rounded,
              ),
              const SizedBox(width: 4),
              IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: 'Close',
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close_rounded, size: 20),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // 3D Flip Animation
          GestureDetector(
            onTap: () {
              HapticFeedback.lightImpact();
              setState(() => _showBack = !_showBack);
            },
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: _showBack ? math.pi : 0),
              duration: const Duration(milliseconds: 520),
              curve: Curves.easeOutBack,
              builder: (context, angle, _) {
                final isBackVisible = angle > math.pi / 2;
                return Transform(
                  alignment: Alignment.center,
                  transform: Matrix4.identity()
                    ..setEntry(3, 2, 0.0014)
                    ..rotateY(angle),
                  child: isBackVisible
                      ? Transform(
                          alignment: Alignment.center,
                          transform: Matrix4.identity()..rotateY(math.pi),
                          child: _buildBackCard(todayClasses),
                        )
                      : _buildFrontCard(),
                );
              },
            ),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () {
                    final summary = [
                      'Smart Timetable Pass — ${widget.user.name}',
                      'Day: ${dash?.today.dayName ?? ''} (${dash?.today.date ?? ''})',
                      if (todayClasses.isEmpty) 'No scheduled classes today.' else
                        ...todayClasses.map((c) => '• ${c.startDisplay}–${c.endDisplay}: ${c.subject} (${c.classroom.isNotEmpty ? c.classroom : "As assigned"})'),
                    ].join('\n');
                    Clipboard.setData(ClipboardData(text: summary));
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Today’s schedule pass copied!')),
                    );
                  },
                  icon: const Icon(Icons.share_outlined, size: 18),
                  label: const Text('Copy Pass'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton.icon(
                  onPressed: () => setState(() => _showBack = !_showBack),
                  icon: const Icon(Icons.flip_camera_android_rounded, size: 18),
                  label: Text(_showBack ? 'Show Front' : 'View Classes'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildFrontCard() {
    final dash = widget.dashboard;
    final next = dash?.nextClass;
    final initial = widget.user.name.isNotEmpty ? widget.user.name[0].toUpperCase() : 'S';

    return AspectRatio(
      aspectRatio: 1.586, // Real credit/ID card ratio (ISO/IEC 7810 ID-1)
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          gradient: AppTheme.cardGradientDark,
          border: Border.all(color: const Color(0x4D99F6E4), width: 1.2),
          boxShadow: const [
            BoxShadow(color: Color(0x40052320), blurRadius: 30, offset: Offset(0, 15)),
          ],
        ),
        child: Stack(
          children: [
            // Subtle metallic emerald-gold aurora glow
            Positioned(
              top: -45,
              right: -35,
              child: Container(
                width: 190,
                height: 190,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      const Color(0xFF2DD4BF).withValues(alpha: 0.36),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
            Positioned(
              bottom: -55,
              left: -30,
              child: Container(
                width: 160,
                height: 160,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      AppTheme.gold.withValues(alpha: 0.22),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  // Top row
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 30,
                            height: 30,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(9),
                              color: const Color(0x28FFFFFF),
                              border: Border.all(color: const Color(0x40FFFFFF)),
                            ),
                            child: const Icon(Icons.calendar_today_rounded, color: Colors.white, size: 15),
                          ),
                          const SizedBox(width: 8),
                          const Text(
                            'GVN · TIMETABLE PASS',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 1.4,
                              color: Color(0xFFE6FFFA),
                            ),
                          ),
                        ],
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                        decoration: BoxDecoration(
                          color: widget.user.servicePaused
                              ? const Color(0x33EF4444)
                              : const Color(0x2E10B981),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: widget.user.servicePaused
                                ? const Color(0x88EF4444)
                                : const Color(0x8810B981),
                          ),
                        ),
                        child: Text(
                          widget.user.servicePaused ? 'PAUSED' : 'ACTIVE',
                          style: TextStyle(
                            fontSize: 9.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.8,
                            color: widget.user.servicePaused
                                ? const Color(0xFFFCA5A5)
                                : const Color(0xFF6EE7B7),
                          ),
                        ),
                      ),
                    ],
                  ),

                  // Middle: Next class highlight
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        next != null ? 'UP NEXT · ${next.startDisplay}' : 'TODAY · ${dash?.today.dayName.toUpperCase() ?? "IST"}',
                        style: const TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.1,
                          color: Color(0xFF5EEAD4),
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        next != null ? next.subject : '${dash?.totalClassesToday ?? 0} Classes Scheduled',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.4,
                          color: Colors.white,
                        ),
                      ),
                      if (next != null)
                        Text(
                          next.classroom.isNotEmpty ? next.classroom : 'Venue: As assigned',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12, color: Color(0xCCFFFFFF)),
                        ),
                    ],
                  ),

                  // Bottom: Student holder row
                  Row(
                    children: [
                      Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: const Color(0x28FFFFFF),
                          border: Border.all(color: const Color(0x55FFFFFF)),
                        ),
                        child: Center(
                          child: Text(
                            initial,
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 15),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.user.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13.5),
                            ),
                            Text(
                              widget.user.email,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: Color(0xAAFFFFFF), fontSize: 10.5),
                            ),
                          ],
                        ),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            'v${dash?.timetableVersion ?? 0} · IST',
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 11.5),
                          ),
                          Text(
                            '${widget.scheduledAlarmCount} alarms',
                            style: const TextStyle(color: Color(0xAAFFFFFF), fontSize: 10),
                          ),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBackCard(List<ClassSession> todayClasses) {
    return AspectRatio(
      aspectRatio: 1.586,
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          gradient: const LinearGradient(
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
            colors: [Color(0xFF041C1A), Color(0xFF0A4B46)],
          ),
          border: Border.all(color: const Color(0x4D99F6E4), width: 1.2),
          boxShadow: const [
            BoxShadow(color: Color(0x40052320), blurRadius: 30, offset: Offset(0, 15)),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'TODAY · ${widget.dashboard?.today.dayName.toUpperCase() ?? "SCHEDULE"}',
                  style: const TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.2,
                    color: Color(0xFF5EEAD4),
                  ),
                ),
                Text(
                  '${todayClasses.length} classes',
                  style: const TextStyle(fontSize: 11, color: Color(0xCCFFFFFF), fontWeight: FontWeight.w600),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Expanded(
              child: todayClasses.isEmpty
                  ? const Center(
                      child: Text(
                        'No classes scheduled today.',
                        style: TextStyle(color: Color(0xCCFFFFFF), fontSize: 13),
                      ),
                    )
                  : ListView.separated(
                      physics: const BouncingScrollPhysics(),
                      itemCount: todayClasses.length,
                      separatorBuilder: (_, _) => const Divider(color: Color(0x1EFFFFFF), height: 10),
                      itemBuilder: (_, i) {
                        final c = todayClasses[i];
                        return Row(
                          children: [
                            SizedBox(
                              width: 68,
                              child: Text(
                                c.startDisplay,
                                style: const TextStyle(
                                  color: Color(0xFF5EEAD4),
                                  fontWeight: FontWeight.w700,
                                  fontSize: 11.2,
                                ),
                              ),
                            ),
                            Expanded(
                              child: Text(
                                c.subject,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 12.2),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              flex: 0,
                              child: Text(
                                c.classroom.isNotEmpty ? c.classroom.split(',').first.trim() : '—',
                                style: const TextStyle(color: Color(0xAAFFFFFF), fontSize: 10.8),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
