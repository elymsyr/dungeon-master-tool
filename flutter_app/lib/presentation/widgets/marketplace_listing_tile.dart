import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../core/utils/world_languages.dart';
import '../../domain/entities/marketplace_listing.dart';
import '../l10n/app_localizations.dart';
import '../theme/dm_tool_colors.dart';
import 'listing_banner_card.dart' show iconForListingType, labelForListingType;
import 'metadata_list_tile.dart';
import 'moderation_menu.dart';
import 'styled/kit.dart';
import 'styled/library.dart';
import 'supporter_badge.dart';

/// A listing as an item of a [StyledShelf].
LibraryItem listingItem(
  BuildContext context,
  MarketplaceListing listing, {
  VoidCallback? onTap,
  VoidCallback? onDelete,
  bool showOwner = true,
}) {
  final l10n = L10n.of(context)!;
  Uint8List? cover;
  final b64 = listing.coverImageB64;
  if (b64 != null && b64.isNotEmpty) {
    cover = _covers[listing.id] ??= _decode(b64);
  }
  return LibraryItem(
    title: listing.title,
    subtitle: [
      labelForListingType(l10n, listing.itemType),
      if (showOwner) '@${listing.ownerUsername ?? '?'}',
      l10n.marketplaceDownloadCount(listing.downloadCount),
    ].join(' · '),
    note: listing.unlisted ? l10n.shareLinkOnlyBadge : null,
    description: listing.description ?? '',
    art: ArtSource(bytes: cover, icon: iconForListingType(listing.itemType)),
    badges: [if (_isMature(listing)) const _MatureBadge()],
    onOpen: onTap ?? () {},
    actions: [
      if (showOwner)
        StyledAction(
          Icons.person_outline,
          '@${listing.ownerUsername ?? '?'}',
          () => context.push('/profile/${listing.ownerId}'),
        ),
      if (onDelete != null)
        StyledAction(
          Icons.delete_outline,
          l10n.listingDeleteAction,
          onDelete,
          danger: true,
        ),
    ],
  );
}

/// Decoded covers, so a rebuild hands the image cache the same bytes.
final _covers = <String, Uint8List?>{};

Uint8List? _decode(String b64) {
  try {
    return base64Decode(b64);
  } catch (_) {
    return null;
  }
}

/// Renders a marketplace [MarketplaceListing] using the SAME widget the item
/// uses in its native hub list, so a published world/package/character looks
/// identical to how it appears in the Worlds/Packages/Characters tabs, and a
/// template matches the Templates tab row.
///
/// - world / package / character → [MetadataListTile] (topBanner), the exact
///   tile the hub tabs use. Cover comes from the listing's base64 blob.
/// - template → the Templates tab's plain icon row (no cover).
///
/// Marketplace-only metadata (owner handle, publish date, download count) is
/// folded into the subtitle line so it stays visible without breaking the
/// native visual. Soundpacks are NOT handled here — they render through the
/// shared `SoundpackCatalogView` in both surfaces already.
class MarketplaceListingTile extends StatelessWidget {
  final MarketplaceListing listing;
  final VoidCallback? onTap;

  /// Owner-only delete action. When non-null an overflow menu replaces the
  /// inert trailing slot.
  final VoidCallback? onDelete;

  const MarketplaceListingTile({
    super.key,
    required this.listing,
    this.onTap,
    this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final palette = Theme.of(context).extension<DmToolColors>()!;
    if (listing.itemType == 'template') {
      return _TemplateRow(
        listing: listing,
        palette: palette,
        onTap: onTap,
        onDelete: onDelete,
      );
    }
    return _BannerTile(
      listing: listing,
      palette: palette,
      onTap: onTap,
      onDelete: onDelete,
    );
  }
}

/// Template (when present) / date / download line; the owner is drawn next to
/// it as a link ([_Owner]).
String _metaLine(MarketplaceListing listing) {
  final date = DateFormat.yMMMd().format(listing.createdAt.toLocal());
  final template = listing.templateName;
  final prefix = (template != null && template.isNotEmpty) ? '$template · ' : '';
  return '· $prefix$date · ↓${listing.downloadCount}';
}

/// Rozet + tıklanınca profili açan yayıncı adı.
class _Owner extends StatelessWidget {
  final MarketplaceListing listing;
  const _Owner(this.listing);

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SupporterBadge(
          userId: listing.ownerId,
          padding: const EdgeInsets.only(right: 4),
        ),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 140),
          child: OwnerLink(
            userId: listing.ownerId,
            label: '@${listing.ownerUsername ?? 'unknown'}',
          ),
        ),
      ],
    );
  }
}

List<String> _tagList(MarketplaceListing listing) {
  return [
    if (listing.language != null) worldLanguageNative(listing.language!),
    ...listing.tags,
  ];
}

bool _isMature(MarketplaceListing listing) =>
    listing.contentRating == 'mature';

class _BannerTile extends StatelessWidget {
  final MarketplaceListing listing;
  final DmToolColors palette;
  final VoidCallback? onTap;
  final VoidCallback? onDelete;

  const _BannerTile({
    required this.listing,
    required this.palette,
    required this.onTap,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context)!;
    return InkWell(
      borderRadius: palette.br,
      onTap: onTap,
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: palette.featureCardBg,
          borderRadius: palette.br,
          border: Border.all(color: palette.featureCardBorder),
        ),
        child: MetadataListTile(
          icon: iconForListingType(listing.itemType),
          name: listing.title,
          subtitle: _metaLine(listing),
          subtitleLeading: _Owner(listing),
          description: listing.description ?? '',
          tags: _tagList(listing),
          coverImagePath: '',
          coverImageB64: listing.coverImageB64,
          isSelected: false,
          palette: palette,
          layout: MetadataTileLayout.topBanner,
          topLeftOverlay: [
            _TypeBadge(
              label: labelForListingType(l10n, listing.itemType),
              palette: palette,
            ),
            if (_isMature(listing))
              const _MatureBadge(),
          ],
          // No per-item settings in the marketplace — owner overflow menu when
          // deletable, otherwise a "Get" button (opens the preview dialog).
          trailingControl: onDelete != null
              ? _OwnerMenu(onDelete: onDelete!)
              : _GetButton(onPressed: onTap),
          onSettings: () {},
        ),
      ),
    );
  }
}

/// Mirrors the Templates tab `_TemplateTile` row (icon + text, no cover) so a
/// published template looks the same in the marketplace.
class _TemplateRow extends StatelessWidget {
  final MarketplaceListing listing;
  final DmToolColors palette;
  final VoidCallback? onTap;
  final VoidCallback? onDelete;

  const _TemplateRow({
    required this.listing,
    required this.palette,
    required this.onTap,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final tags = _tagList(listing);
    return InkWell(
      borderRadius: palette.br,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: palette.featureCardBg,
          borderRadius: palette.br,
          border: Border.all(color: palette.featureCardBorder),
        ),
        child: Row(
          children: [
            Icon(Icons.description,
                color: palette.featureCardAccent, size: 28),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    listing.title,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: palette.tabActiveText,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      _Owner(listing),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          _metaLine(listing),
                          style: TextStyle(
                            fontSize: 11,
                            color: palette.sidebarLabelSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if ((listing.description ?? '').isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      listing.description!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        color: palette.sidebarLabelSecondary,
                      ),
                    ),
                  ],
                  if (tags.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 4,
                      runSpacing: 2,
                      children: tags
                          .take(5)
                          .map((t) => Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 6, vertical: 1),
                                decoration: BoxDecoration(
                                  color: palette.sidebarFilterBg,
                                  borderRadius: palette.chr,
                                ),
                                child: Text(t,
                                    style: TextStyle(
                                        fontSize: 9, color: palette.tabText)),
                              ))
                          .toList(),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            if (onDelete != null)
              _OwnerMenu(onDelete: onDelete!)
            else
              _GetButton(onPressed: onTap),
          ],
        ),
      ),
    );
  }
}

/// Compact "Get" action shown on browse cards (mirrors the soundpack catalog's
/// trailing Get button). Opens the preview dialog via the tile's [onPressed].
class _GetButton extends StatelessWidget {
  final VoidCallback? onPressed;
  const _GetButton({required this.onPressed});

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context)!;
    final palette = Theme.of(context).extension<DmToolColors>()!;
    return FilledButton(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: palette.featureCardAccent,
        foregroundColor: Colors.white,
        visualDensity: VisualDensity.compact,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
      ),
      child: Text(l10n.marketplaceGet),
    );
  }
}

class _TypeBadge extends StatelessWidget {
  final String label;
  final DmToolColors palette;
  const _TypeBadge({required this.label, required this.palette});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: palette.featureCardAccent.withValues(alpha: 0.15),
        borderRadius: palette.br,
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w600,
          color: palette.featureCardAccent,
        ),
      ),
    );
  }
}

class _OwnerMenu extends StatelessWidget {
  final VoidCallback onDelete;
  const _OwnerMenu({required this.onDelete});

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context)!;
    return PopupMenuButton<String>(
      icon: const Icon(Icons.more_vert, size: 18),
      tooltip: L10n.of(context)!.sessionActions,
      onSelected: (v) {
        if (v == 'delete') onDelete();
      },
      itemBuilder: (_) => [
        PopupMenuItem(value: 'delete', child: Text(l10n.listingDeleteAction)),
      ],
    );
  }
}

class _MatureBadge extends StatelessWidget {
  const _MatureBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: Colors.orange.withValues(alpha: 0.85),
        borderRadius: context.dmRadius(4),
      ),
      child: const Text(
        '18+',
        style: TextStyle(
          fontSize: 9,
          fontWeight: FontWeight.w700,
          color: Colors.white,
        ),
      ),
    );
  }
}
