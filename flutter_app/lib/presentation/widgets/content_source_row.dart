import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/providers/marketplace_listing_provider.dart';
import '../../data/datasources/remote/moderation_remote_ds.dart';
import '../l10n/app_localizations.dart';
import '../theme/dm_tool_colors.dart';
import 'moderation_menu.dart';

/// Mağazadan indirilmiş yerel kopyanın altında "kimden geldi" satırı: ada
/// tıklayınca profil açılır, menüden içerik şikâyet edilir ya da kullanıcı
/// engellenir. İndirilmemiş içerikte yer kaplamaz.
class ContentSourceRow extends ConsumerWidget {
  final String itemType;
  final String localId;
  final EdgeInsetsGeometry padding;

  const ContentSourceRow({
    super.key,
    required this.itemType,
    required this.localId,
    this.padding = const EdgeInsets.only(top: 12),
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final source = ref
        .watch(contentOwnerProvider((itemType: itemType, localId: localId)))
        .valueOrNull;
    if (source == null) return const SizedBox.shrink();
    final l10n = L10n.of(context)!;
    final palette = Theme.of(context).extension<DmToolColors>()!;
    final ownerId = source.ownerId;
    final name = source.ownerUsername;

    return Padding(
      padding: padding,
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
        constraints: const BoxConstraints(minHeight: 48),
        decoration: BoxDecoration(
          color: palette.featureCardBg,
          border: Border.all(color: palette.featureCardBorder),
          borderRadius: palette.cbr,
        ),
        child: Row(
          children: [
            Icon(Icons.cloud_download_outlined,
                size: 16, color: palette.sidebarLabelSecondary),
            const SizedBox(width: 8),
            Expanded(
              child: Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 6,
                children: [
                  Text(
                    l10n.marketplaceImportedFromGeneric,
                    style: TextStyle(
                        fontSize: 12, color: palette.sidebarLabelSecondary),
                  ),
                  if (ownerId != null && name != null)
                    OwnerLink(userId: ownerId, label: '@$name', fontSize: 12),
                ],
              ),
            ),
            if (ownerId != null)
              ModerationMenuButton(
                target: ReportTarget.listing,
                targetId: source.listingId,
                ownerId: ownerId,
                ownerName: name,
                title: source.title,
              ),
          ],
        ),
      ),
    );
  }
}
