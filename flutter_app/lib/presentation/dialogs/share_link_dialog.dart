import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/providers/account_gate.dart';
import '../../application/providers/marketplace_listing_provider.dart';
import '../../core/config/share_link.dart';
import '../../core/utils/error_format.dart';
import '../l10n/app_localizations.dart';
import 'publish_snapshot_dialog.dart';

/// Item'ın sabit linkini verir; henüz yayında değilse önce yayınlatır.
Future<void> shareItemLink(
  BuildContext context,
  WidgetRef ref, {
  required String itemType,
  required String localId,
  required String title,
}) async {
  final l10n = L10n.of(context)!;
  final messenger = ScaffoldMessenger.of(context);
  if (!ref.read(hasAccountProvider)) {
    messenger.showSnackBar(
      SnackBar(content: Text(l10n.accountRequiredMarketplace)),
    );
    return;
  }
  try {
    final owned = await ref.read(
      ownedSnapshotsProvider((itemType: itemType, localId: localId)).future,
    );
    if (!context.mounted) return;
    // Liste en yeniden eskiye.
    final listing =
        owned.firstOrNull ??
        await showPublishSnapshotDialog(
          context: context,
          itemType: itemType,
          localId: localId,
          defaultTitle: title,
        );
    if (listing == null || !context.mounted) return;
    final code = await ref
        .read(marketplaceListingsRemoteDsProvider)
        .upsertShareLink(
          itemType: itemType,
          localId: localId,
          listingId: listing.id,
        );
    if (code == null || !context.mounted) return;
    await showShareLinkDialog(context, shareLinkUrl(code));
  } catch (e) {
    messenger.showSnackBar(
      SnackBar(content: Text(l10n.marketplaceErrorPrefix(formatError(e)))),
    );
  }
}

Future<void> showShareLinkDialog(BuildContext context, String url) {
  final l10n = L10n.of(context)!;
  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(l10n.shareLinkTitle),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SelectableText(url, style: const TextStyle(fontSize: 14)),
            const SizedBox(height: 12),
            Text(l10n.shareLinkHint, style: const TextStyle(fontSize: 12)),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: Text(l10n.btnClose),
        ),
        FilledButton.icon(
          onPressed: () async {
            final messenger = ScaffoldMessenger.of(context);
            await Clipboard.setData(ClipboardData(text: url));
            if (!ctx.mounted) return;
            Navigator.pop(ctx);
            messenger.showSnackBar(
              SnackBar(content: Text(l10n.shareLinkCopied)),
            );
          },
          icon: const Icon(Icons.copy, size: 16),
          label: Text(l10n.shareLinkCopy),
        ),
      ],
    ),
  );
}
