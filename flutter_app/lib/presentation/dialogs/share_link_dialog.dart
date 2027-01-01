import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../widgets/moderation_menu.dart';
import '../../application/providers/account_gate.dart';
import '../../application/providers/online_worlds_provider.dart';
import '../../application/providers/marketplace_listing_provider.dart';
import '../../core/config/share_link.dart';
import '../../domain/entities/marketplace_listing.dart';
import '../l10n/app_localizations.dart';
import '../widgets/styled/reading_text.dart';

/// Item'ın sabit linkini verir. Mağazada yayında olmalı; yayında olmayan ama
/// online olan dünya için mağazada görünmeyen bir snapshot yüklenir. Offline
/// dünya link alamaz (.dmtz ile paylaşılır).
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
    var listing = owned.firstOrNull;
    if (listing == null) {
      final online = itemType == 'world' &&
          ref.read(onlineWorldIdsProvider).contains(localId);
      if (!online) {
        await _showNeedsPublish(context, isWorld: itemType == 'world');
        return;
      }
      listing = await _publishForLink(context, ref, localId, title);
    }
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
      SnackBar(content: Text(l10n.marketplaceErrorPrefix(moderationErrorText(l10n, e)))),
    );
  }
}

Future<void> _showNeedsPublish(BuildContext context, {required bool isWorld}) {
  final l10n = L10n.of(context)!;
  return showDialog<void>(
    context: context,
    builder: (ctx) => ReadingText(child: AlertDialog(
      title: Text(l10n.shareLinkTitle),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Text(
          isWorld ? l10n.shareLinkNeedsOnline : l10n.shareLinkNeedsPublish,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: Text(l10n.btnClose),
        ),
      ],
    )),
  );
}

/// Online dünyanın güncel halini "yalnız link" olarak yükler; sürerken
/// kapatılamayan bir bekleme penceresi gösterir.
Future<MarketplaceListing?> _publishForLink(
  BuildContext context,
  WidgetRef ref,
  String localId,
  String title,
) async {
  final l10n = L10n.of(context)!;
  final navigator = Navigator.of(context, rootNavigator: true);
  final notifier = ref.read(marketplaceListingNotifierProvider.notifier);
  final wait = DialogRoute<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => PopScope(
      canPop: false,
      child: ReadingText(child: AlertDialog(
        content: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox.square(
              dimension: 22,
              child: CircularProgressIndicator(strokeWidth: 2.5),
            ),
            const SizedBox(width: 16),
            Flexible(child: Text(l10n.shareLinkPreparing)),
          ],
        ),
      )),
    ),
  );
  unawaited(navigator.push(wait));
  try {
    return await notifier.publishSnapshot(
      itemType: 'world',
      localId: localId,
      title: title,
      unlisted: true,
    );
  } finally {
    navigator.removeRoute(wait);
  }
}

Future<void> showShareLinkDialog(BuildContext context, String url) {
  final l10n = L10n.of(context)!;
  return showDialog<void>(
    context: context,
    builder: (ctx) => ReadingText(child: AlertDialog(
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
    )),
  );
}
