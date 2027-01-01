import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../data/datasources/remote/moderation_remote_ds.dart';
import '../../core/utils/world_languages.dart';
import '../../domain/entities/game_listing.dart';
import '../../domain/entities/marketplace_listing.dart';
import '../l10n/app_localizations.dart';
import '../theme/dm_tool_colors.dart';
import 'moderation_menu.dart';
import 'styled/kit.dart';
import 'supporter_badge.dart';
import 'banner_metrics.dart';

/// Hub `MetadataListTile.topBanner` desenine paralel — marketplace ve game
/// listings kartları artık her yerde aynı banner yapıyı kullanır.
///
/// Üç varyant:
///   - `.marketplace(...)`  full listing + edit/delete aksiyonları
///   - `.game(...)`         full game listing + owner aksiyonları
///   - `.compact(...)`      post attachment için kompakt satır
class ListingBannerCard extends StatelessWidget {
  /// `full` mod için:
  final MarketplaceListing? marketplaceListing;
  final GameListing? gameListing;

  /// Her iki varyant için ortak aksiyonlar.
  final VoidCallback? onTap;
  final VoidCallback? onDelete;

  /// Sadece game listing owner akışları için:
  final VoidCallback? onEdit;
  final VoidCallback? onClose;

  /// Compact mod alanları.
  final VoidCallback? onClear;
  final String? compactTitle;
  final String? compactItemType; // 'world' | 'template' | 'package' | 'character' | 'gameListing'
  final String? compactSystem;

  final _Variant _variant;

  const ListingBannerCard.marketplace({
    super.key,
    required MarketplaceListing listing,
    this.onTap,
    this.onDelete,
  })  : _variant = _Variant.marketplaceFull,
        marketplaceListing = listing,
        gameListing = null,
        onEdit = null,
        onClose = null,
        onClear = null,
        compactTitle = null,
        compactItemType = null,
        compactSystem = null;

  const ListingBannerCard.game({
    super.key,
    required GameListing listing,
    this.onTap,
    this.onEdit,
    this.onClose,
    this.onDelete,
  })  : _variant = _Variant.gameFull,
        marketplaceListing = null,
        gameListing = listing,
        onClear = null,
        compactTitle = null,
        compactItemType = null,
        compactSystem = null;

  const ListingBannerCard.compact({
    super.key,
    required String title,
    required String itemType,
    String? system,
    this.onTap,
    this.onClear,
  })  : _variant = _Variant.compact,
        marketplaceListing = null,
        gameListing = null,
        onEdit = null,
        onDelete = null,
        onClose = null,
        compactTitle = title,
        compactItemType = itemType,
        compactSystem = system;

  @override
  Widget build(BuildContext context) {
    return switch (_variant) {
      _Variant.marketplaceFull => _MarketplaceFullCard(
          listing: marketplaceListing!,
          onTap: onTap,
          onDelete: onDelete,
        ),
      _Variant.gameFull => _GameFullCard(
          listing: gameListing!,
          onTap: onTap,
          onEdit: onEdit,
          onClose: onClose,
          onDelete: onDelete,
        ),
      _Variant.compact => _CompactAttachmentCard(
          title: compactTitle!,
          itemType: compactItemType!,
          system: compactSystem,
          onTap: onTap,
          onClear: onClear,
        ),
    };
  }
}

enum _Variant { marketplaceFull, gameFull, compact }

// ── Shared helpers ──────────────────────────────────────────────────

/// Kapaksız kartlarda hub sekmelerindeki simgenin aynısı çıkar.
IconData iconForListingType(String itemType) => switch (itemType) {
      'world' => Icons.public,
      'template' => Icons.description,
      'package' => Icons.inventory_2,
      'character' => Icons.person,
      'soundpack' => Icons.music_note,
      'gameListing' => Icons.groups_outlined,
      _ => Icons.folder_outlined,
    };

String labelForListingType(L10n l10n, String itemType) => switch (itemType) {
      'world' => l10n.itemTypeWorld,
      'template' => l10n.itemTypeTemplate,
      'package' => l10n.itemTypePackage,
      'character' => l10n.itemTypeCharacter,
      'soundpack' => l10n.itemTypeSoundpack,
      _ => l10n.itemTypeGeneric,
    };

Widget _bannerCover({
  required IconData icon,
  required DmToolColors palette,
  String? coverImageB64,
}) {
  Uint8List? bytes;
  if (coverImageB64 != null && coverImageB64.isNotEmpty) {
    try {
      bytes = base64Decode(coverImageB64);
    } catch (_) {
      bytes = null;
    }
  }
  return AspectRatio(
    aspectRatio: kBannerCoverAspect,
    child: Container(
      decoration: BoxDecoration(
        color: palette.featureCardBg,
        border: Border(bottom: BorderSide(color: palette.featureCardBorder)),
      ),
      alignment: Alignment.center,
      clipBehavior: Clip.antiAlias,
      child: bytes != null
          ? Image.memory(
              bytes,
              fit: BoxFit.cover,
              width: double.infinity,
              height: double.infinity,
              cacheWidth: kBannerCoverCacheWidth,
              errorBuilder: (_, _, _) => Icon(
                icon,
                size: 48,
                color: palette.featureCardAccent,
              ),
            )
          : Icon(
              icon,
              size: 48,
              color: palette.featureCardAccent,
            ),
    ),
  );
}

Widget _chip({
  required String label,
  IconData? icon,
  required DmToolColors palette,
}) {
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: palette.featureCardBg,
      borderRadius: palette.cbr,
      border: Border.all(color: palette.featureCardBorder),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 11, color: palette.sidebarLabelSecondary),
          const SizedBox(width: 3),
        ],
        Text(label, style: TextStyle(fontSize: 10, color: palette.tabText)),
      ],
    ),
  );
}

Widget _outerShell({
  required DmToolColors palette,
  required VoidCallback? onTap,
  required Widget child,
}) {
  return Container(
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      color: palette.featureCardBg,
      borderRadius: palette.cbr,
      border: Border.all(color: palette.featureCardBorder),
    ),
    child: Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: child,
      ),
    ),
  );
}

// ── Marketplace full card ──────────────────────────────────────────

class _MarketplaceFullCard extends StatelessWidget {
  final MarketplaceListing listing;
  final VoidCallback? onTap;
  final VoidCallback? onDelete;

  const _MarketplaceFullCard({
    required this.listing,
    this.onTap,
    this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context)!;
    final palette = Theme.of(context).extension<DmToolColors>()!;
    final ownerName = listing.ownerUsername ?? 'unknown';
    final hasActions = onDelete != null;

    return _outerShell(
      palette: palette,
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _bannerCover(
            icon: iconForListingType(listing.itemType),
            palette: palette,
            coverImageB64: listing.coverImageB64,
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        listing.title,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: palette.tabActiveText,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: palette.featureCardAccent.withValues(alpha: 0.15),
                        borderRadius: palette.br,
                      ),
                      child: Text(
                        labelForListingType(l10n, listing.itemType),
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: palette.featureCardAccent,
                        ),
                      ),
                    ),
                    if (hasActions) ...[
                      const SizedBox(width: 4),
                      _OwnerMenuButton(onDelete: onDelete),
                    ],
                  ],
                ),
                if (listing.description != null && listing.description!.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: Text(
                      listing.description!,
                      style: TextStyle(fontSize: 12, color: palette.tabText),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Row(
                        children: [
                          Flexible(
                            child: InkWell(
                              onTap: () =>
                                  context.push('/profile/${listing.ownerId}'),
                              child: Text(
                                '@$ownerName',
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11,
                                  color: palette.featureCardAccent,
                                ),
                              ),
                            ),
                          ),
                          SupporterBadge(userId: listing.ownerId),
                          Text(' · ',
                              style: TextStyle(
                                  fontSize: 11,
                                  color: palette.sidebarLabelSecondary)),
                          Text(
                            DateFormat.yMMMd()
                                .format(listing.createdAt.toLocal()),
                            style: TextStyle(
                                fontSize: 11,
                                color: palette.sidebarLabelSecondary),
                          ),
                          Text(' · ',
                              style: TextStyle(
                                  fontSize: 11,
                                  color: palette.sidebarLabelSecondary)),
                          Icon(Icons.download_outlined,
                              size: 12, color: palette.sidebarLabelSecondary),
                          const SizedBox(width: 2),
                          Text(
                            '${listing.downloadCount}',
                            style: TextStyle(
                                fontSize: 11,
                                color: palette.sidebarLabelSecondary),
                          ),
                        ],
                      ),
                    ),
                    if (listing.language != null || listing.tags.isNotEmpty) ...[
                      const SizedBox(width: 8),
                      Flexible(
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: Wrap(
                            alignment: WrapAlignment.end,
                            spacing: 4,
                            runSpacing: 4,
                            children: [
                              if (listing.language != null)
                                _chip(
                                  label: worldLanguageNative(listing.language!),
                                  icon: Icons.language,
                                  palette: palette,
                                ),
                              for (final tag in listing.tags.take(3))
                                _chip(label: '#$tag', palette: palette),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ── Game listing full card ──────────────────────────────────────────

class _GameFullCard extends StatelessWidget {
  final GameListing listing;
  final VoidCallback? onTap;
  final VoidCallback? onEdit;
  final VoidCallback? onClose;
  final VoidCallback? onDelete;

  const _GameFullCard({
    required this.listing,
    this.onTap,
    this.onEdit,
    this.onClose,
    this.onDelete,
  });

  /// A notice on the tavern board: when, for whom, and the chairs left.
  Widget _styled(
      BuildContext context, L10n l10n, DmToolColors p, bool hasActions) {
    final total = listing.seatsTotal;
    final free = total == null ? 0 : total - listing.seatsFilled;
    final tags = [
      if (listing.gameLanguage != null)
        worldLanguageNative(listing.gameLanguage!),
      ...listing.tags.take(4),
    ];
    return Material(
      color: p.isBook ? Colors.transparent : p.featureCardBg,
      borderRadius: p.isBook ? null : p.cbr,
      clipBehavior: p.isBook ? Clip.none : Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: p.isBook
              ? const EdgeInsets.symmetric(vertical: 16)
              : const EdgeInsets.fromLTRB(16, 14, 8, 16),
          decoration: BoxDecoration(
            border: p.isBook
                ? Border(bottom: BorderSide(color: p.sidebarDivider))
                : null,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        StyledTitle(listing.title, size: p.isBook ? 24 : 19),
                        const SizedBox(height: 3),
                        StyledCaption(
                          [?listing.schedule, ?listing.system].join(' · '),
                          color: p.accentInk,
                          strong: true,
                          maxLines: 2,
                        ),
                      ],
                    ),
                  ),
                  if (hasActions)
                    _OwnerMenuButton(
                      onEdit: onEdit,
                      onClose: listing.isOpen ? onClose : null,
                      onDelete: onDelete,
                    )
                  else
                    ModerationMenuButton(
                      target: ReportTarget.gameListing,
                      targetId: listing.id,
                      ownerId: listing.ownerId,
                      ownerName: listing.ownerUsername,
                    ),
                ],
              ),
              if (listing.description?.isNotEmpty ?? false)
                Padding(
                  padding: const EdgeInsets.only(top: 8, right: 8),
                  child: Text(
                    listing.description!,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: p.isBook ? 16.5 : 14.5,
                      height: 1.4,
                      color: p.tabActiveText,
                    ),
                  ),
                ),
              if (tags.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: StyledCaption(tags.join(' · '), maxLines: 2),
                ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        Flexible(
                          child: OwnerLink(
                            userId: listing.ownerId,
                            label: '@${listing.ownerUsername ?? '?'}',
                            fontSize: p.isBook ? 15 : 13,
                          ),
                        ),
                        SupporterBadge(userId: listing.ownerId),
                      ],
                    ),
                  ),
                  if (!listing.isOpen)
                    StyledCaption(l10n.listingClosedBadge, strong: true)
                  else if (total != null) ...[
                    for (var i = 0; i < total && total <= 8; i++)
                      Padding(
                        padding: const EdgeInsets.only(right: 2),
                        child: Icon(
                          i < listing.seatsFilled
                              ? Icons.person
                              : Icons.person_outline,
                          size: 18,
                          color: i < listing.seatsFilled
                              ? p.sidebarLabelSecondary
                              : p.accentInk,
                        ),
                      ),
                    const SizedBox(width: 6),
                    StyledCaption(
                      free > 0 ? l10n.seatsFree('$free') : l10n.seatsFull,
                      strong: true,
                      color: free > 0 ? p.tabActiveText : null,
                    ),
                    const SizedBox(width: 8),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context)!;
    final palette = Theme.of(context).extension<DmToolColors>()!;
    final hasActions = onEdit != null || onClose != null || onDelete != null;
    final ownerName = listing.ownerUsername ?? 'unknown';
    if (palette.isStyled) return _styled(context, l10n, palette, hasActions);

    return _outerShell(
      palette: palette,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    listing.title,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: palette.tabActiveText,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (!listing.isOpen)
                  _chip(
                    label: l10n.listingClosedBadge,
                    palette: palette,
                  ),
                if (hasActions) ...[
                  const SizedBox(width: 4),
                  _OwnerMenuButton(
                    onEdit: onEdit,
                    onClose: listing.isOpen ? onClose : null,
                    onDelete: onDelete,
                  ),
                ] else
                  SizedBox(
                    height: 24,
                    child: ModerationMenuButton(
                      target: ReportTarget.gameListing,
                      targetId: listing.id,
                      ownerId: listing.ownerId,
                      ownerName: listing.ownerUsername,
                    ),
                  ),
              ],
            ),
                if (listing.description != null && listing.description!.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: Text(
                      listing.description!,
                      style: TextStyle(fontSize: 12, color: palette.tabText),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
                if (listing.gameLanguage != null || listing.tags.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 4,
                    runSpacing: 4,
                    children: [
                      if (listing.gameLanguage != null)
                        _chip(
                          label: worldLanguageNative(listing.gameLanguage!),
                          icon: Icons.language,
                          palette: palette,
                        ),
                      for (final t in listing.tags.take(4))
                        _chip(label: '#$t', palette: palette),
                    ],
                  ),
                ],
                const SizedBox(height: 10),
                Row(
                  children: [
                    InkWell(
                      onTap: () => context.push('/profile/${listing.ownerId}'),
                      child: Text(
                        '@$ownerName',
                        style: TextStyle(
                          fontSize: 11,
                          color: palette.featureCardAccent,
                        ),
                      ),
                    ),
                    SupporterBadge(userId: listing.ownerId),
                    const SizedBox(width: 10),
                    if (listing.seatsTotal != null) ...[
                      Icon(Icons.event_seat_outlined,
                          size: 13, color: palette.sidebarLabelSecondary),
                      const SizedBox(width: 4),
                      Text(
                        '${listing.seatsFilled}/${listing.seatsTotal}',
                        style: TextStyle(
                            fontSize: 11, color: palette.sidebarLabelSecondary),
                      ),
                      const SizedBox(width: 10),
                    ],
                    if (listing.schedule != null) ...[
                      Icon(Icons.schedule,
                          size: 13, color: palette.sidebarLabelSecondary),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          listing.schedule!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 11, color: palette.sidebarLabelSecondary),
                        ),
                      ),
                      const SizedBox(width: 10),
                    ],
                    Text(
                      DateFormat.yMMMd().format(listing.createdAt.toLocal()),
                      style: TextStyle(
                          fontSize: 11, color: palette.sidebarLabelSecondary),
                    ),
                  ],
                ),
              ],
            ),
          ),
    );
  }
}

// ── Compact attachment (post body) ──────────────────────────────────

class _CompactAttachmentCard extends StatelessWidget {
  final String title;
  final String itemType;
  final String? system;
  final VoidCallback? onTap;
  final VoidCallback? onClear;

  const _CompactAttachmentCard({
    required this.title,
    required this.itemType,
    this.system,
    this.onTap,
    this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    final palette = Theme.of(context).extension<DmToolColors>()!;
    if (palette.isStyled) {
      final p = palette;
      final type = itemType == 'gameListing'
          ? (system ?? '')
          : labelForListingType(L10n.of(context)!, itemType);
      return Material(
        color: p.isBook ? Colors.transparent : p.sidebarFilterBg,
        shape: RoundedRectangleBorder(
          borderRadius: p.r(10),
          side: p.isBook
              ? BorderSide(color: p.sidebarDivider)
              : BorderSide.none,
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 10, 6, 10),
            child: Row(
              children: [
                StyledPlate(
                  ArtSource(icon: iconForListingType(itemType)),
                  width: 46,
                  height: 46,
                  radius: 8,
                  iconSize: 22,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      StyledTitle(title,
                          size: p.isBook ? 18 : 15, maxLines: 1),
                      if (type.isNotEmpty) StyledCaption(type),
                    ],
                  ),
                ),
                if (onClear != null)
                  IconButton(
                    icon: const Icon(Icons.close, size: 20),
                    onPressed: onClear,
                  )
                else
                  Icon(Icons.chevron_right, color: p.sidebarLabelSecondary),
              ],
            ),
          ),
        ),
      );
    }
    return InkWell(
      borderRadius: palette.cbr,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: palette.featureCardBg,
          borderRadius: palette.cbr,
          border: Border.all(color: palette.featureCardBorder),
        ),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: palette.featureCardAccent.withValues(alpha: 0.12),
                borderRadius: palette.cbr,
              ),
              child: Icon(
                iconForListingType(itemType),
                size: 18,
                color: palette.featureCardAccent,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: palette.tabActiveText,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (system != null && system!.isNotEmpty)
                    Text(
                      system!,
                      style: TextStyle(
                        fontSize: 11,
                        color: palette.sidebarLabelSecondary,
                      ),
                    ),
                ],
              ),
            ),
            Icon(Icons.chevron_right, size: 18, color: palette.sidebarLabelSecondary),
          ],
        ),
      ),
    );
  }
}

// ── Owner kebab menu ────────────────────────────────────────────────

class _OwnerMenuButton extends StatelessWidget {
  final VoidCallback? onEdit;
  final VoidCallback? onClose;
  final VoidCallback? onDelete;

  const _OwnerMenuButton({this.onEdit, this.onClose, this.onDelete});

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context)!;
    return PopupMenuButton<String>(
      icon: const Icon(Icons.more_vert, size: 18),
      tooltip: L10n.of(context)!.sessionActions,
      onSelected: (v) {
        switch (v) {
          case 'edit':
            onEdit?.call();
          case 'close':
            onClose?.call();
          case 'delete':
            onDelete?.call();
        }
      },
      itemBuilder: (_) => [
        if (onEdit != null)
          PopupMenuItem(value: 'edit', child: Text(l10n.btnEdit)),
        if (onClose != null)
          PopupMenuItem(value: 'close', child: Text(l10n.listingCloseAction)),
        if (onDelete != null)
          PopupMenuItem(value: 'delete', child: Text(l10n.listingDeleteAction)),
      ],
    );
  }
}
