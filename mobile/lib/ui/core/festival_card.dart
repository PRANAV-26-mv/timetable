import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/models/festival_garden_models.dart';
import '../../data/services/android_system_service.dart';
import '../../data/services/api_service.dart';
import 'festival_effects.dart';

/// Displays a stunning centered Festival Poster Popup when entering the Home Screen
/// during a scheduled festival whose Super Admin posted a banner image.
Future<void> showFestivalCenterPopup(
  BuildContext context, {
  required FestivalData festival,
  required ApiService api,
  VoidCallback? onGiftClaimed,
}) async {
  final bannerUrl = api.resolveMediaUrl(festival.bannerUrl);
  await showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Close festival poster',
    barrierColor: const Color(0x99000000),
    transitionDuration: const Duration(milliseconds: 300),
    transitionBuilder: (ctx, anim, _, child) {
      final curved = CurvedAnimation(parent: anim, curve: Curves.easeOutBack, reverseCurve: Curves.easeIn);
      return BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 8 * anim.value, sigmaY: 8 * anim.value),
        child: FadeTransition(
          opacity: anim,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.86, end: 1.0).animate(curved),
            child: child,
          ),
        ),
      );
    },
    pageBuilder: (ctx, _, _) => Center(
      child: Material(
        color: Colors.transparent,
        child: Container(
          constraints: BoxConstraints(
            maxWidth: 380,
            maxHeight: MediaQuery.of(ctx).size.height * 0.84,
          ),
          margin: const EdgeInsets.symmetric(horizontal: 22),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [festival.primaryColor, festival.secondaryColor],
            ),
            borderRadius: BorderRadius.circular(28),
            border: Border.all(color: festival.accentColor.withValues(alpha: 0.65), width: 1.5),
            boxShadow: const [BoxShadow(color: Color(0x77000000), blurRadius: 34, offset: Offset(0, 18))],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(27),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Stack(
                    children: [
                      if (bannerUrl.isNotEmpty)
                        Container(
                          width: double.infinity,
                          constraints: BoxConstraints(
                            maxHeight: MediaQuery.of(ctx).size.height * 0.56,
                            minHeight: 160,
                          ),
                          color: const Color(0x44000000),
                          child: Image.network(
                            bannerUrl,
                            width: double.infinity,
                            fit: BoxFit.contain,
                            filterQuality: FilterQuality.medium,
                            loadingBuilder: (_, child, progress) => progress == null
                                ? child
                                : const SizedBox(
                                    height: 220,
                                    child: Center(child: CircularProgressIndicator(color: Colors.white)),
                                  ),
                            errorBuilder: (_, _, _) => const SizedBox(
                              height: 140,
                              child: Center(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.broken_image_outlined, color: Colors.white70, size: 42),
                                    SizedBox(height: 6),
                                    Text('Could not load poster', style: TextStyle(color: Colors.white70, fontSize: 12)),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        )
                      else
                        Container(
                          height: 150,
                          alignment: Alignment.center,
                          child: Icon(Icons.celebration_rounded, color: festival.accentColor, size: 62),
                        ),
                      Positioned(
                        top: 10,
                        right: 10,
                        child: IconButton(
                          tooltip: 'Close',
                          style: IconButton.styleFrom(backgroundColor: const Color(0x88000000)),
                          icon: const Icon(Icons.close_rounded, color: Colors.white, size: 20),
                          onPressed: () => Navigator.pop(ctx),
                        ),
                      ),
                    ],
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
                    child: Column(
                      children: [
                        Text(
                          festival.wishTitle,
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: Colors.white),
                        ),
                        if (festival.wishMessage.isNotEmpty || festival.greetingCardBody.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Text(
                            festival.wishMessage.isNotEmpty ? festival.wishMessage : festival.greetingCardBody,
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontSize: 13.5, color: Color(0xE6FFFFFF), height: 1.4),
                          ),
                        ],
                        const SizedBox(height: 16),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            FilledButton.icon(
                              onPressed: () {
                                HapticFeedback.mediumImpact();
                                launchFestivalEffect(ctx, festival.effectType, accent: festival.accentColor);
                              },
                              style: FilledButton.styleFrom(
                                backgroundColor: festival.accentColor,
                                foregroundColor: const Color(0xFF1A103B),
                              ),
                              icon: const Icon(Icons.auto_awesome_rounded, size: 18),
                              label: const Text('Celebrate'),
                            ),
                            if (festival.giftEnabled && !festival.giftClaimed) ...[
                              const SizedBox(width: 8),
                              OutlinedButton.icon(
                                onPressed: () async {
                                  try {
                                    await api.claimFestivalGift(festival.id);
                                    onGiftClaimed?.call();
                                    if (ctx.mounted) {
                                      Navigator.pop(ctx);
                                      launchFestivalEffect(context, festival.effectType, accent: festival.accentColor);
                                    }
                                  } catch (_) {}
                                },
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: Colors.white,
                                  side: const BorderSide(color: Color(0x88FFFFFF)),
                                ),
                                icon: const Icon(Icons.redeem_rounded, size: 17),
                                label: const Text('Gift'),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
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
        launchFestivalEffect(context, widget.festival.effectType, accent: widget.festival.accentColor, withSound: false);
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
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 10, 14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (bannerResolved.isNotEmpty)
                  GestureDetector(
                    onTap: () => showFestivalCenterPopup(
                      context,
                      festival: f,
                      api: widget.api,
                      onGiftClaimed: widget.onGiftClaimed,
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: Container(
                        width: 58,
                        height: 58,
                        color: const Color(0x33000000),
                        child: Image.network(
                          bannerResolved,
                          fit: BoxFit.contain,
                          errorBuilder: (_, _, _) => Icon(Icons.celebration_rounded, color: f.accentColor, size: 26),
                        ),
                      ),
                    ),
                  )
                else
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
                              if (bannerResolved.isNotEmpty)
                                _FestBtn(
                                  label: 'Poster',
                                  icon: Icons.image_rounded,
                                  bg: const Color(0x28FFFFFF),
                                  fg: Colors.white,
                                  onTap: () => showFestivalCenterPopup(
                                    context,
                                    festival: f,
                                    api: widget.api,
                                    onGiftClaimed: widget.onGiftClaimed,
                                  ),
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
    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 13.5, color: fg),
              const SizedBox(width: 4),
              Text(label, style: TextStyle(fontSize: 11.2, fontWeight: FontWeight.w800, color: fg)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Compact small Festival poster chip kept neatly on Home AFTER the large startup popup closes.
/// Tap anytime to re-open the full-size centered festival poster!
class FestivalMiniChip extends StatelessWidget {
  const FestivalMiniChip({
    super.key,
    required this.festival,
    required this.api,
    this.onGiftClaimed,
  });

  final FestivalData festival;
  final ApiService api;
  final VoidCallback? onGiftClaimed;

  @override
  Widget build(BuildContext context) {
    final bannerResolved = api.resolveMediaUrl(festival.bannerUrl);
    return Align(
      alignment: Alignment.centerLeft,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Material(
          color: festival.primaryColor,
          borderRadius: BorderRadius.circular(999),
          elevation: 2,
          child: InkWell(
            borderRadius: BorderRadius.circular(999),
            onTap: () {
              AndroidSystemService().playSound('click');
              showFestivalCenterPopup(
                context,
                festival: festival,
                api: api,
                onGiftClaimed: onGiftClaimed,
              );
            },
            child: Container(
              padding: const EdgeInsets.fromLTRB(5, 5, 12, 5),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: festival.accentColor.withValues(alpha: 0.7), width: 1.1),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ClipOval(
                    child: Container(
                      width: 28,
                      height: 28,
                      color: const Color(0x33000000),
                      child: bannerResolved.isNotEmpty
                          ? Image.network(
                              bannerResolved,
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) => Icon(Icons.celebration_rounded, color: festival.accentColor, size: 16),
                            )
                          : Icon(Icons.celebration_rounded, color: festival.accentColor, size: 16),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      festival.name,
                      style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(Icons.open_in_full_rounded, color: festival.accentColor, size: 13),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
