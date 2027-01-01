import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../application/providers/admin_provider.dart';
import '../../../application/providers/moderation_provider.dart';
import '../../../core/utils/error_format.dart';
import '../../../core/utils/relative_time.dart';
import '../../../data/datasources/remote/moderation_remote_ds.dart';
import '../../dialogs/marketplace_preview_dialog.dart';
import '../../l10n/app_localizations.dart';
import '../../theme/dm_tool_colors.dart';
import '../../widgets/moderation_menu.dart';
import '../../widgets/styled/reading_text.dart';

/// Admin panel → kullanıcıların içerik / kullanıcı şikâyetleri. İçerik
/// buradan silinir, sahibi banlanır ya da şikâyet yoksayılır.
class ComplaintsTab extends ConsumerStatefulWidget {
  const ComplaintsTab({super.key});

  @override
  ConsumerState<ComplaintsTab> createState() => _ComplaintsTabState();
}

class _ComplaintsTabState extends ConsumerState<ComplaintsTab> {
  String? _status = 'open';

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context)!;
    final palette = Theme.of(context).extension<DmToolColors>()!;
    final reports = ref.watch(adminReportsProvider(_status));
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          SegmentedButton<String>(
            // Stock renkler açık temalarda seçili yazıyı okunmaz yapıyor.
            style: SegmentedButton.styleFrom(
              shape: RoundedRectangleBorder(borderRadius: palette.br),
              side: BorderSide(color: palette.sidebarDivider),
              foregroundColor: palette.tabText,
              selectedForegroundColor: palette.tabIndicator,
              selectedBackgroundColor:
                  palette.tabIndicator.withValues(alpha: 0.2),
            ),
            segments: [
              ButtonSegment(value: 'open', label: Text(l10n.modAdminOpen)),
              ButtonSegment(value: 'all', label: Text(l10n.modAdminAll)),
            ],
            selected: {_status ?? 'all'},
            onSelectionChanged: (s) => setState(
                () => _status = s.first == 'all' ? null : s.first),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: reports.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(
                  child: Text(l10n.hubErrorGeneric(formatError(e)))),
              data: (rows) => rows.isEmpty
                  ? Center(
                      child: Text(l10n.modAdminEmpty,
                          style: TextStyle(
                              color: palette.sidebarLabelSecondary)))
                  : RefreshIndicator(
                      onRefresh: () async =>
                          ref.invalidate(adminReportsProvider),
                      child: ListView.separated(
                        itemCount: rows.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (_, i) => _ReportCard(report: rows[i]),
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ReportCard extends ConsumerWidget {
  const _ReportCard({required this.report});
  final ContentReport report;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = L10n.of(context)!;
    final palette = Theme.of(context).extension<DmToolColors>()!;
    final r = report;
    final type = switch (r.target) {
      ReportTarget.listing => l10n.modTypeListing,
      ReportTarget.post => l10n.modTypePost,
      ReportTarget.gameListing => l10n.modTypeGame,
      ReportTarget.message => l10n.modTypeMessage,
      ReportTarget.profile => l10n.modTypeUser,
    };
    final title = r.snapshot['title'] as String?;
    final body = r.snapshot['body'] as String?;
    final image = r.snapshot['image_url'] as String?;
    // Profil şikâyetinde silinecek içerik yok (ban var); listing silinmişse de.
    final deletable = r.target != ReportTarget.profile &&
        !(r.target == ReportTarget.listing && r.listing == null);
    final open = r.status == 'open';
    final secondary =
        TextStyle(fontSize: 11, color: palette.sidebarLabelSecondary);

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: palette.featureCardBg,
        border: Border.all(color: palette.featureCardBorder),
        borderRadius: palette.cbr,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${reportReasonLabel(l10n, r.reason)} · $type · '
            '@${r.targetName ?? '?'}',
            style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: palette.tabActiveText),
          ),
          const SizedBox(height: 2),
          Text(
            '${l10n.modAdminReporter(r.reporterName ?? '?')} · '
            '${formatRelative(r.createdAt)}'
            '${open ? '' : ' · ${r.status == 'resolved' ? l10n.modStatusResolved : l10n.modStatusDismissed}'}',
            style: secondary,
          ),
          if (r.details != null) ...[
            const SizedBox(height: 8),
            Text('“${r.details}”',
                style: TextStyle(
                    fontSize: 12,
                    fontStyle: FontStyle.italic,
                    color: palette.tabText)),
          ],
          if (r.attachments.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final path in r.attachments) _Attachment(path: path),
              ],
            ),
          ],
          if ((title ?? body ?? image) != null) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: palette.canvasBg,
                border: Border.all(color: palette.featureCardBorder),
                borderRadius: palette.chr,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (title != null)
                    Text(title,
                        style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: palette.tabActiveText)),
                  if (body != null)
                    Text(body,
                        maxLines: 8,
                        overflow: TextOverflow.ellipsis,
                        style:
                            TextStyle(fontSize: 12, color: palette.tabText)),
                  if (image != null && image.startsWith('http'))
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: ClipRRect(
                        borderRadius: palette.chr,
                        child: Image.network(image,
                            height: 160,
                            errorBuilder: (_, _, _) =>
                                Text(l10n.modAdminGone, style: secondary)),
                      ),
                    ),
                ],
              ),
            ),
          ],
          if (r.target == ReportTarget.listing && r.listing == null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(l10n.modAdminGone, style: secondary),
            ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.end,
            children: [
              if (r.listing != null)
                TextButton(
                  onPressed: () => MarketplacePreviewDialog.show(context,
                      listing: r.listing!),
                  child: Text(l10n.modAdminPreview),
                ),
              if (r.targetUserId != null)
                TextButton(
                  onPressed: () =>
                      context.push('/profile/${r.targetUserId}'),
                  child: Text(l10n.modAdminProfile),
                ),
              if (open) ...[
                TextButton(
                  onPressed: () => _run(context, ref, 'dismissed'),
                  child: Text(l10n.modAdminDismiss),
                ),
                TextButton(
                  onPressed: () => _run(context, ref, 'resolved'),
                  child: Text(l10n.modAdminResolve),
                ),
              ],
              if (r.targetUserId != null)
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: palette.dangerBtnBg,
                    side: BorderSide(color: palette.dangerBtnBg),
                  ),
                  onPressed: () => _confirm(
                    context,
                    ref,
                    l10n.modAdminBan,
                    () => ref
                        .read(adminUsersDataSourceProvider)
                        .banUser(r.targetUserId!, r.reason),
                  ),
                  child: Text(l10n.modAdminBan),
                ),
              if (deletable)
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: palette.dangerBtnBg,
                    foregroundColor: palette.dangerBtnText,
                  ),
                  onPressed: () => _confirm(
                    context,
                    ref,
                    l10n.modAdminDelete,
                    () {
                      final ds = ref.read(adminUsersDataSourceProvider);
                      return switch (r.target) {
                        ReportTarget.listing => ds.adminDeleteMarketplaceListing(
                            listingId: r.targetId),
                        ReportTarget.post => ds.adminDeletePost(r.targetId),
                        ReportTarget.gameListing =>
                          ds.adminDeleteGameListing(r.targetId),
                        ReportTarget.message =>
                          ds.adminDeleteMessage(r.targetId),
                        ReportTarget.profile => Future<void>.value(),
                      };
                    },
                  ),
                  child: Text(l10n.modAdminDelete),
                ),
            ],
          ),
        ],
      ),
    );
  }

  /// Onay ister, [action]'ı çalıştırır, şikâyeti çözüldü sayar.
  Future<void> _confirm(
    BuildContext context,
    WidgetRef ref,
    String title,
    Future<void> Function() action,
  ) async {
    final l10n = L10n.of(context)!;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => ReadingText(child: AlertDialog(
        title: Text(title),
        content: Text(l10n.modAdminConfirm),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(l10n.btnCancel)),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true), child: Text(title)),
        ],
      )),
    );
    if (ok != true || !context.mounted) return;
    await _run(context, ref, 'resolved', action: action);
  }

  Future<void> _run(
    BuildContext context,
    WidgetRef ref,
    String status, {
    Future<void> Function()? action,
  }) async {
    final l10n = L10n.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    final ds = ref.read(moderationDsProvider);
    try {
      await action?.call();
      await ds.adminResolve(report.id, status);
    } catch (e) {
      messenger.showSnackBar(
          SnackBar(content: Text(l10n.hubErrorGeneric(formatError(e)))));
    }
    if (!context.mounted) return;
    ref
      ..invalidate(adminReportsProvider)
      ..invalidate(adminAuditLogProvider);
  }
}

/// Şikâyete eklenen resim: küçük kare, dokununca büyür.
class _Attachment extends ConsumerStatefulWidget {
  const _Attachment({required this.path});
  final String path;

  @override
  ConsumerState<_Attachment> createState() => _AttachmentState();
}

class _AttachmentState extends ConsumerState<_Attachment> {
  late final Future<String> _url =
      ref.read(moderationDsProvider).attachmentUrl(widget.path);

  @override
  Widget build(BuildContext context) {
    final palette = Theme.of(context).extension<DmToolColors>()!;
    return FutureBuilder<String>(
      future: _url,
      builder: (context, snap) {
        final url = snap.data;
        Widget broken() => Icon(Icons.broken_image_outlined,
            color: palette.sidebarLabelSecondary);
        return InkWell(
          borderRadius: palette.chr,
          onTap: url == null
              ? null
              : () => showDialog<void>(
                    context: context,
                    builder: (ctx) => ReadingText(child: Dialog(
                      shape:
                          RoundedRectangleBorder(borderRadius: palette.br),
                      clipBehavior: Clip.antiAlias,
                      child: Stack(
                        children: [
                          InteractiveViewer(child: Image.network(url)),
                          Positioned(
                            top: 4,
                            right: 4,
                            child: IconButton.filled(
                              style: IconButton.styleFrom(
                                backgroundColor: Colors.black54,
                                foregroundColor: Colors.white,
                              ),
                              onPressed: () => Navigator.pop(ctx),
                              icon: const Icon(Icons.close),
                            ),
                          ),
                        ],
                      ),
                    )),
                  ),
          child: Container(
            width: 96,
            height: 96,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: palette.canvasBg,
              border: Border.all(color: palette.featureCardBorder),
              borderRadius: palette.chr,
            ),
            child: url == null
                ? Center(child: snap.hasError ? broken() : null)
                : Image.network(url,
                    fit: BoxFit.cover, errorBuilder: (_, _, _) => broken()),
          ),
        );
      },
    );
  }
}
