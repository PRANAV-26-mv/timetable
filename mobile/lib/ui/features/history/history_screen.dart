import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../data/models/timetable_models.dart';
import '../../../data/services/api_service.dart';
import '../../core/glass_widgets.dart';
import '../../core/theme.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key, required this.api});
  final ApiService api;

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  String _channel = 'all';
  bool _loading = true;
  String? _error;
  List<NotificationHistoryItem> _items = [];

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
      final list = await widget.api.fetchHistory(channel: _channel);
      if (mounted) setState(() => _items = list);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _formatDate(String iso) {
    try {
      final dt = DateTime.parse(iso).toUtc().add(const Duration(hours: 5, minutes: 30));
      return DateFormat('dd MMM, h:mm a').format(dt);
    } catch (_) {
      return iso;
    }
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'sent':
        return AppTheme.green;
      case 'simulated':
        return AppTheme.accent;
      case 'failed':
        return AppTheme.red;
      default:
        return AppTheme.textSecondary;
    }
  }

  Color _statusBg(String status) {
    switch (status) {
      case 'sent':
        return AppTheme.greenSoft;
      case 'simulated':
        return AppTheme.accentSoft;
      case 'failed':
        return AppTheme.redSoft;
      default:
        return const Color(0x120F172A);
    }
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 110),
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Notification History',
                style: TextStyle(fontSize: 25, fontWeight: FontWeight.w800, letterSpacing: -0.5),
              ),
              IconButton(onPressed: _load, icon: const Icon(Icons.refresh_rounded)),
            ],
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: ['all', 'whatsapp', 'sms', 'android'].map((ch) {
                final selected = _channel == ch;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(ch.toUpperCase()),
                    selected: selected,
                    onSelected: (_) {
                      setState(() => _channel = ch);
                      _load();
                    },
                    selectedColor: AppTheme.textPrimary,
                    labelStyle: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: selected ? Colors.white : AppTheme.textSecondary,
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 14),
          if (_loading)
            const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_error != null)
            GlassCard(
              tintColor: AppTheme.redSoft,
              child: Text(_error!, style: const TextStyle(color: AppTheme.red)),
            )
          else if (_items.isEmpty)
            const GlassCard(
              child: Center(
                child: Padding(
                  padding: EdgeInsets.symmetric(vertical: 24),
                  child: Text('No notifications recorded yet.', style: TextStyle(color: AppTheme.textSecondary)),
                ),
              ),
            )
          else
            ..._items.map(
              (item) => GlassCard(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(14),
                borderRadius: 18,
                onTap: () => showDialog(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: Text('${item.channel.toUpperCase()} · ${item.notificationType}'),
                    content: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(item.message, style: const TextStyle(fontSize: 13.5, height: 1.45)),
                          if (item.errorMessage.isNotEmpty) ...[
                            const SizedBox(height: 12),
                            Text('Error: ${item.errorMessage}', style: const TextStyle(color: AppTheme.red, fontSize: 12.5)),
                          ],
                        ],
                      ),
                    ),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
                    ],
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            StatusBadge(label: item.channel.toUpperCase()),
                            const SizedBox(width: 6),
                            Text(item.notificationType, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
                          ],
                        ),
                        StatusBadge(
                          label: item.status,
                          color: _statusColor(item.status),
                          background: _statusBg(item.status),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      item.message,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13, color: AppTheme.textSecondary),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${_formatDate(item.sentAt)} IST${item.errorMessage.isNotEmpty ? " · ${item.errorMessage}" : ""}',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: item.errorMessage.isNotEmpty ? AppTheme.red : AppTheme.textMuted,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
