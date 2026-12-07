import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/providers/supporter_badges_provider.dart';
import '../../data/datasources/remote/supporter_badges_remote_ds.dart';
import '../l10n/app_localizations.dart';

/// Badge accent colours (admin list): Member = blue, Mystery = purple,
/// Ultra = gold, Stargazer = night blue, Pathfinder = rune cyan,
/// Contributor = crimson, Herald = wax red.
Color supporterTierColor(SupporterTier t) => switch (t) {
  SupporterTier.member => const Color(0xFF5E9CCB),
  SupporterTier.mystery => const Color(0xFF9C6ADE),
  SupporterTier.ultra => const Color(0xFFE0A526),
  SupporterTier.stargazer => const Color(0xFF6F82D8),
  SupporterTier.pathfinder => const Color(0xFF3FC7E6),
  SupporterTier.contributor => const Color(0xFFC0392B),
  SupporterTier.herald => const Color(0xFFD9534F),
};

/// Transparent badge art: Member = a d20 (tool/badge_d20.py), Mystery = bard's
/// lute (cut from the SRD Lute card), Ultra = the gold plaques. GitHub
/// (tool/badge_github.py): Stargazer = astrolabe medallion, Pathfinder =
/// runestone with the fork glyph, Contributor = shield with the closed-issue seal.
/// Herald (tool/badge_newsletter.py) = sealed scroll.
String supporterTierAsset(SupporterTier t) => switch (t) {
  SupporterTier.member => 'assets/badges/member.webp',
  SupporterTier.mystery => 'assets/badges/mystery.webp',
  SupporterTier.ultra => 'assets/badges/ultra.webp',
  SupporterTier.stargazer => 'assets/badges/stargazer.webp',
  SupporterTier.pathfinder => 'assets/badges/pathfinder.webp',
  SupporterTier.contributor => 'assets/badges/contributor.webp',
  SupporterTier.herald => 'assets/badges/herald.webp',
};

/// Width / height of each art file, so the badge has its size before decode.
double _artAspect(SupporterTier t) => switch (t) {
  SupporterTier.member => 225 / 256,
  SupporterTier.mystery => 197 / 256,
  SupporterTier.ultra => 347 / 252,
  SupporterTier.stargazer => 168 / 256,
  SupporterTier.pathfinder => 111 / 251,
  SupporterTier.contributor => 255 / 256,
  SupporterTier.herald => 218 / 224,
};

String supporterTierLabel(L10n l10n, SupporterTier t) => switch (t) {
  SupporterTier.member => l10n.badgeMember,
  SupporterTier.mystery => l10n.badgeMystery,
  SupporterTier.ultra => l10n.badgeUltra,
  SupporterTier.stargazer => l10n.badgeStargazer,
  SupporterTier.pathfinder => l10n.badgePathfinder,
  SupporterTier.contributor => l10n.badgeContributor,
  SupporterTier.herald => l10n.badgeHerald,
};

/// [userId]'s displayed badges; empty when none, all hidden, offline, or
/// still loading.
List<SupporterTier> watchSupporterTiers(WidgetRef ref, String? userId) =>
    ref.watch(
      supporterTiersProvider.select(
        (a) => [
          for (final b in a.valueOrNull?[userId] ?? const <HeldBadge>[])
            if (b.shown) b.tier,
        ],
      ),
    );

/// Each badge's art, [size] tall, side by side; tapping one shows its name.
/// Nothing for users without badges.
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
    final tiers = watchSupporterTiers(ref, userId);
    if (tiers.isEmpty) return const SizedBox.shrink();
    final l10n = L10n.of(context)!;
    return Padding(
      padding: padding,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: size / 4,
        children: [
          for (final tier in tiers)
            Tooltip(
              message: supporterTierLabel(l10n, tier),
              triggerMode: TooltipTriggerMode.tap,
              child: Image.asset(
                supporterTierAsset(tier),
                height: size,
                width: size * _artAspect(tier),
                filterQuality: FilterQuality.medium,
              ),
            ),
        ],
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
