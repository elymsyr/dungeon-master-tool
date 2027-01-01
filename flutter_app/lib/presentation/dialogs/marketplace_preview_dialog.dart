import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../widgets/moderation_menu.dart';
import '../../data/datasources/remote/moderation_remote_ds.dart';
import '../../application/providers/account_gate.dart';
import '../../application/providers/marketplace_listing_provider.dart';
import '../../application/providers/social_providers.dart';
import '../../core/utils/world_languages.dart';
import '../../domain/entities/marketplace_listing.dart';
import '../l10n/app_localizations.dart';
import '../theme/dm_tool_colors.dart';
import '../widgets/marketplace_listing_tile.dart';
import '../widgets/styled/detail.dart';
import '../widgets/styled/kit.dart';
import '../widgets/supporter_badge.dart';
import '../widgets/styled/reading_text.dart';

/// Marketplace'te bir snapshot'a tıklanınca açılan önizleme + indirme dialog'u.
/// Listing immutable olduğu için "current" snapshot her zaman gösterilir.
class MarketplacePreviewDialog extends ConsumerWidget {
  final MarketplaceListing listing;
  const MarketplacePreviewDialog({super.key, required this.listing});

  static Future<void> show(BuildContext context, {required MarketplaceListing listing}) {
    return showDialog<void>(
      context: context,
      builder: (_) => MarketplacePreviewDialog(listing: listing),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = L10n.of(context)!;
    final palette = Theme.of(context).extension<DmToolColors>()!;
    final downloadState = ref.watch(marketplaceListingNotifierProvider);
    final downloading = downloadState is AsyncLoading;
    // Medya aşaması uzun sürebilir (bir dünyada 30-75 dosya); spinner'ın yanına
    // sayaç koymazsak donmuş görünüyor.
    final mediaProgress = ref.watch(marketplaceDownloadProgressProvider);

    final typeLabel = switch (listing.itemType) {
      'world' => l10n.itemTypeWorld,
      'template' => l10n.itemTypeTemplate,
      'package' => l10n.itemTypePackage,
      'character' => l10n.itemTypeCharacter,
      _ => l10n.itemTypeGeneric,
    };
    final icon = switch (listing.itemType) {
      'world' => Icons.public,
      'template' => Icons.description_outlined,
      'package' => Icons.inventory_2_outlined,
      'character' => Icons.person,
      _ => Icons.folder_outlined,
    };

    final download = downloading
        ? null
        : () async {
                  // Kullanıcı içeriği indirmek hesap ister; resmi katalog
                  // (OfficialPackagesCatalogView) bu yoldan geçmez, o açık.
                  if (!ref.read(hasAccountProvider)) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(l10n.accountRequiredMarketplace),
                      ),
                    );
                    return;
                  }
                  try {
                    final newId = await ref
                        .read(marketplaceListingNotifierProvider.notifier)
                        .downloadAsNewCopy(listing);
                    if (!context.mounted) return;
                    ref.invalidate(marketplaceProvider);
                    Navigator.pop(context);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(l10n.marketplaceDownloadSuccess(newId))),
                    );
                  } catch (e) {
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(l10n.marketplaceDownloadError('$e'))),
                    );
                  }
                };
    final downloadLabel = !downloading
        ? l10n.marketplaceDownload
        : mediaProgress == null
        ? l10n.marketplaceDownloading
        : '${l10n.marketplaceDownloading} '
              '${mediaProgress.done}/${mediaProgress.total}';
    if (palette.isStyled) {
      return StyledDetail(
        art: listingItem(context, listing).art,
        title: listing.title,
        subtitle: Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 6,
          children: [
            StyledCaption('$typeLabel ·'),
            OwnerLink(
              userId: listing.ownerId,
              label: '@${listing.ownerUsername ?? '?'}',
              fontSize: palette.isBook ? 15 : 13,
            ),
            SupporterBadge(userId: listing.ownerId, padding: EdgeInsets.zero),
          ],
        ),
        trailing: ModerationMenuButton(
          target: ReportTarget.listing,
          targetId: listing.id,
          ownerId: listing.ownerId,
          ownerName: listing.ownerUsername,
          title: listing.title,
          iconSize: 22,
        ),
        action: StyledBigButton(
          icon: downloading ? Icons.hourglass_empty : Icons.download,
          label: downloadLabel,
          onTap: download,
        ),
        children: [
          if (listing.description?.isNotEmpty ?? false) ...[
            DetailText(listing.description!),
            const SizedBox(height: 16),
          ],
          if (listing.changelog?.isNotEmpty ?? false) ...[
            StyledSection(l10n.marketplaceWhatsNew),
            DetailText(listing.changelog!),
            const SizedBox(height: 16),
          ],
          _ContentsSection(listing: listing, palette: palette),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (listing.contentRating == 'mature')
                const DetailFact(
                  '18+',
                  icon: Icons.warning_amber_outlined,
                  color: Colors.orange,
                ),
              if (listing.templateName?.isNotEmpty ?? false)
                DetailFact(
                  listing.templateName!,
                  icon: Icons.dashboard_customize_outlined,
                ),
              if (listing.language != null)
                DetailFact(
                  worldLanguageNative(listing.language!),
                  icon: Icons.language,
                ),
              for (final tag in listing.tags) DetailFact('#$tag'),
            ],
          ),
          const SizedBox(height: 14),
          StyledCaption(
            [
              l10n.marketplaceDownloadCount(listing.downloadCount),
              if (listing.sizeBytes > 0)
                '${(listing.sizeBytes / 1024).toStringAsFixed(1)} KB',
              DateFormat.yMMMd(l10n.localeName)
                  .format(listing.createdAt.toLocal()),
            ].join(' · '),
            maxLines: 2,
          ),
        ],
      );
    }

    return ReadingText(child: AlertDialog(
      titlePadding: const EdgeInsets.fromLTRB(24, 20, 16, 0),
      title: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: palette.featureCardAccent, size: 24),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  listing.title,
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 6,
                  children: [
                    Text(
                      '$typeLabel ·',
                      style: TextStyle(fontSize: 11, color: palette.sidebarLabelSecondary),
                    ),
                    OwnerLink(
                      userId: listing.ownerId,
                      label: '@${listing.ownerUsername ?? '?'}',
                    ),
                    SupporterBadge(userId: listing.ownerId, padding: EdgeInsets.zero),
                  ],
                ),
              ],
            ),
          ),
          ReportContentButton(
            target: ReportTarget.listing,
            targetId: listing.id,
            ownerId: listing.ownerId,
            title: listing.title,
          ),
        ],
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (listing.description != null && listing.description!.isNotEmpty) ...[
                Text(
                  listing.description!,
                  style: TextStyle(fontSize: 13, height: 1.4, color: palette.tabText),
                ),
                const SizedBox(height: 12),
              ],
              if (listing.changelog != null && listing.changelog!.isNotEmpty) ...[
                Text(
                  L10n.of(context)!.marketplaceWhatsNew,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: palette.sidebarLabelSecondary,
                  ),
                ),
                const SizedBox(height: 4),
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: palette.featureCardBg,
                    border: Border.all(color: palette.featureCardBorder),
                    borderRadius: palette.chr,
                  ),
                  child: Text(
                    listing.changelog!,
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  if (listing.contentRating == 'mature')
                    _KvPill(
                      icon: Icons.warning_amber_outlined,
                      label: '18+',
                      palette: palette,
                      accent: Colors.orange,
                    ),
                  if (listing.templateName != null &&
                      listing.templateName!.isNotEmpty)
                    _KvPill(
                      icon: Icons.dashboard_customize_outlined,
                      label:
                          '${l10n.marketplaceTemplateLabel}: ${listing.templateName}',
                      palette: palette,
                    ),
                  if (listing.language != null)
                    _KvPill(
                      icon: Icons.language,
                      label: worldLanguageNative(listing.language!),
                      palette: palette,
                    ),
                  for (final tag in listing.tags)
                    _KvPill(label: '#$tag', palette: palette),
                ],
              ),
              const SizedBox(height: 12),
              _ContentsSection(listing: listing, palette: palette),
              _KvRow(
                label: l10n.marketplaceDownloadCount(listing.downloadCount),
                icon: Icons.download_outlined,
                palette: palette,
              ),
              const SizedBox(height: 6),
              _KvRow(
                label: '${(listing.sizeBytes / 1024).toStringAsFixed(1)} KB',
                icon: Icons.sd_storage_outlined,
                palette: palette,
              ),
              const SizedBox(height: 6),
              _KvRow(
                label: DateFormat.yMMMd().add_Hm().format(listing.createdAt.toLocal()),
                icon: Icons.update,
                palette: palette,
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.btnCancel),
        ),
        FilledButton.icon(
          onPressed: download,
          icon: downloading
              ? const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                )
              : const Icon(Icons.download),
          label: Text(downloadLabel),
        ),
      ],
    ));
  }
}

/// Per-category contents breakdown driven by `listing.contentSummary`. Each
/// category is a collapsed (closed) tile showing its count; expanding reveals
/// the entity names (capped, with a "+N more" footer). Renders nothing when
/// the listing carries no summary (old listings / characters).
class _ContentsSection extends StatelessWidget {
  final MarketplaceListing listing;
  final DmToolColors palette;
  const _ContentsSection({required this.listing, required this.palette});

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context)!;
    final summary = listing.contentSummary;

    // Worlds list their imported packages (with marketplace links) instead of
    // every entity. Falls back to the category breakdown when the world has no
    // imported packs (or it's a package/character listing).
    if (listing.itemType == 'world') {
      final packages = summary?['packages'];
      if (packages is List && packages.isNotEmpty) {
        return _PackagesSection(packages: packages, palette: palette);
      }
    }

    final categories = summary?['categories'];
    if (categories is! List || categories.isEmpty) {
      return const SizedBox.shrink();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (palette.isStyled)
          StyledSection(l10n.marketplaceContentsLabel)
        else
        Text(
          l10n.marketplaceContentsLabel,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: palette.sidebarLabelSecondary,
          ),
        ),
        const SizedBox(height: 6),
        Container(
          decoration: BoxDecoration(
            color: palette.featureCardBg,
            border: Border.all(color: palette.featureCardBorder),
            borderRadius: palette.chr,
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              for (final c in categories)
                if (c is Map) _CategoryTile(data: c, palette: palette),
            ],
          ),
        ),
        const SizedBox(height: 12),
      ],
    );
  }
}

/// World contents as a list of imported packages. Each package that is itself
/// published on the marketplace becomes a link that opens its preview dialog
/// (stacked on top); packages not on the marketplace render as plain text.
class _PackagesSection extends ConsumerWidget {
  final List<dynamic> packages;
  final DmToolColors palette;
  const _PackagesSection({required this.packages, required this.palette});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = L10n.of(context)!;
    final byName =
        ref.watch(packageListingsByNameProvider).valueOrNull ?? const {};

    final rows = <Widget>[];
    for (final p in packages) {
      if (p is! Map) continue;
      final name = (p['name'] as String?)?.trim() ?? '';
      if (name.isEmpty) continue;
      rows.add(_PackageRow(
        name: name,
        listing: byName[name.toLowerCase()],
        palette: palette,
      ));
    }
    if (rows.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (palette.isStyled)
          StyledSection(l10n.marketplaceContentsLabel)
        else
        Text(
          l10n.marketplaceContentsLabel,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: palette.sidebarLabelSecondary,
          ),
        ),
        const SizedBox(height: 6),
        Container(
          decoration: BoxDecoration(
            color: palette.featureCardBg,
            border: Border.all(color: palette.featureCardBorder),
            borderRadius: palette.chr,
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(children: rows),
        ),
        const SizedBox(height: 12),
      ],
    );
  }
}

class _PackageRow extends StatelessWidget {
  final String name;
  final MarketplaceListing? listing;
  final DmToolColors palette;
  const _PackageRow({
    required this.name,
    required this.listing,
    required this.palette,
  });

  @override
  Widget build(BuildContext context) {
    final linkable = listing != null;
    final color = linkable ? palette.featureCardAccent : palette.tabActiveText;
    final row = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        children: [
          Icon(Icons.inventory_2_outlined,
              size: 16,
              color: linkable
                  ? palette.featureCardAccent
                  : palette.sidebarLabelSecondary),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              name,
              style: TextStyle(
                  fontSize: 13, fontWeight: FontWeight.w500, color: color),
            ),
          ),
          if (linkable)
            Icon(Icons.open_in_new, size: 14, color: palette.featureCardAccent),
        ],
      ),
    );
    if (!linkable) return row;
    return InkWell(
      onTap: () =>
          MarketplacePreviewDialog.show(context, listing: listing!),
      child: row,
    );
  }
}

class _CategoryTile extends StatelessWidget {
  final Map<dynamic, dynamic> data;
  final DmToolColors palette;
  const _CategoryTile({required this.data, required this.palette});

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context)!;
    final name = (data['name'] as String?) ?? (data['slug'] as String?) ?? '?';
    final count = (data['count'] as num?)?.toInt() ?? 0;
    final names = (data['names'] as List?)?.whereType<String>().toList() ??
        const <String>[];
    final overflow = (data['overflow'] as num?)?.toInt() ?? 0;

    return Theme(
      // Strip the default ExpansionTile dividers so stacked tiles read as one
      // grouped list.
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        tilePadding: const EdgeInsets.symmetric(horizontal: 12),
        childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        title: Text(
          '$name  ($count)',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: palette.tabActiveText,
          ),
        ),
        children: [
          if (names.isNotEmpty)
            Text(
              names.join(' · '),
              style: TextStyle(fontSize: 12, height: 1.4, color: palette.tabText),
            ),
          if (overflow > 0) ...[
            const SizedBox(height: 6),
            Text(
              l10n.marketplaceMoreEntities(overflow),
              style: TextStyle(
                fontSize: 11,
                fontStyle: FontStyle.italic,
                color: palette.sidebarLabelSecondary,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _KvPill extends StatelessWidget {
  final String label;
  final IconData? icon;
  final DmToolColors palette;
  final Color? accent;
  const _KvPill({required this.label, this.icon, required this.palette, this.accent});

  @override
  Widget build(BuildContext context) {
    final color = accent ?? palette.featureCardAccent;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: palette.chr,
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 12, color: color),
            const SizedBox(width: 4),
          ],
          Text(label, style: TextStyle(fontSize: 11, color: color)),
        ],
      ),
    );
  }
}

class _KvRow extends StatelessWidget {
  final String label;
  final IconData icon;
  final DmToolColors palette;
  const _KvRow({required this.label, required this.icon, required this.palette});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 14, color: palette.sidebarLabelSecondary),
        const SizedBox(width: 6),
        Text(label,
            style: TextStyle(fontSize: 12, color: palette.tabText)),
      ],
    );
  }
}
