import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/providers/account_gate.dart';
import '../../application/providers/marketplace_listing_provider.dart';
import '../../core/utils/error_format.dart';
import '../dialogs/publish_snapshot_dialog.dart';
import '../dialogs/share_link_dialog.dart';
import '../l10n/app_localizations.dart';
import '../theme/dm_tool_colors.dart';
import 'account_gated_surface.dart';
import 'my_snapshots_panel.dart';

/// Marketplace controls for a single local item:
///
/// - **Owner controls** ("Share to Marketplace" / manage published snapshots)
///   when the user can publish the item.
/// - **Reader badge** ("Imported from @owner") when the local copy was
///   downloaded from the marketplace.
class MarketplacePanel extends ConsumerStatefulWidget {
  final String itemType;
  final String localId;
  final String title;

  const MarketplacePanel({
    super.key,
    required this.itemType,
    required this.localId,
    required this.title,
  });

  @override
  ConsumerState<MarketplacePanel> createState() => _MarketplacePanelState();
}

class _MarketplacePanelState extends ConsumerState<MarketplacePanel> {
  ({String itemType, String localId}) get _key =>
      (itemType: widget.itemType, localId: widget.localId);

  Future<void> _publishSnapshot() async {
    // Marketplace'e paylaşım hesap ister: listing satırı auth.uid()'e bağlı ve
    // payload bucket'ı `authenticated` politikası altında. Gezinme açık.
    if (!ref.read(hasAccountProvider)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(L10n.of(context)!.accountRequiredMarketplace)),
      );
      return;
    }
    final listing = await showPublishSnapshotDialog(
      context: context,
      itemType: widget.itemType,
      localId: widget.localId,
      defaultTitle: widget.title,
    );
    if (listing != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(L10n.of(context)!.marketplaceSnapshotPublished)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    // O2: a guest used to get `SizedBox.shrink()` here — the marketplace did
    // not exist for them, rather than being one sign-in away.
    return AccountGatedSurface(
      surface: AppSurface.marketplace,
      message: L10n.of(context)!.accountRequiredMarketplace,
      builder: _buildPanel,
    );
  }

  Widget _buildPanel(BuildContext context) {
    final palette = Theme.of(context).extension<DmToolColors>()!;
    final ownedAsync = ref.watch(ownedSnapshotsProvider(_key));
    final sourceAsync = ref.watch(marketplaceSourceProvider(_key));

    // İki provider paralel: nested .when bir tanesi tamamlanırken ötekinin
    // loading state'ini gizliyordu (waterfall stutter). Hata varsa biri
    // yeterli; ikisi de hazır olana kadar progress.
    final ownedErr = ownedAsync.error;
    if (ownedErr != null) {
      return Text(
        isOfflineError(ownedErr)
            ? "You're offline — check your internet connection."
            : L10n.of(context)!.marketplaceErrorPrefix('$ownedErr'),
        style: TextStyle(fontSize: 11, color: palette.dangerBtnBg),
      );
    }
    final sourceErr = sourceAsync.error;
    if (sourceErr != null) {
      return Text(
        isOfflineError(sourceErr)
            ? "You're offline — check your internet connection."
            : L10n.of(context)!.marketplaceErrorPrefix('$sourceErr'),
        style: TextStyle(fontSize: 11, color: palette.dangerBtnBg),
      );
    }
    if (!ownedAsync.hasValue || !sourceAsync.hasValue) {
      return const SizedBox(
        height: 36,
        child: Center(child: LinearProgressIndicator()),
      );
    }
    final owned = ownedAsync.value!;
    final source = sourceAsync.value;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: palette.featureCardBg,
        border: Border.all(color: palette.featureCardBorder),
        borderRadius: palette.cbr,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _OwnerSection(
            hasPublished: owned.isNotEmpty,
            onPublish: _publishSnapshot,
            onShareLink: () => shareItemLink(
              context,
              ref,
              itemType: widget.itemType,
              localId: widget.localId,
              title: widget.title,
            ),
            palette: palette,
          ),
          if (owned.isNotEmpty) ...[
            const SizedBox(height: 8),
            MySnapshotsPanel(
              itemType: widget.itemType,
              localId: widget.localId,
            ),
          ],
          if (source != null) ...[
            const SizedBox(height: 10),
            Divider(height: 1, color: palette.featureCardBorder),
            const SizedBox(height: 10),
            _ReaderBadge(
              ownerUsername: source.ownerUsername,
              palette: palette,
            ),
          ],
        ],
      ),
    );
  }
}

class _OwnerSection extends StatelessWidget {
  final bool hasPublished;
  final VoidCallback onPublish;
  final VoidCallback onShareLink;
  final DmToolColors palette;

  const _OwnerSection({
    required this.hasPublished,
    required this.onPublish,
    required this.onShareLink,
    required this.palette,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context)!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(
              hasPublished
                  ? Icons.cloud_done_outlined
                  : Icons.cloud_upload_outlined,
              size: 18,
              color: palette.featureCardAccent,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                hasPublished
                    ? l10n.marketplaceOwnerPublished
                    : l10n.marketplaceOwnerNotShared,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: palette.tabActiveText,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Wrap(
          alignment: WrapAlignment.end,
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed: onShareLink,
              icon: const Icon(Icons.link, size: 14),
              label: Text(
                l10n.shareLinkButton,
                style: const TextStyle(
                    fontSize: 12, fontWeight: FontWeight.w600),
              ),
              style: OutlinedButton.styleFrom(
                foregroundColor: palette.featureCardAccent,
                side: BorderSide(color: palette.featureCardAccent),
                padding: const EdgeInsets.symmetric(
                    horizontal: 12, vertical: 6),
                minimumSize: const Size(0, 30),
                shape: RoundedRectangleBorder(borderRadius: palette.cbr),
              ),
            ),
            FilledButton.icon(
              onPressed: onPublish,
              icon: const Icon(Icons.add, size: 14),
              label: Text(
                hasPublished
                    ? l10n.marketplacePublishSnapshotButton
                    : l10n.marketplaceShareButton,
                style: const TextStyle(
                    fontSize: 12, fontWeight: FontWeight.w600),
              ),
              style: FilledButton.styleFrom(
                backgroundColor: palette.featureCardAccent,
                padding: const EdgeInsets.symmetric(
                    horizontal: 12, vertical: 6),
                minimumSize: const Size(0, 30),
                shape: RoundedRectangleBorder(borderRadius: palette.cbr),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _ReaderBadge extends StatelessWidget {
  final String? ownerUsername;
  final DmToolColors palette;

  const _ReaderBadge({
    required this.ownerUsername,
    required this.palette,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context)!;
    return Row(
      children: [
        Icon(Icons.cloud_download_outlined,
            size: 16, color: palette.sidebarLabelSecondary),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            ownerUsername != null
                ? l10n.marketplaceImportedFromBy(ownerUsername!)
                : l10n.marketplaceImportedFromGeneric,
            style: TextStyle(
              fontSize: 12,
              color: palette.sidebarLabelSecondary,
            ),
          ),
        ),
      ],
    );
  }
}
