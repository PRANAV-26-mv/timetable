import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../../data/models/timetable_models.dart';
import '../../../data/services/api_service.dart';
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

class _UploadScreenState extends State<UploadScreen> {
  bool _extracting = false;
  bool _saving = false;
  ExtractionDraft? _draft;
  List<ClassSession> _editable = [];
  String? _error;

  Future<void> _pickAndExtract() async {
    setState(() => _error = null);
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf', 'xlsx', 'csv'],
    );
    if (files.isEmpty || files.first.path == null) {
      return;
    }

    setState(() => _extracting = true);
    try {
      final file = File(files.first.path!);
      final draft = await widget.api.uploadPdfForExtraction(file);
      setState(() {
        _draft = draft;
        _editable = List<ClassSession>.from(draft.classes);
      });
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _extracting = false);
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
      setState(() {
        _draft = null;
        _editable = [];
      });
      await widget.onSaved();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Timetable saved & exact Android alarms rescheduled!')),
        );
      }
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 110),
      children: [
        const Text(
          'Upload',
          style: TextStyle(fontSize: 25, fontWeight: FontWeight.w800, letterSpacing: -0.5),
        ),
        const SizedBox(height: 4),
        const Text(
          'PDF · Excel (.xlsx) · CSV',
          style: TextStyle(fontSize: 13, color: AppTheme.textSecondary),
        ),
        const SizedBox(height: 16),
        GlassCard(
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 26),
          onTap: _extracting ? null : _pickAndExtract,
          child: Column(
            children: [
              Stack(
                alignment: Alignment.center,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(24),
                    child: Opacity(
                      opacity: _extracting ? 0.45 : 1.0,
                      child: Image.asset(
                        'assets/images/upload_drop.webp',
                        width: 132,
                        height: 132,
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
                      width: 34,
                      height: 34,
                      child: CircularProgressIndicator(strokeWidth: 3),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                _extracting ? 'Extracting…' : 'Choose Timetable File',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              const Text(
                'PDF, Excel, CSV & OCR',
                style: TextStyle(fontSize: 12.2, color: AppTheme.textMuted),
              ),
            ],
          ),
        ),
        if (_error != null) ...[
          const SizedBox(height: 12),
          GlassCard(
            tintColor: AppTheme.redSoft,
            padding: const EdgeInsets.all(14),
            child: Text(_error!, style: const TextStyle(color: AppTheme.red, fontSize: 13)),
          ),
        ],
        if (_draft != null) ...[
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Verify ${_editable.length} extracted slot(s)',
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                ),
              ),
              StatusBadge(label: _draft!.layoutDetected, color: AppTheme.accent, background: AppTheme.accentSoft),
            ],
          ),
          if (_draft!.warnings.isNotEmpty) ...[
            const SizedBox(height: 8),
            GlassCard(
              tintColor: AppTheme.amberSoft,
              padding: const EdgeInsets.all(12),
              borderRadius: 14,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: _draft!.warnings
                    .map((w) => Text('• $w', style: const TextStyle(fontSize: 12.5, color: AppTheme.amber)))
                    .toList(),
              ),
            ),
          ],
          const SizedBox(height: 12),
          ..._editable.asMap().entries.map((entry) {
            final idx = entry.key;
            final cls = entry.value;
            return GlassCard(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              borderRadius: 16,
              tintColor: cls.needsReview ? AppTheme.amberSoft : AppTheme.surface,
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${cls.day.substring(0, 3)} · ${cls.startTime}–${cls.endTime}',
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppTheme.accent),
                        ),
                        Text(cls.subject, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700)),
                        if (cls.classroom.isNotEmpty || cls.faculty.isNotEmpty)
                          Text(
                            '${cls.classroom}${cls.faculty.isNotEmpty ? " · ${cls.faculty}" : ""}',
                            style: const TextStyle(fontSize: 12, color: AppTheme.textMuted),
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
