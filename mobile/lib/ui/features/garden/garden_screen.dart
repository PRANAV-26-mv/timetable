import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../data/models/festival_garden_models.dart';
import '../../../data/services/android_system_service.dart';
import '../../../data/services/api_service.dart';
import '../../core/festival_effects.dart';
import '../../core/garden_card.dart';
import '../../core/glass_widgets.dart';
import '../../core/theme.dart';

/// Full interactive **Grow With Time** virtual garden & private **Future Me Time Capsule**.
class GardenScreen extends StatefulWidget {
  const GardenScreen({
    super.key,
    required this.api,
    this.initialGarden,
  });

  final ApiService api;
  final GardenData? initialGarden;

  @override
  State<GardenScreen> createState() => _GardenScreenState();
}

class _GardenScreenState extends State<GardenScreen> {
  GardenData? _garden;
  List<TimeCapsuleItem> _capsules = [];
  bool _loading = true;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _garden = widget.initialGarden;
    _load();
  }

  Future<void> _load() async {
    try {
      final results = await Future.wait([
        widget.api.fetchMyGarden(),
        widget.api.fetchTimeCapsules(),
      ]);
      final gMap = results[0] as Map<String, dynamic>;
      final capsRaw = results[1] as List<Map<String, dynamic>>;
      await FestivalGardenCache.saveGarden(gMap);
      if (mounted) {
        setState(() {
          _garden = GardenData.fromJson(gMap);
          _capsules = capsRaw.map(TimeCapsuleItem.fromJson).toList();
          _loading = false;
        });
      }
    } catch (_) {
      final cached = await FestivalGardenCache.loadGarden();
      if (mounted) {
        setState(() {
          _garden = _garden ?? cached;
          _loading = false;
        });
      }
    }
  }

  Future<void> _doAction(String action, String label) async {
    if (_busy) return;
    // Instant tactile, audio & visual feedback BEFORE waiting for network!
    HapticFeedback.lightImpact();
    AndroidSystemService().playSound('water');
    launchFestivalEffect(context, 'petals', withSound: false);
    setState(() => _busy = true);
    try {
      final res = await widget.api.performGardenAction(action, note: label);
      final gMap = res['garden'] as Map<String, dynamic>?;
      if (gMap != null) {
        await FestivalGardenCache.saveGarden(gMap);
        setState(() => _garden = GardenData.fromJson(gMap));
      }
      final leveled = res['leveled_up'] == true;
      final xp = (res['xp_delta'] as num?)?.toInt() ?? 0;
      if (mounted) {
        if (leveled) {
          AndroidSystemService().playSound('level_up');
          launchFestivalEffect(context, 'fireworks', withSound: false);
        }
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(
                leveled
                    ? 'Milestone reached! Your plant grew into ${res['stage_name']}!'
                    : (xp > 0 ? '+$xp XP earned!' : (res['message'] as String? ?? 'Done')),
              ),
            ),
          );
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _completeChallenge(GardenChallengeItem ch) async {
    if (ch.completed || _busy) return;
    setState(() => _busy = true);
    try {
      final res = await widget.api.completeGardenChallenge(ch.id);
      if (res['garden'] is Map<String, dynamic>) {
        setState(() => _garden = GardenData.fromJson(res['garden'] as Map<String, dynamic>));
      }
      if (mounted) {
        launchFestivalEffect(context, 'confetti');
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Challenge complete! +${ch.xpReward} XP')),
        );
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _customize({String? plantType, String? style, String? name}) async {
    try {
      final updated = await widget.api.customizeGarden(plantType: plantType, gardenStyle: style, plantName: name);
      setState(() => _garden = GardenData.fromJson(updated));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  Future<void> _openCreateCapsule() async {
    final titleCtrl = TextEditingController();
    final msgCtrl = TextEditingController();
    DateTime pickedDate = DateTime.now().add(const Duration(days: 30));

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: const Row(
            children: [
              Icon(Icons.lock_clock_rounded),
              SizedBox(width: 8),
              Expanded(child: Text('Future Me Time Capsule', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800))),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Private to you only — admins can never read your capsule messages.',
                  style: TextStyle(fontSize: 11.5, color: AppTheme.textMuted),
                ),
                const SizedBox(height: 10),
                TextField(controller: titleCtrl, decoration: const InputDecoration(labelText: 'Title')),
                const SizedBox(height: 8),
                TextField(
                  controller: msgCtrl,
                  maxLines: 4,
                  decoration: const InputDecoration(labelText: 'Write a note to your future self…'),
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: () async {
                    final d = await showDatePicker(
                      context: ctx,
                      initialDate: pickedDate,
                      firstDate: DateTime.now(),
                      lastDate: DateTime.now().add(const Duration(days: 3650)),
                    );
                    if (d != null) setDlg(() => pickedDate = d);
                  },
                  icon: const Icon(Icons.calendar_today_rounded, size: 16),
                  label: Text('Unlock: ${pickedDate.toIso8601String().substring(0, 10)}'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Seal Capsule')),
          ],
        ),
      ),
    );
    if (ok != true || titleCtrl.text.trim().isEmpty || msgCtrl.text.trim().isEmpty) return;
    try {
      await widget.api.createTimeCapsule(
        title: titleCtrl.text.trim(),
        message: msgCtrl.text.trim(),
        unlockDate: pickedDate.toIso8601String().substring(0, 10),
      );
      await _load();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Time Capsule sealed! It will unlock on your chosen date.')),
        );
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  @override
  Widget build(BuildContext context) {
    final g = _garden;
    return Scaffold(
      appBar: AppBar(title: const Text('Grow With Time')),
      body: LiquidBackground(
        child: _loading && g == null
            ? const Center(child: CircularProgressIndicator())
            : g == null
                ? const Center(child: Text('Unable to load garden right now.'))
                : ListView(
                    padding: const EdgeInsets.fromLTRB(18, 8, 18, 40),
                    children: [
                      // Hero Interactive Living Garden
                      GlassCard(
                        padding: const EdgeInsets.all(14),
                        borderRadius: 24,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            LivingPlantCanvas(
                              stageIndex: g.stageIndex,
                              plantType: g.plantType,
                              gardenStyle: g.gardenStyle,
                              seasonalDecor: g.seasonalDecor,
                              height: 196,
                            ),
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(g.plantName, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                                      Text(
                                        'Stage ${g.stageIndex + 1}/5: ${g.stageName}',
                                        style: TextStyle(fontSize: 12.6, fontWeight: FontWeight.w700, color: AppTheme.accent),
                                      ),
                                    ],
                                  ),
                                ),
                                StatusBadge(
                                  label: '${g.streakDays}d streak',
                                  color: AppTheme.green,
                                  background: AppTheme.greenSoft,
                                  icon: Icons.local_fire_department_rounded,
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(99),
                              child: LinearProgressIndicator(
                                value: g.stageProgress,
                                minHeight: 8,
                                backgroundColor: AppTheme.accentSoft,
                                valueColor: AlwaysStoppedAnimation<Color>(AppTheme.accent),
                              ),
                            ),
                            const SizedBox(height: 5),
                            Text(
                              g.stageIndex >= 4
                                  ? '${g.xp} XP · Max Stage Reached!'
                                  : '${g.xp} / ${g.nextStageXp} XP to next stage',
                              style: const TextStyle(fontSize: 11.4, color: AppTheme.textMuted),
                            ),
                            if (g.quote.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              Text('“${g.quote}”', style: TextStyle(fontSize: 12, fontStyle: FontStyle.italic, color: AppTheme.inkMuted(context))),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),

                      // 1-Tap Growth Actions
                      GridView.count(
                        crossAxisCount: 2,
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        mainAxisSpacing: 8,
                        crossAxisSpacing: 8,
                        childAspectRatio: 2.35,
                        children: [
                          _ActionBtn(
                            icon: Icons.water_drop_rounded,
                            label: g.checkedInToday ? 'Watered Today' : 'Daily Check-in',
                            color: const Color(0xFF0284C7),
                            onTap: g.checkedInToday ? null : () => _doAction('checkin', 'Daily Watering'),
                          ),
                          _ActionBtn(
                            icon: Icons.flag_rounded,
                            label: 'Goal Done',
                            color: AppTheme.green,
                            onTap: () => _doAction('goal', 'Completed Goal'),
                          ),
                          _ActionBtn(
                            icon: Icons.assignment_turned_in_rounded,
                            label: 'Assignment Done',
                            color: const Color(0xFFD97706),
                            onTap: () => _doAction('assignment', 'Submitted Assignment'),
                          ),
                          _ActionBtn(
                            icon: Icons.fact_check_rounded,
                            label: g.attendanceToday ? 'Attendance Logged' : 'Log Attendance',
                            color: AppTheme.accent,
                            onTap: g.attendanceToday ? null : () => _doAction('attendance', 'Attended Class'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),

                      // Customize Plant & Garden Style
                      GlassCard(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('Customize Garden', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                            const SizedBox(height: 8),
                            const Text('Unlocked Plants', style: TextStyle(fontSize: 11.5, color: AppTheme.textMuted, fontWeight: FontWeight.w700)),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 6,
                              children: ['cherry', 'lotus', 'sunflower', 'oak', 'bonsai'].map((p) {
                                final unlocked = g.unlockedPlants.contains(p);
                                final active = g.plantType == p;
                                return ChoiceChip(
                                  label: Text(
                                    '${p[0].toUpperCase()}${p.substring(1)}${unlocked ? '' : ' 🔒'}',
                                    style: const TextStyle(fontSize: 11.5),
                                  ),
                                  selected: active,
                                  onSelected: unlocked ? (_) => _customize(plantType: p) : null,
                                );
                              }).toList(),
                            ),
                            const SizedBox(height: 10),
                            const Text('Garden Backdrop', style: TextStyle(fontSize: 11.5, color: AppTheme.textMuted, fontWeight: FontWeight.w700)),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 6,
                              children: ['meadow', 'zen', 'twilight', 'campus'].map((s) {
                                return ChoiceChip(
                                  label: Text('${s[0].toUpperCase()}${s.substring(1)}', style: const TextStyle(fontSize: 11.5)),
                                  selected: g.gardenStyle == s,
                                  onSelected: (_) => _customize(style: s),
                                );
                              }).toList(),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),

                      // Badges
                      if (g.badges.isNotEmpty) ...[
                        GlassCard(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Achievement Badges', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: g.badges
                                    .map((b) => StatusBadge(
                                          label: b.replaceAll('_', ' ').toUpperCase(),
                                          color: AppTheme.amber,
                                          background: AppTheme.amberSoft,
                                          icon: Icons.workspace_premium_rounded,
                                        ))
                                    .toList(),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),
                      ],

                      // Academic Challenges
                      if (g.challenges.isNotEmpty) ...[
                        GlassCard(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Challenges', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                              const SizedBox(height: 8),
                              ...g.challenges.map(
                                (ch) => ListTile(
                                  contentPadding: EdgeInsets.zero,
                                  title: Text(ch.title, style: const TextStyle(fontSize: 13.8, fontWeight: FontWeight.w700)),
                                  subtitle: Text('${ch.description} · +${ch.xpReward} XP', style: const TextStyle(fontSize: 11.5, color: AppTheme.textMuted)),
                                  trailing: ch.completed
                                      ? const Icon(Icons.check_circle_rounded, color: AppTheme.green)
                                      : FilledButton.tonal(
                                          onPressed: () => _completeChallenge(ch),
                                          child: const Text('Done'),
                                        ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),
                      ],

                      // Future Me Time Capsule (STRICTLY PRIVATE!)
                      GlassCard(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Icon(Icons.lock_clock_rounded, size: 20),
                                const SizedBox(width: 8),
                                const Expanded(
                                  child: Text('Future Me Time Capsule', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                                ),
                                FilledButton.tonalIcon(
                                  onPressed: _openCreateCapsule,
                                  icon: const Icon(Icons.add_rounded, size: 16),
                                  label: const Text('New'),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            const Text(
                              '100% private — sealed until your chosen date.',
                              style: TextStyle(fontSize: 11.2, color: AppTheme.textMuted),
                            ),
                            const SizedBox(height: 10),
                            if (_capsules.isEmpty)
                              const Text('No capsules yet. Write a resolution to your future self!', style: TextStyle(fontSize: 12.2, color: AppTheme.textMuted))
                            else
                              ..._capsules.map(
                                (c) => Container(
                                  margin: const EdgeInsets.only(bottom: 8),
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: AppTheme.accentSoft,
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  child: Row(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Icon(
                                        c.isUnlocked ? Icons.lock_open_rounded : Icons.lock_rounded,
                                        size: 18,
                                        color: c.isUnlocked ? AppTheme.green : AppTheme.accent,
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(c.title, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800)),
                                            Text(
                                              c.isUnlocked ? c.message : 'Locked until ${c.unlockDate}',
                                              style: TextStyle(
                                                fontSize: 12,
                                                color: c.isUnlocked ? AppTheme.inkPrimary(context) : AppTheme.inkMuted(context),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      IconButton(
                                        visualDensity: VisualDensity.compact,
                                        icon: const Icon(Icons.delete_outline_rounded, size: 17),
                                        onPressed: () async {
                                          await widget.api.deleteTimeCapsule(c.id);
                                          await _load();
                                        },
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
    );
  }
}

class _ActionBtn extends StatelessWidget {
  const _ActionBtn({required this.icon, required this.label, required this.color, required this.onTap});
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      borderRadius: 16,
      child: Opacity(
        opacity: onTap == null ? 0.55 : 1.0,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 19, color: color),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppTheme.inkPrimary(context)),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
