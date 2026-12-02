import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/providers/supporter_badges_provider.dart';
import '../../data/datasources/remote/supporter_badges_remote_ds.dart';
import '../l10n/app_localizations.dart';

/// Badge accent colours (admin list): Member = blue, Mystery = purple, Ultra = gold.
Color supporterTierColor(SupporterTier t) => switch (t) {
  SupporterTier.member => const Color(0xFF5E9CCB),
  SupporterTier.mystery => const Color(0xFF9C6ADE),
  SupporterTier.ultra => const Color(0xFFE0A526),
};

/// Transparent badge art: Member = a d20 (tool/badge_d20.py), Mystery = bard's
/// lute (cut from the SRD Lute card), Ultra = the gold plaques.
String supporterTierAsset(SupporterTier t) => switch (t) {
  SupporterTier.member => 'assets/badges/member.webp',
  SupporterTier.mystery => 'assets/badges/mystery.webp',
  SupporterTier.ultra => 'assets/badges/ultra.webp',
};

/// Width / height of each art file, so the badge has its size before decode.
double _artAspect(SupporterTier t) => switch (t) {
  SupporterTier.member => 222 / 254,
  SupporterTier.mystery => 197 / 256,
  SupporterTier.ultra => 347 / 252,
};

String supporterTierLabel(L10n l10n, SupporterTier? t) => switch (t) {
  SupporterTier.member => l10n.badgeMember,
  SupporterTier.mystery => l10n.badgeMystery,
  SupporterTier.ultra => l10n.badgeUltra,
  null => l10n.badgeNone,
};

/// [userId]'s tier, or null (no badge, offline, or still loading).
SupporterTier? watchSupporterTier(WidgetRef ref, String? userId) =>
    ref.watch(supporterTiersProvider.select((a) => a.valueOrNull?[userId]));

/// The tier art, [size] tall; tapping it shows the tier name. Nothing for
/// non-supporters.
class SupporterBadge extends ConsumerWidget {
  final String? userId;
  final double size;
  final EdgeInsetsGeometry padding;

  const SupporterBadge({
    super.key,
    required this.userId,
    this.size = 16,
    this.padding = const EdgeInsets.only(left: 4),
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tier = watchSupporterTier(ref, userId);
    if (tier == null) return const SizedBox.shrink();
    return Padding(
      padding: padding,
      child: Tooltip(
        message: supporterTierLabel(L10n.of(context)!, tier),
        triggerMode: TooltipTriggerMode.tap,
        child: Image.asset(
          supporterTierAsset(tier),
          height: size,
          width: size * _artAspect(tier),
          filterQuality: FilterQuality.medium,
        ),
      ),
    );
  }
}

/// One-line [text] (a name or `@handle`) followed by [userId]'s badge.
/// Needs a bounded width (Expanded / Flexible / ListTile slot).
class BadgedName extends StatelessWidget {
  final String text;
  final String? userId;
  final TextStyle? style;

  const BadgedName(this.text, {super.key, required this.userId, this.style});

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Flexible(
        child: Text(
          text,
          style: style,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      SupporterBadge(userId: userId, size: (style?.fontSize ?? 12) * 1.5),
    ],
  );
}
