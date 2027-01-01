import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../../data/models/festival_garden_models.dart';
import '../../../data/services/api_service.dart';
import '../../core/festival_card.dart';
import '../../core/glass_widgets.dart';
import '../../core/theme.dart';

/// Super Admin studio for **Festival Mode** (remote, zero-APK-rebuild events & banners)
/// and **Grow With Time** (XP rules & academic challenges).
/// Note: Future Me Time Capsules are strictly private and NEVER accessible here.
class AdminFestivalGardenScreen extends StatefulWidget {
  const AdminFestivalGardenScreen({super.key, required this.api});

  final ApiService api;

  @override
  State<AdminFestivalGardenScreen> createState() => _AdminFestivalGardenScreenState();
}

class _AdminFestivalGardenScreenState extends State<AdminFestivalGardenScreen> {
  bool _loading = true;
  bool _festModeEnabled = true;
  List<FestivalData> _festivals = [];
  Map<String, dynamic> _rules = {};
  List<Map<String, dynamic>> _challenges = [];
  String? _error;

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
      final results = await Future.wait([
        widget.api.adminListFestivals(),
        widget.api.adminGetGrowRules(),
        widget.api.adminListChallenges(),
      ]);
      final fRes = results[0] as Map<String, dynamic>;
      final rRes = results[1] as Map<String, dynamic>;
      final cRes = results[2] as List<Map<String, dynamic>>;
      if (mounted) {
        setState(() {
          _festModeEnabled = fRes['mode_enabled'] as bool? ?? true;
          _festivals = ((fRes['festivals'] as List?) ?? [])
              .map((e) => FestivalData.fromJson(e as Map<String, dynamic>))
              .toList();
          _rules = rRes;
          _challenges = cRes;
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

  void _snack(String msg) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _editFestival({FestivalData? existing}) async {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final wishCtrl = TextEditingController(text: existing?.wishTitle ?? '');
    final msgCtrl = TextEditingController(text: existing?.wishMessage ?? '');
    final cardCtrl = TextEditingController(text: existing?.greetingCardBody ?? '');
    final startCtrl = TextEditingController(text: existing?.startDate ?? DateTime.now().toIso8601String().substring(0, 10));
    final endCtrl = TextEditingController(text: existing?.endDate ?? DateTime.now().add(const Duration(days: 3)).toIso8601String().substring(0, 10));
    final priCtrl = TextEditingController(text: existing?.primaryColorHex ?? '#1A103B');
    final secCtrl = TextEditingController(text: existing?.secondaryColorHex ?? '#4833B5');
    final accCtrl = TextEditingController(text: existing?.accentColorHex ?? '#FFD670');
    final xpCtrl = TextEditingController(text: '${existing?.giftRewardXp ?? 50}');
    final badgeCtrl = TextEditingController(text: existing?.giftRewardBadge ?? '');

    String category = existing?.category ?? 'custom';
    String effect = existing?.effectType ?? 'fireworks';
    String decor = existing?.gardenDecor ?? 'lights';
    bool enabled = existing?.isEnabled ?? true;
    bool giftEnabled = existing?.giftEnabled ?? true;

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: Text(existing == null ? 'New Festival Event' : 'Edit Festival', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
          content: SizedBox(
            width: 360,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Festival Name')),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    initialValue: category,
                    decoration: const InputDecoration(labelText: 'Category'),
                    items: const [
                      'new_year', 'onam', 'christmas', 'diwali', 'eid', 'college_fest', 'birthday', 'academic', 'custom'
                    ].map((c) => DropdownMenuItem(value: c, child: Text(c.replaceAll('_', ' ').toUpperCase()))).toList(),
                    onChanged: (v) => setDlg(() => category = v ?? category),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(child: TextField(controller: startCtrl, decoration: const InputDecoration(labelText: 'Start (YYYY-MM-DD)'))),
                      const SizedBox(width: 8),
                      Expanded(child: TextField(controller: endCtrl, decoration: const InputDecoration(labelText: 'End (YYYY-MM-DD)'))),
                    ],
                  ),
                  const SizedBox(height: 8),
                  TextField(controller: wishCtrl, decoration: const InputDecoration(labelText: 'Wish Title')),
                  const SizedBox(height: 8),
                  TextField(controller: msgCtrl, decoration: const InputDecoration(labelText: 'Short Wish Message')),
                  const SizedBox(height: 8),
                  TextField(controller: cardCtrl, maxLines: 2, decoration: const InputDecoration(labelText: 'Greeting Card Message')),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(child: TextField(controller: priCtrl, decoration: const InputDecoration(labelText: 'Primary Hex'))),
                      const SizedBox(width: 6),
                      Expanded(child: TextField(controller: secCtrl, decoration: const InputDecoration(labelText: 'Secondary'))),
                      const SizedBox(width: 6),
                      Expanded(child: TextField(controller: accCtrl, decoration: const InputDecoration(labelText: 'Accent'))),
                    ],
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    initialValue: effect,
                    decoration: const InputDecoration(labelText: 'Celebration Effect'),
                    items: const ['fireworks', 'confetti', 'snow', 'petals', 'lanterns', 'sparkles', 'none']
                        .map((e) => DropdownMenuItem(value: e, child: Text(e.toUpperCase()))).toList(),
                    onChanged: (v) => setDlg(() => effect = v ?? effect),
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    initialValue: decor,
                    decoration: const InputDecoration(labelText: 'Garden Decoration'),
                    items: const ['lights', 'pookalam', 'diyas', 'bunting', 'balloons', 'tree', 'crescent', 'none']
                        .map((e) => DropdownMenuItem(value: e, child: Text(e.toUpperCase()))).toList(),
                    onChanged: (v) => setDlg(() => decor = v ?? decor),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Enabled', style: TextStyle(fontSize: 13)),
                    value: enabled,
                    onChanged: (v) => setDlg(() => enabled = v),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Surprise Gift Box', style: TextStyle(fontSize: 13)),
                    value: giftEnabled,
                    onChanged: (v) => setDlg(() => giftEnabled = v),
                  ),
                  if (giftEnabled)
                    Row(
                      children: [
                        Expanded(child: TextField(controller: xpCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Gift XP'))),
                        const SizedBox(width: 8),
                        Expanded(child: TextField(controller: badgeCtrl, decoration: const InputDecoration(labelText: 'Badge Key'))),
                      ],
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
          ],
        ),
      ),
    );
    if (saved != true || nameCtrl.text.trim().isEmpty || wishCtrl.text.trim().isEmpty) return;
    try {
      await widget.api.adminSaveFestival({
        'name': nameCtrl.text.trim(),
        'category': category,
        'is_enabled': enabled,
        'start_date': startCtrl.text.trim(),
        'end_date': endCtrl.text.trim(),
        'priority': existing?.priority ?? 20,
        'primary_color': priCtrl.text.trim(),
        'secondary_color': secCtrl.text.trim(),
        'accent_color': accCtrl.text.trim(),
        'wish_title': wishCtrl.text.trim(),
        'wish_message': msgCtrl.text.trim(),
        'greeting_card_body': cardCtrl.text.trim(),
        'effect_type': effect,
        'garden_decor': decor,
        'show_countdown': true,
        'gift_enabled': giftEnabled,
        'gift_title': '${nameCtrl.text.trim()} Gift Box',
        'gift_reward_xp': int.tryParse(xpCtrl.text.trim()) ?? 50,
        'gift_reward_badge': badgeCtrl.text.trim(),
      }, id: existing?.id);
      _snack('Festival saved remotely (no APK rebuild needed)!');
      await _load();
    } catch (e) {
      _snack(e.toString());
    }
  }

  Future<void> _uploadBanner(FestivalData f) async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['png', 'jpg', 'jpeg', 'webp'],
    );
    if (files.isEmpty || files.first.path == null) return;
    try {
      await widget.api.adminUploadFestivalBanner(f.id, File(files.first.path!));
      _snack('Banner uploaded for ${f.name}!');
      await _load();
    } catch (e) {
      _snack(e.toString());
    }
  }

  Future<void> _createChallenge() async {
    final titleCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    final xpCtrl = TextEditingController(text: '40');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('New Academic Challenge', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: titleCtrl, decoration: const InputDecoration(labelText: 'Title')),
            const SizedBox(height: 8),
            TextField(controller: descCtrl, decoration: const InputDecoration(labelText: 'Description')),
            const SizedBox(height: 8),
            TextField(controller: xpCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'XP Reward')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Create')),
        ],
      ),
    );
    if (ok != true || titleCtrl.text.trim().isEmpty) return;
    try {
      await widget.api.adminCreateChallenge({
        'title': titleCtrl.text.trim(),
        'description': descCtrl.text.trim(),
        'xp_reward': int.tryParse(xpCtrl.text.trim()) ?? 40,
        'is_active': true,
      });
      _snack('Challenge published!');
      await _load();
    } catch (e) {
      _snack(e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Festival & Grow Studio')),
      body: LiquidBackground(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? Center(child: Text(_error!, style: const TextStyle(color: AppTheme.red)))
                : ListView(
                    padding: const EdgeInsets.fromLTRB(18, 8, 18, 40),
                    children: [
                      // Privacy reassurance banner
                      GlassCard(
                        tintColor: AppTheme.greenSoft,
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        borderRadius: 14,
                        child: const Row(
                          children: [
                            Icon(Icons.shield_rounded, color: AppTheme.green, size: 18),
                            SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Student Future Me Time Capsules are strictly private and never accessible here.',
                                style: TextStyle(fontSize: 11.6, fontWeight: FontWeight.w700, color: AppTheme.green),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),

                      // Festival Mode Global Toggle + Create Button
                      GlassCard(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          children: [
                            Row(
                              children: [
                                Icon(Icons.celebration_rounded, color: AppTheme.accent, size: 22),
                                const SizedBox(width: 8),
                                const Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text('Festival Mode', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                                      Text('Auto-activates by IST schedule · no APK rebuild', style: TextStyle(fontSize: 11, color: AppTheme.textMuted)),
                                    ],
                                  ),
                                ),
                                Switch(
                                  value: _festModeEnabled,
                                  onChanged: (v) async {
                                    await widget.api.adminToggleFestivalMode(v);
                                    setState(() => _festModeEnabled = v);
                                  },
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            SizedBox(
                              width: double.infinity,
                              child: FilledButton.icon(
                                onPressed: () => _editFestival(),
                                icon: const Icon(Icons.add_rounded, size: 18),
                                label: const Text('Create / Schedule Festival'),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),

                      // Festivals List
                      ..._festivals.map(
                        (f) => GlassCard(
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.all(14),
                          borderRadius: 18,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    width: 14,
                                    height: 14,
                                    decoration: BoxDecoration(color: f.accentColor, shape: BoxShape.circle),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(f.name, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                                  ),
                                  StatusBadge(
                                    label: f.isEnabled ? f.effectType.toUpperCase() : 'OFF',
                                    color: f.isEnabled ? AppTheme.green : AppTheme.red,
                                    background: f.isEnabled ? AppTheme.greenSoft : AppTheme.redSoft,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text('${f.startDate} → ${f.endDate} · Decor: ${f.gardenDecor} · Gift: +${f.giftRewardXp} XP', style: const TextStyle(fontSize: 11.5, color: AppTheme.textMuted)),
                              if (f.bannerUrl.isNotEmpty) ...[
                                const SizedBox(height: 8),
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(12),
                                  child: Container(
                                    width: double.infinity,
                                    height: 140,
                                    color: const Color(0x18000000),
                                    child: Image.network(
                                      widget.api.resolveMediaUrl(f.bannerUrl),
                                      fit: BoxFit.contain,
                                      errorBuilder: (_, _, _) => const Center(
                                        child: Text('Banner preview unavailable', style: TextStyle(fontSize: 11.5, color: AppTheme.textMuted)),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: [
                                  OutlinedButton(onPressed: () => _editFestival(existing: f), child: const Text('Edit')),
                                  OutlinedButton.icon(
                                    onPressed: () => _uploadBanner(f),
                                    icon: const Icon(Icons.image_outlined, size: 15),
                                    label: const Text('Banner'),
                                  ),
                                  if (f.bannerUrl.isNotEmpty)
                                    OutlinedButton.icon(
                                      onPressed: () => showFestivalCenterPopup(
                                        context,
                                        festival: f,
                                        api: widget.api,
                                      ),
                                      icon: const Icon(Icons.visibility_outlined, size: 15),
                                      label: const Text('Preview'),
                                    ),
                                  OutlinedButton(
                                    style: OutlinedButton.styleFrom(foregroundColor: AppTheme.red),
                                    onPressed: () async {
                                      await widget.api.adminDeleteFestival(f.id);
                                      await _load();
                                    },
                                    child: const Text('Delete'),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),

                      // Grow With Time Rules & Challenges
                      GlassCard(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                const Icon(Icons.park_rounded, color: AppTheme.green, size: 22),
                                const SizedBox(width: 8),
                                const Expanded(child: Text('Grow With Time Rules', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800))),
                                Switch(
                                  value: _rules['enabled'] as bool? ?? true,
                                  onChanged: (v) async {
                                    final updated = await widget.api.adminSaveGrowRules({'enabled': v});
                                    setState(() => _rules = updated);
                                  },
                                ),
                              ],
                            ),
                            Text(
                              'XP: Check-in +${_rules['checkin_xp'] ?? 15} · Goal +${_rules['goal_xp'] ?? 25} · Assignment +${_rules['assignment_xp'] ?? 30} · Attendance +${_rules['attendance_xp'] ?? 10}',
                              style: const TextStyle(fontSize: 11.8, color: AppTheme.textMuted),
                            ),
                            const Divider(height: 18),
                            Row(
                              children: [
                                const Expanded(child: Text('Academic Challenges', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800))),
                                FilledButton.tonalIcon(
                                  onPressed: _createChallenge,
                                  icon: const Icon(Icons.add_rounded, size: 16),
                                  label: const Text('Add'),
                                ),
                              ],
                            ),
                            if (_challenges.isEmpty)
                              const Padding(
                                padding: EdgeInsets.only(top: 6),
                                child: Text('No challenges yet.', style: TextStyle(fontSize: 12, color: AppTheme.textMuted)),
                              )
                            else
                              ..._challenges.map(
                                (c) => ListTile(
                                  dense: true,
                                  contentPadding: EdgeInsets.zero,
                                  title: Text(c['title'] as String? ?? '', style: const TextStyle(fontWeight: FontWeight.w700)),
                                  subtitle: Text('+${c['xp_reward']} XP', style: const TextStyle(fontSize: 11.2, color: AppTheme.textMuted)),
                                  trailing: IconButton(
                                    icon: const Icon(Icons.delete_outline_rounded, size: 18, color: AppTheme.red),
                                    onPressed: () async {
                                      await widget.api.adminDeleteChallenge((c['id'] as num).toInt());
                                      await _load();
                                    },
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
      ),
    );
  }
}
