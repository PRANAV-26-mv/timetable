import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../data/services/api_service.dart';
import 'app_feedback.dart';
import 'glass_widgets.dart';
import 'loading_skeleton.dart';
import 'theme.dart';

/// Displays previously uploaded timetable versions with Restore/Switch & Delete.
Future<void> showSavedTimetablesSheet(
  BuildContext context, {
  required ApiService api,
  required Future<void> Function() onChanged,
}) async {
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppTheme.sheetBg(context),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
    ),
    builder: (ctx) => _SavedTimetablesSheet(api: api, onChanged: onChanged),
  );
}

class _SavedTimetablesSheet extends StatefulWidget {
  const _SavedTimetablesSheet({required this.api, required this.onChanged});
  final ApiService api;
  final Future<void> Function() onChanged;

  @override
  State<_SavedTimetablesSheet> createState() => _SavedTimetablesSheetState();
}

class _SavedTimetablesSheetState extends State<_SavedTimetablesSheet> {
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _versions = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await widget.api.fetchTimetableVersions();
      if (mounted) setState(() => _versions = list);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _activate(int id) async {
    AppFeedback.tap();
    try {
      await widget.api.activateTimetableVersion(id);
      await widget.onChanged();
      await _load();
      AppFeedback.success();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Timetable restored & alarms rescheduled!')),
        );
      }
    } catch (e) {
      AppFeedback.error();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }

  Future<void> _delete(int id, String name) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Timetable?'),
        content: Text('Remove "$name" permanently from upload history?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: AppTheme.red),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirm != true) return;
    try {
      await widget.api.deleteTimetableVersion(id);
      await widget.onChanged();
      await _load();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Saved timetable removed.')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }

  String _fmtDate(String? iso) {
    if (iso == null || iso.isEmpty) return '';
    try {
      final dt = DateTime.parse(iso).toUtc().add(const Duration(hours: 5, minutes: 30));
      return DateFormat('dd MMM yyyy · h:mm a').format(dt);
    } catch (_) {
      return iso;
    }
  }

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.62,
      maxChildSize: 0.88,
      minChildSize: 0.4,
      builder: (ctx, scrollCtrl) => ListView(
        controller: scrollCtrl,
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
        children: [
          Center(
            child: Container(
              width: 38,
              height: 4,
              decoration: BoxDecoration(
                color: AppTheme.cardBorder(context),
                borderRadius: BorderRadius.circular(99),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Saved Timetables', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
              IconButton(onPressed: _load, icon: const Icon(Icons.refresh_rounded)),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Switch, restore, or delete previously uploaded files.',
            style: TextStyle(fontSize: 12.5, color: AppTheme.inkMuted(context)),
          ),
          const SizedBox(height: 14),
          if (_loading)
            const LoadingSkeletonList(count: 3, height: 78)
          else if (_error != null)
            GlassCard(
              tintColor: AppTheme.redSoft,
              child: Text(_error!, style: const TextStyle(color: AppTheme.red)),
            )
          else if (_versions.isEmpty)
            GlassCard(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Center(
                  child: Text(
                    'No uploaded timetables yet.',
                    style: TextStyle(color: AppTheme.inkMuted(context)),
                  ),
                ),
              ),
            )
          else
            ..._versions.map((v) {
              final id = (v['id'] as num?)?.toInt() ?? 0;
              final name = v['filename'] as String? ?? 'timetable';
              final active = v['is_active'] == true;
              final ver = (v['version'] as num?)?.toInt() ?? 0;
              final cnt = (v['class_count'] as num?)?.toInt() ?? 0;
              final uploadedAt = _fmtDate(v['uploaded_at'] as String?);
              return GlassCard(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(14),
                borderRadius: 18,
                borderColor: active ? AppTheme.accent : null,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.description_outlined, size: 20, color: active ? AppTheme.accent : AppTheme.inkMuted(context)),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            name,
                            style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        StatusBadge(
                          label: active ? 'ACTIVE' : 'v$ver',
                          color: active ? Colors.white : AppTheme.inkMuted(context),
                          background: active ? AppTheme.accent : AppTheme.accentSoft,
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '$cnt classes · v$ver${uploadedAt.isNotEmpty ? " · $uploadedAt" : ""}',
                      style: TextStyle(fontSize: 11.8, color: AppTheme.inkMuted(context)),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        if (!active)
                          FilledButton.tonalIcon(
                            onPressed: () => _activate(id),
                            style: FilledButton.styleFrom(visualDensity: VisualDensity.compact),
                            icon: const Icon(Icons.restore_rounded, size: 16),
                            label: const Text('Restore & Use', style: TextStyle(fontSize: 12)),
                          ),
                        const Spacer(),
                        IconButton(
                          tooltip: 'Delete',
                          visualDensity: VisualDensity.compact,
                          onPressed: () => _delete(id, name),
                          icon: const Icon(Icons.delete_outline_rounded, size: 19, color: AppTheme.red),
                        ),
                      ],
                    ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }
}
