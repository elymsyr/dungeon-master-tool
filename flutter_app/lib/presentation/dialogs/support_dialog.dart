import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../application/providers/admin_provider.dart';
import '../../application/providers/auth_provider.dart';
import '../../application/providers/account_gate.dart';
import '../../application/providers/promoted_links_provider.dart';
import '../../application/providers/supporter_badges_provider.dart';
import '../../data/datasources/remote/promoted_links_remote_ds.dart';
import '../../data/datasources/remote/supporter_badges_remote_ds.dart';
import '../l10n/app_localizations.dart';
import '../screens/profile/profile_settings_screen.dart';
import '../theme/dm_tool_colors.dart';
import '../widgets/supporter_badge.dart';
import 'welcome_dialog.dart';
import '../widgets/styled/reading_text.dart';

class SupportLink {
  const SupportLink({
    required this.label,
    required this.subtitle,
    required this.url,
    required this.icon,
    required this.color,
    this.imageUrl,
    this.beforeOpen,
  });

  /// Admin-managed promoted link; its image (if any) replaces [icon].
  factory SupportLink.promoted(PromotedLink p, Color color) => SupportLink(
        label: p.label,
        subtitle: p.url.replaceFirst(RegExp(r'^https?://', caseSensitive: false), ''),
        url: p.url,
        icon: Icons.link,
        color: color,
        imageUrl: p.imageUrl,
      );

  final String label;
  final String subtitle;
  final String url;
  final IconData icon;
  final Color color;
  final String? imageUrl;
  /// Runs before the URL opens; returning false cancels the open.
  final Future<bool> Function()? beforeOpen;
}

class SupportDialog extends ConsumerWidget {
  const SupportDialog({super.key});

  static Future<void> show(BuildContext context) {
    return showDialog<void>(
      context: context,
      builder: (_) => const SupportDialog(),
    );
  }

  static const _links = <SupportLink>[
    SupportLink(
      label: 'thanks.dev',
      subtitle: 'thanks.dev/u/gh/elymsyr',
      url: 'https://thanks.dev/u/gh/elymsyr',
      icon: Icons.volunteer_activism,
      color: Color(0xFF2EBC4F),
    ),
    SupportLink(
      label: 'GroupFinder',
      subtitle: 'groupfinder.eu/library/dungeon-master-tool',
      url: 'https://groupfinder.eu/library/dungeon-master-tool',
      icon: Icons.groups_outlined,
      color: Color(0xFF7B61FF),
    ),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = L10n.of(context)!;
    final palette = Theme.of(context).extension<DmToolColors>()!;
    // Hidden while loading / offline / on error — the static links still work.
    final promoted = ref.watch(promotedLinksProvider).valueOrNull ?? const [];
    final accent = Theme.of(context).colorScheme.primary;
    final email = ref.watch(authProvider)?.email;
    return ReadingText(child: AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: palette.cbr),
      title: Text(l10n.profileMenuSupport),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: SingleChildScrollView(child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l10n.profileMenuSupportBody,
              style: TextStyle(color: palette.sidebarLabelSecondary, fontSize: 13),
            ),
            const SizedBox(height: 12),
            _BadgeSourceCard(
              name: 'GitHub',
              icon: Icons.code,
              color: const Color(0xFF8B949E),
              url: WelcomeDialog.githubUrl,
              body: l10n.supportGithubBody,
              tiers: [
                (SupporterTier.stargazer, l10n.supportGithubTierStargazer),
                (SupporterTier.pathfinder, l10n.supportGithubTierPathfinder),
                (SupporterTier.contributor, l10n.supportGithubTierContributor),
              ],
              openLabel: l10n.supportGithubOpen,
              linkLabel: l10n.supportGithubLinkInApp,
            ),
            const SizedBox(height: 8),
            _BadgeSourceCard(
              name: 'Patreon',
              icon: Icons.favorite,
              color: _patreonColor,
              url: _patreonUrl,
              body: l10n.supportPatreonBody,
              tiers: [
                (SupporterTier.member, l10n.supportPatreonTierMember),
                (SupporterTier.mystery, l10n.supportPatreonTierMystery),
                (SupporterTier.ultra, l10n.supportPatreonTierUltra),
              ],
              openLabel: l10n.supportPatreonOpen,
              linkLabel: l10n.supportPatreonLinkInApp,
            ),
            const SizedBox(height: 8),
            _BadgeSourceCard(
              name: l10n.newsletterSettingTitle,
              icon: Icons.mail_outline,
              color: accent,
              url: email == null || email.isEmpty
                  ? 'https://dungeon-master-tool.com/#newsletter'
                  : 'https://dungeon-master-tool.com/newsletter/#email=${Uri.encodeComponent(email)}',
              body: l10n.supportNewsletterBody,
              tiers: [(SupporterTier.herald, l10n.supportNewsletterTierHerald)],
              openLabel: l10n.newsletterSubscribe,
              // Oturum açıksa abonelik hesaba bağlanır (hesap silinince gider)
              // ve Haberci rozeti gelir; sayfa aynı e-postayı tekrar dener,
              // çakışma sessizce yok sayılır.
              beforeOpen: email == null || email.isEmpty
                  ? null
                  : () async {
                      final ok = await showDialog<bool>(
                        context: context,
                        builder: (ctx) => ReadingText(child: AlertDialog(
                          title: Text(l10n.newsletterConfirmTitle),
                          content: Text(l10n.newsletterConfirmBody(email)),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.of(ctx).pop(false),
                              child: Text(l10n.btnCancel),
                            ),
                            FilledButton(
                              onPressed: () => Navigator.of(ctx).pop(true),
                              child: Text(l10n.newsletterSubscribe),
                            ),
                          ],
                        )),
                      );
                      if (ok != true) return false;
                      try {
                        await ref.read(adminUsersDataSourceProvider).setMyNewsletter(true);
                      } catch (_) {}
                      ref.invalidate(myNewsletterProvider);
                      ref.invalidate(supporterTiersProvider);
                      return true;
                    },
            ),
            const SizedBox(height: 8),
            for (final link in _links) ...[
              SupportLinkTile(link: link),
              const SizedBox(height: 8),
            ],
            if (promoted.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                l10n.supportPromoted,
                style: TextStyle(
                  color: palette.tabActiveText,
                  fontWeight: FontWeight.w600,
                  fontSize: 15,
                ),
              ),
              const SizedBox(height: 8),
              for (final p in promoted) ...[
                SupportLinkTile(link: SupportLink.promoted(p, accent)),
                const SizedBox(height: 8),
              ],
            ],
          ],
        )),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.btnClose),
        ),
      ],
    ));
  }
}

const _patreonColor = Color(0xFFF96854);
const _patreonUrl = 'https://www.patreon.com/elymsyr';

/// A badge source (GitHub, Patreon, newsletter). Collapsed: name + badge art
/// + "earn badges"; expanded: what each badge takes and open / link buttons.
class _BadgeSourceCard extends ConsumerWidget {
  const _BadgeSourceCard({
    required this.name,
    required this.icon,
    required this.color,
    required this.url,
    required this.body,
    required this.tiers,
    required this.openLabel,
    this.linkLabel,
    this.beforeOpen,
  });

  final String name;
  final IconData icon;
  final Color color;
  final String url;
  final String body;
  final List<(SupporterTier, String)> tiers;
  final String openLabel;
  /// Null hides the link-in-app button (the newsletter needs no account link).
  final String? linkLabel;
  /// Runs before the URL opens; returning false cancels the open.
  final Future<bool> Function()? beforeOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = L10n.of(context)!;
    final palette = Theme.of(context).extension<DmToolColors>()!;
    final secondary = TextStyle(color: palette.sidebarLabelSecondary, fontSize: 12);
    return Material(
      color: palette.featureCardBg,
      borderRadius: palette.cbr,
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        shape: const Border(),
        collapsedShape: const Border(),
        tilePadding: const EdgeInsets.symmetric(horizontal: 12),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
        leading: Icon(icon, color: color, size: 22),
        title: Row(children: [
          Text(
            name,
            style: TextStyle(
              color: palette.tabActiveText,
              fontWeight: FontWeight.w700,
              fontSize: 15,
            ),
          ),
          const SizedBox(width: 8),
          for (final (tier, _) in tiers)
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: Image.asset(supporterTierAsset(tier), height: 20),
            ),
        ]),
        subtitle: Text(l10n.supportEarnBadges(tiers.length), style: secondary),
        children: [
          Text(body, style: secondary.copyWith(fontSize: 13)),
          const SizedBox(height: 12),
          for (final (tier, detail) in tiers)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(children: [
                SizedBox(
                  width: 48,
                  child: Image.asset(supporterTierAsset(tier), height: 32),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        supporterTierLabel(l10n, tier),
                        style: TextStyle(
                          color: supporterTierColor(tier),
                          fontWeight: FontWeight.w600,
                          fontSize: 14,
                        ),
                      ),
                      Text(detail, style: secondary),
                    ],
                  ),
                ),
              ]),
            ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: color),
                icon: const Icon(Icons.open_in_new, size: 16),
                label: Text(openLabel),
                onPressed: () async {
                  if (beforeOpen != null && !await beforeOpen!()) return;
                  final ok = await launchUrl(Uri.parse(url),
                      mode: LaunchMode.externalApplication);
                  if (!ok && context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                        content: Text(l10n.couldNotOpen(url))));
                  }
                },
              ),
              if (linkLabel != null)
                OutlinedButton.icon(
                  icon: const Icon(Icons.link, size: 16),
                  label: Text(linkLabel!),
                  onPressed: () {
                    Navigator.of(context).pop();
                    // Connections need an account; a guest is sent to sign in.
                    switch (ref.read(accountGateProvider)) {
                      case AccountAccess.signedIn:
                        ProfileSettingsScreen.open(context, connections: true);
                      case AccountAccess.guest:
                        context.go('/');
                      case AccountAccess.offlineBuild:
                        break;
                    }
                  },
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class SupportLinkTile extends StatelessWidget {
  const SupportLinkTile({super.key, required this.link});

  final SupportLink link;

  Future<void> _open(BuildContext context) async {
    if (link.beforeOpen != null && !await link.beforeOpen!()) return;
    final uri = Uri.parse(link.url);
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(L10n.of(context)!.couldNotOpen(link.url))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = Theme.of(context).extension<DmToolColors>()!;
    return Material(
      color: palette.featureCardBg,
      borderRadius: palette.cbr,
      child: InkWell(
        borderRadius: palette.cbr,
        onTap: () => _open(context),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: link.color.withValues(alpha: 0.15),
                  borderRadius: context.dmRadius(8),
                ),
                clipBehavior: Clip.antiAlias,
                child: link.imageUrl == null
                    ? Icon(link.icon, color: link.color, size: 20)
                    : Image.network(
                        link.imageUrl!,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) =>
                            Icon(link.icon, color: link.color, size: 20),
                      ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      link.label,
                      style: TextStyle(
                        color: palette.tabActiveText,
                        fontWeight: FontWeight.w600,
                        fontSize: 14,
                      ),
                    ),
                    Text(
                      link.subtitle,
                      style: TextStyle(
                        color: palette.sidebarLabelSecondary,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.open_in_new, size: 16, color: palette.sidebarLabelSecondary),
            ],
          ),
        ),
      ),
    );
  }
}
