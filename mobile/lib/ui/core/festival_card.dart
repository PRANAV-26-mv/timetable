import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/models/festival_garden_models.dart';
import '../../data/services/api_service.dart';
import 'festival_effects.dart';

/// Dynamic, remote-controlled Festival Mode banner card driven by Super Admin.
/// Supports custom uploaded banners, festive colours, countdown timer,
/// Digital Greeting Card modal, Surprise Gift Box reward claim, and effects.
class FestivalBannerCard extends StatefulWidget {
  const FestivalBannerCard({
    super.key,
    required this.festival,
    required this.api,
    this.onGiftClaimed,
    this.onDismiss,
  });

  final FestivalData festival;
  final ApiService api;
  final VoidCallback? onGiftClaimed;
  final VoidCallback? onDismiss;

  @override
  State<FestivalBannerCard> createState() => _FestivalBannerCardState();
}

class _FestivalBannerCardState extends State<FestivalBannerCard> with SingleTickerProviderStateMixin {
  late final AnimationController _shimmer;
  bool _claimed = false;
  bool _claiming = false;

  @override
  void initState() {
    super.initState();
    _claimed = widget.festival.giftClaimed;
    _shimmer = AnimationController(vsync: this, duration: const Duration(milliseconds: 3600));
    if (FestivalGardenCache.animationsEnabled.value) {
      _shimmer.repeat();
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        launchFestivalEffect(context, widget.festival.effectType, accent: widget.festival.accentColor);
      }
    });
  }

  @override
  void didUpdateWidget(covariant FestivalBannerCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.festival.giftClaimed != widget.festival.giftClaimed) {
      _claimed = widget.festival.giftClaimed;
    }
  }

  @override
  void dispose() {
    _shimmer.dispose();
    super.dispose();
  }

  void _openGreetingCard() {
    HapticFeedback.lightImpact();
    final f = widget.festival;
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        child: Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [f.primaryColor, f.secondaryColor],
            ),
            borderRadius: BorderRadius.circular(26),
            border: Border.all(color: f.accentColor.withValues(alpha: 0.75), width: 1.6),
            boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 30, offset: Offset(0, 14))],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.card_giftcard_rounded, color: f.accentColor, size: 38),
              const SizedBox(height: 10),
              Text(
                f.wishTitle,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: Colors.white),
              ),
              const SizedBox(height: 10),
              Text(
                f.greetingCardBody.isNotEmpty ? f.greetingCardBody : f.wishMessage,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 14, color: Color(0xEEFFFFFF), height: 1.45),
              ),
              const SizedBox(height: 18),
              FilledButton.icon(
                onPressed: () {
                  Navigator.pop(ctx);
                  launchFestivalEffect(context, f.effectType, accent: f.accentColor);
                },
                style: FilledButton.styleFrom(backgroundColor: f.accentColor, foregroundColor: const Color(0xFF1A103B)),
                icon: const Icon(Icons.auto_awesome_rounded, size: 18),
                label: const Text('Celebrate Again!'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openGiftBox() async {
    if (_claiming || _claimed) return;
    HapticFeedback.heavyImpact();
    setState(() => _claiming = true);
    try {
      final res = await widget.api.claimFestivalGift(widget.festival.id);
      if (!mounted) return;
      setState(() {
        _claimed = true;
        _claiming = false;
      });
      launchFestivalEffect(context, widget.festival.effectType, accent: widget.festival.accentColor);
      final xp = res['xp_awarded'] ?? widget.festival.giftRewardXp;
      final badge = res['badge_awarded'] as String? ?? '';
      final theme = res['theme_unlocked'] as String? ?? '';
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Row(
            children: [
              Icon(Icons.redeem_rounded, color: widget.festival.accentColor),
              const SizedBox(width: 8),
              Expanded(child: Text(widget.festival.giftTitle, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800))),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('+$xp Garden XP earned!', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
              if (badge.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text('Badge unlocked: ${badge.replaceAll('_', ' ').toUpperCase()}'),
              ],
              if (theme.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text('Exclusive theme unlocked: ${theme.toUpperCase()}'),
              ],
            ],
          ),
          actions: [
            FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Awesome!')),
          ],
        ),
      );
      widget.onGiftClaimed?.call();
    } catch (e) {
      if (mounted) {
        setState(() => _claiming = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final f = widget.festival;
    final bannerResolved = widget.api.resolveMediaUrl(f.bannerUrl);
    final daysLeft = f.daysRemaining;

    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [f.primaryColor, f.secondaryColor],
            ),
            boxShadow: [
              BoxShadow(color: f.primaryColor.withValues(alpha: 0.35), blurRadius: 20, offset: const Offset(0, 8)),
            ],
          ),
          child: Stack(
            children: [
              if (bannerResolved.isNotEmpty)
                Positioned.fill(
                  child: Opacity(
                    opacity: 0.36,
                    child: Image.network(
                      bannerResolved,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => const SizedBox.shrink(),
                    ),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 10, 14),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: f.accentColor.withValues(alpha: 0.22),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: f.accentColor.withValues(alpha: 0.7), width: 1.2),
                      ),
                      child: Icon(Icons.celebration_rounded, color: f.accentColor, size: 22),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                f.wishTitle,
                                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Colors.white),
                              ),
                              if (f.showCountdown && daysLeft >= 0)
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: const Color(0x30FFFFFF),
                                    borderRadius: BorderRadius.circular(99),
                                  ),
                                  child: Text(
                                    daysLeft == 0 ? 'Last day!' : '${daysLeft}d left',
                                    style: TextStyle(fontSize: 9.8, fontWeight: FontWeight.w800, color: f.accentColor),
                                  ),
                                ),
                            ],
                          ),
                          if (f.wishMessage.isNotEmpty) ...[
                            const SizedBox(height: 3),
                            Text(f.wishMessage, style: const TextStyle(fontSize: 11.8, color: Color(0xE0FFFFFF))),
                          ],
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              _FestBtn(
                                label: 'Celebrate',
                                icon: Icons.auto_awesome_rounded,
                                bg: f.accentColor,
                                fg: const Color(0xFF1A103B),
                                onTap: () {
                                  HapticFeedback.mediumImpact();
                                  launchFestivalEffect(context, f.effectType, accent: f.accentColor);
                                },
                              ),
                              _FestBtn(
                                label: 'Card',
                                icon: Icons.mail_outline_rounded,
                                bg: const Color(0x28FFFFFF),
                                fg: Colors.white,
                                onTap: _openGreetingCard,
                              ),
                              if (f.giftEnabled && !_claimed)
                                _FestBtn(
                                  label: _claiming ? 'Opening…' : 'Open Gift',
                                  icon: Icons.redeem_rounded,
                                  bg: const Color(0x36FFFFFF),
                                  fg: f.accentColor,
                                  onTap: _openGiftBox,
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    if (widget.onDismiss != null)
                      IconButton(
                        tooltip: 'Dismiss',
                        visualDensity: VisualDensity.compact,
                        onPressed: widget.onDismiss,
                        icon: const Icon(Icons.close_rounded, color: Color(0xBBFFFFFF), size: 18),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FestBtn extends StatelessWidget {
  const _FestBtn({required this.label, required this.icon, required this.bg, required this.fg, required this.onTap});
  final String label;
  final IconData icon;
  final Color bg;
  final Color fg;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 13, color: fg),
            const SizedBox(width: 4),
            Text(label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: fg)),
          ],
        ),
      ),
    );
  }
}
