import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../../data/models/timetable_models.dart';
import '../../../data/services/api_service.dart';
import '../../core/app_feedback.dart';
import '../../core/glass_widgets.dart';
import '../../core/theme.dart';

class UploadScreen extends StatefulWidget {
  const UploadScreen({
    super.key,
    required this.api,
    required this.onSaved,
  });

  final ApiService api;
  final Future<void> Function() onSaved;

  @override
  State<UploadScreen> createState() => _UploadScreenState();
}

class _UploadScreenState extends State<UploadScreen> with SingleTickerProviderStateMixin {
  bool _extracting = false;
  bool _saving = false;
  bool _showSuccess = false;
  int _stageIdx = 0;
  ExtractionDraft? _draft;
  List<ClassSession> _editable = [];
  String? _error;
  File? _lastFile;

  static const _stages = [
    'Uploading & verifying file…',
    'Reading PDF / Excel cells & layout…',
    'Detecting subjects, days & timings…',
    'Checking duplicates & time conflicts…',
  ];

  Future<void> _pickAndExtract({File? retryFile}) async {
    File? file = retryFile;
    if (file == null) {
      final files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf', 'xlsx', 'csv'],
      );
      if (files.isEmpty || files.first.path == null) return;
      file = File(files.first.path!);
    }

    AppFeedback.tap();
    setState(() {
      _lastFile = file;
      _error = null;
      _showSuccess = false;
      _extracting = true;
      _stageIdx = 0;
    });

    // Advance subtle processing stage hint cleanly while extracting
    Future<void> advanceStages() async {
      for (int i = 1; i < _stages.length; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 850));
        if (!mounted || !_extracting) return;
        setState(() => _stageIdx = i);
      }
    }

    advanceStages();

    try {
      final draft = await widget.api.uploadPdfForExtraction(file);
      if (!mounted) return;
      setState(() {
        _draft = draft;
        _editable = List<ClassSession>.from(draft.classes);
      });
      AppFeedback.tap(sound: false);
    } catch (e) {
      if (!mounted) return;
      AppFeedback.error();
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _extracting = false);
    }
  }

  /// Detects duplicate entries and overlapping class timings on the same day.
  ({Set<int> duplicates, Set<int> conflicts, List<String> messages}) _analyzeDraft() {
    final dupes = <int>{};
    final conflicts = <int>{};
    final msgs = <String>[];
    final seenKey = <String, int>{};

    int toMin(String hhmm) {
      final p = hhmm.split(':');
      if (p.length != 2) return -1;
      return (int.tryParse(p[0]) ?? 0) * 60 + (int.tryParse(p[1]) ?? 0);
    }

    for (int i = 0; i < _editable.length; i++) {
      final c = _editable[i];
      if (c.isFree || c.classType == 'break') continue;
      final key = '${c.day.toLowerCase()}|${c.startTime}|${c.endTime}|${c.subject.trim().toLowerCase()}';
      if (seenKey.containsKey(key)) {
        dupes.add(i);
        dupes.add(seenKey[key]!);
      } else {
        seenKey[key] = i;
      }

      final s1 = toMin(c.startTime);
      final e1 = toMin(c.endTime);
      if (s1 < 0 || e1 <= s1) {
        conflicts.add(i);
        continue;
      }
      for (int j = i + 1; j < _editable.length; j++) {
        final other = _editable[j];
        if (other.isFree || other.classType == 'break' || other.day != c.day) continue;
        final s2 = toMin(other.startTime);
        final e2 = toMin(other.endTime);
        if (s2 >= 0 && e2 > s2 && s1 < e2 && s2 < e1) {
          conflicts.add(i);
          conflicts.add(j);
        }
      }
    }

    if (dupes.isNotEmpty) {
      msgs.add('${dupes.length} duplicate slot(s) highlighted — tap to review or remove.');
    }
    if (conflicts.isNotEmpty) {
      msgs.add('${conflicts.length} overlapping or invalid timing(s) detected.');
    }
    return (duplicates: dupes, conflicts: conflicts, messages: msgs);
  }

  Future<void> _editSlot(int idx) async {
    final existing = _editable[idx];
    final subjCtrl = TextEditingController(text: existing.subject);
    final roomCtrl = TextEditingController(text: existing.classroom);
    final facCtrl = TextEditingController(text: existing.faculty);
    var day = kCollegeDays.contains(existing.day) ? existing.day : 'Monday';
    var start = existing.startTime;
    var end = existing.endTime;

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

    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.sheetBg(context),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Padding(
          padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(ctx).viewInsets.bottom + 24),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('Edit Extracted Class', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: day,
                  decoration: const InputDecoration(labelText: 'Day'),
                  items: kCollegeDays.map((d) => DropdownMenuItem(value: d, child: Text(d))).toList(),
                  onChanged: (v) => setModalState(() => day = v ?? day),
                ),
                const SizedBox(height: 10),
                TextField(controller: subjCtrl, decoration: const InputDecoration(labelText: 'Subject')),
                const SizedBox(height: 10),
                TextField(controller: roomCtrl, decoration: const InputDecoration(labelText: 'Classroom')),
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
                    const SizedBox(width: 8),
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
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: const Text('Apply Changes'),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    if (saved == true && mounted) {
      setState(() {
        _editable[idx] = ClassSession(
          id: existing.id,
          day: day,
          subject: subjCtrl.text.trim().isNotEmpty ? subjCtrl.text.trim() : existing.subject,
          subjectCode: existing.subjectCode,
          startTime: start,
          endTime: end,
          startDisplay: formatTime12h(start),
          endDisplay: formatTime12h(end),
          classroom: roomCtrl.text.trim(),
          faculty: facCtrl.text.trim(),
          classType: existing.classType,
          isFree: existing.isFree,
          needsReview: false,
        );
      });
    }
  }

  Future<void> _confirmAndSave() async {
    if (_draft == null || _editable.isEmpty) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.api.confirmUpload(
        draftToken: _draft!.draftToken,
        classes: _editable,
        replaceExisting: true,
        notes: 'Uploaded from Android app',
      );
      AppFeedback.success();
      if (mounted) {
        setState(() {
          _draft = null;
          _editable = [];
          _showSuccess = true;
        });
      }
      // Show smooth animated success tick before returning to Home Speed Dial
      await Future<void>.delayed(const Duration(milliseconds: 900));
      await widget.onSaved();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Timetable saved & exact Android alarms rescheduled!')),
        );
      }
    } catch (e) {
      AppFeedback.error();
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final analysis = _draft != null ? _analyzeDraft() : null;
    final animDur = AppFeedback.duration(context, 320);

    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 124),
      children: [
        const Text(
          'Upload',
          style: TextStyle(fontSize: 25, fontWeight: FontWeight.w800, letterSpacing: -0.5),
        ),
        const SizedBox(height: 4),
        Text(
          'PDF · Excel (.xlsx) · CSV · Smart Duplicate & Conflict Check',
          style: TextStyle(fontSize: 12.8, color: AppTheme.inkMuted(context)),
        ),
        const SizedBox(height: 16),

        // Animated Upload / Processing / Success card
        AnimatedSwitcher(
          duration: animDur,
          switchInCurve: Curves.easeOutBack,
          switchOutCurve: Curves.easeInCubic,
          child: _showSuccess
              ? GlassCard(
                  key: const ValueKey('upload_ok'),
                  tintColor: AppTheme.greenSoft,
                  borderColor: AppTheme.green.withValues(alpha: 0.4),
                  padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 34),
                  child: const Column(
                    children: [
                      Icon(Icons.check_circle_rounded, color: AppTheme.green, size: 68),
                      SizedBox(height: 12),
                      Text(
                        'Timetable Ready!',
                        style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: AppTheme.green),
                      ),
                      SizedBox(height: 4),
                      Text(
                        'Quick actions moved to your "+" floating button.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 12.8),
                      ),
                    ],
                  ),
                )
              : GlassCard(
                  key: const ValueKey('upload_drop'),
                  padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 26),
                  onTap: _extracting ? null : () => _pickAndExtract(),
                  child: Column(
                    children: [
                      Stack(
                        alignment: Alignment.center,
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(24),
                            child: Opacity(
                              opacity: _extracting ? 0.35 : 1.0,
                              child: Image.asset(
                                'assets/images/upload_drop.webp',
                                width: 126,
                                height: 126,
                                fit: BoxFit.cover,
                                errorBuilder: (_, _, _) => Container(
                                  width: 58,
                                  height: 58,
                                  decoration: BoxDecoration(
                                    color: AppTheme.accentSoft,
                                    borderRadius: BorderRadius.circular(18),
                                  ),
                                  child: Icon(Icons.picture_as_pdf_rounded, color: AppTheme.accent, size: 30),
                                ),
                              ),
                            ),
                          ),
                          if (_extracting)
                            const SizedBox(
                              width: 40,
                              height: 40,
                              child: CircularProgressIndicator(strokeWidth: 3.2),
                            ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Text(
                        _extracting ? _stages[_stageIdx] : 'Choose Timetable File',
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700),
                      ),
                      if (_extracting) ...[
                        const SizedBox(height: 10),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(99),
                          child: LinearProgressIndicator(
                            value: (_stageIdx + 1) / _stages.length,
                            minHeight: 6,
                            backgroundColor: AppTheme.accentSoft,
                            valueColor: AlwaysStoppedAnimation<Color>(AppTheme.accent),
                          ),
                        ),
                      ] else ...[
                        const SizedBox(height: 4),
                        Text(
                          'PDF, Excel, CSV & OCR · Tap to browse',
                          style: TextStyle(fontSize: 12.2, color: AppTheme.inkMuted(context)),
                        ),
                      ],
                    ],
                  ),
                ),
        ),

        if (_error != null) ...[
          const SizedBox(height: 12),
          GlassCard(
            tintColor: AppTheme.redSoft,
            borderColor: AppTheme.red.withValues(alpha: 0.3),
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_error!, style: const TextStyle(color: AppTheme.red, fontSize: 13)),
                if (_lastFile != null) ...[
                  const SizedBox(height: 10),
                  Align(
                    alignment: Alignment.centerRight,
                    child: OutlinedButton.icon(
                      onPressed: _extracting ? null : () => _pickAndExtract(retryFile: _lastFile),
                      style: OutlinedButton.styleFrom(foregroundColor: AppTheme.red),
                      icon: const Icon(Icons.refresh_rounded, size: 16),
                      label: const Text('Retry'),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],

        if (_draft != null) ...[
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Verify ${_editable.length} slot(s) · Tap to edit',
                  style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700),
                ),
              ),
              StatusBadge(label: _draft!.layoutDetected, color: AppTheme.accent, background: AppTheme.accentSoft),
            ],
          ),
          if (_draft!.warnings.isNotEmpty || (analysis?.messages.isNotEmpty ?? false)) ...[
            const SizedBox(height: 8),
            GlassCard(
              tintColor: AppTheme.amberSoft,
              padding: const EdgeInsets.all(12),
              borderRadius: 14,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ..._draft!.warnings.map((w) => Text('• $w', style: const TextStyle(fontSize: 12.2, color: AppTheme.amber))),
                  ...(analysis?.messages ?? const []).map(
                    (w) => Text('• $w', style: const TextStyle(fontSize: 12.2, fontWeight: FontWeight.w700, color: AppTheme.amber)),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),
          ..._editable.asMap().entries.map((entry) {
            final idx = entry.key;
            final cls = entry.value;
            final isDupe = analysis!.duplicates.contains(idx);
            final isConflict = analysis.conflicts.contains(idx);
            final warn = cls.needsReview || isDupe || isConflict;
            return GlassCard(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              borderRadius: 16,
              tintColor: warn ? AppTheme.amberSoft : null,
              borderColor: isConflict ? AppTheme.red.withValues(alpha: 0.45) : (isDupe ? AppTheme.amber : null),
              onTap: () => _editSlot(idx),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              '${cls.day.length >= 3 ? cls.day.substring(0, 3) : cls.day} · ${cls.startTime}–${cls.endTime}',
                              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppTheme.accent),
                            ),
                            if (isDupe) ...[
                              const SizedBox(width: 6),
                              const StatusBadge(label: 'DUPLICATE', color: AppTheme.amber, background: Color(0x22D97706)),
                            ] else if (isConflict) ...[
                              const SizedBox(width: 6),
                              const StatusBadge(label: 'CONFLICT', color: AppTheme.red, background: Color(0x22DC2626)),
                            ],
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(cls.subject, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700)),
                        if (cls.classroom.isNotEmpty || cls.faculty.isNotEmpty)
                          Text(
                            '${cls.classroom}${cls.faculty.isNotEmpty ? " · ${cls.faculty}" : ""}',
                            style: TextStyle(fontSize: 12, color: AppTheme.inkMuted(context)),
                          ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Remove row',
                    icon: const Icon(Icons.close_rounded, size: 18),
                    onPressed: () => setState(() => _editable.removeAt(idx)),
                  ),
                ],
              ),
            );
          }),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => setState(() {
                    _draft = null;
                    _editable = [];
                  }),
                  child: const Text('Discard'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                  onPressed: _saving ? null : _confirmAndSave,
                  child: _saving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : const Text('Confirm & Save'),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}
