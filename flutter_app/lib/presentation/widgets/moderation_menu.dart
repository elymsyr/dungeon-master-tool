import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../application/providers/account_gate.dart';
import '../../application/providers/auth_provider.dart';
import '../../application/providers/moderation_provider.dart';
import '../../core/utils/error_format.dart';
import '../../data/datasources/remote/moderation_remote_ds.dart';
import '../l10n/app_localizations.dart';
import '../theme/dm_tool_colors.dart';

const kSupportEmail = 'support@dungeon-master-tool.com';

/// Sunucu süzgecinin (migration 135) reddi okunur metne çevrilir; gerisi
/// [formatError].
String moderationErrorText(L10n l10n, Object error) =>
    error.toString().contains('objectionable_content')
        ? l10n.modRejected
        : formatError(error);

/// Yayınlama formlarının altındaki kısa kural notu.
class CommunityRulesNote extends StatelessWidget {
  const CommunityRulesNote({super.key});

  @override
  Widget build(BuildContext context) {
    final palette = Theme.of(context).extension<DmToolColors>()!;
    return Text(
      L10n.of(context)!.modRules,
      style: TextStyle(fontSize: 11, color: palette.sidebarLabelSecondary),
    );
  }
}

/// Tıklanınca profili açan `@kullanıcı` metni.
class OwnerLink extends StatelessWidget {
  final String userId;
  final String label;
  final double fontSize;
  const OwnerLink({
    super.key,
    required this.userId,
    required this.label,
    this.fontSize = 11,
  });

  @override
  Widget build(BuildContext context) {
    final palette = Theme.of(context).extension<DmToolColors>()!;
    return InkWell(
      borderRadius: palette.chr,
      onTap: () => context.push('/profile/$userId'),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Text(
          label,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: fontSize,
            fontWeight: FontWeight.w600,
            color: palette.featureCardAccent,
          ),
        ),
      ),
    );
  }
}

/// Şikâyet penceresi. [ownerId] ve [title] yalnız mağazadan silinmiş ama
/// indirilmiş içerik için gerekli.
Future<void> showReportDialog(
  BuildContext context,
  WidgetRef ref, {
  required ReportTarget target,
  required String targetId,
  String? ownerId,
  String? title,
}) async {
  final l10n = L10n.of(context)!;
  final messenger = ScaffoldMessenger.of(context);
  if (!ref.read(hasAccountProvider)) {
    messenger.showSnackBar(
      SnackBar(content: Text(l10n.accountRequiredMarketplace)),
    );
    return;
  }
  final input = await showDialog<({String reason, String details})>(
    context: context,
    builder: (_) => const _ReportDialog(),
  );
  if (input == null) return;
  try {
    await ref.read(moderationDsProvider).report(
          target: target,
          targetId: targetId,
          reason: input.reason,
          details: input.details,
          ownerId: ownerId,
          title: title,
        );
    messenger.showSnackBar(SnackBar(content: Text(l10n.modReportSent)));
  } catch (e) {
    messenger.showSnackBar(
      SnackBar(content: Text(l10n.modReportFailed(formatError(e)))),
    );
  }
}

class _ReportDialog extends StatefulWidget {
  const _ReportDialog();

  @override
  State<_ReportDialog> createState() => _ReportDialogState();
}

class _ReportDialogState extends State<_ReportDialog> {
  final _details = TextEditingController();
  String? _reason;

  @override
  void dispose() {
    _details.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context)!;
    final palette = Theme.of(context).extension<DmToolColors>()!;
    return AlertDialog(
      title: Text(l10n.modReport),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final r in kReportReasons)
                    ChoiceChip(
                      label: Text(reportReasonLabel(l10n, r)),
                      selected: _reason == r,
                      showCheckmark: false,
                      // Stock renkler açık temalarda seçili yazıyı
                      // okunmaz yapıyor.
                      selectedColor:
                          palette.tabIndicator.withValues(alpha: 0.2),
                      labelStyle: TextStyle(
                          fontSize: 12,
                          color: _reason == r
                              ? palette.tabIndicator
                              : palette.tabText),
                      side: BorderSide(
                          color: _reason == r
                              ? palette.tabIndicator
                              : palette.sidebarDivider),
                      shape:
                          RoundedRectangleBorder(borderRadius: palette.chr),
                      onSelected: (_) => setState(() => _reason = r),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _details,
                maxLength: 1000,
                minLines: 2,
                maxLines: 4,
                decoration: InputDecoration(
                  labelText: l10n.modReportDetails,
                  alignLabelWithHint: true,
                  border: OutlineInputBorder(borderRadius: palette.br),
                ),
              ),
              SelectableText(
                l10n.modContact(kSupportEmail),
                style: TextStyle(
                    fontSize: 11, color: palette.sidebarLabelSecondary),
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
        FilledButton(
          onPressed: _reason == null
              ? null
              : () => Navigator.pop(
                  context, (reason: _reason!, details: _details.text)),
          child: Text(l10n.modReportSend),
        ),
      ],
    );
  }
}

String reportReasonLabel(L10n l10n, String reason) => switch (reason) {
      'sexual' => l10n.modReasonSexual,
      'hate' => l10n.modReasonHate,
      'violence' => l10n.modReasonViolence,
      'spam' => l10n.modReasonSpam,
      'copyright' => l10n.modReasonCopyright,
      _ => l10n.modReasonOther,
    };

/// Engelle (onaylı) ya da engeli kaldır.
Future<void> toggleUserBlock(
  BuildContext context,
  WidgetRef ref, {
  required String userId,
  required String username,
}) async {
  final l10n = L10n.of(context)!;
  final messenger = ScaffoldMessenger.of(context);
  if (!ref.read(hasAccountProvider)) {
    messenger.showSnackBar(
      SnackBar(content: Text(l10n.accountRequiredMarketplace)),
    );
    return;
  }
  final blocked =
      ref.read(blockedUsersProvider).valueOrNull?.containsKey(userId) ?? false;
  if (!blocked) {
    final palette = Theme.of(context).extension<DmToolColors>()!;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.modBlockTitle(username)),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Text(l10n.modBlockBody),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l10n.btnCancel),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: palette.dangerBtnBg,
              foregroundColor: palette.dangerBtnText,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l10n.modBlock),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
  }
  try {
    await setUserBlocked(ref, userId, blocked: !blocked);
    messenger.showSnackBar(SnackBar(
      content: Text(blocked
          ? l10n.modUnblockedDone(username)
          : l10n.modBlockedDone(username)),
    ));
  } catch (e) {
    messenger.showSnackBar(
      SnackBar(content: Text(l10n.hubErrorGeneric(formatError(e)))),
    );
  }
}

/// "Şikâyet et / engelle" menüsü. Kendi içeriğinde hiç çizilmez.
class ModerationMenuButton extends ConsumerWidget {
  final ReportTarget target;
  final String targetId;
  final String ownerId;
  final String? ownerName;
  final String? title;
  final double iconSize;

  const ModerationMenuButton({
    super.key,
    required this.target,
    required this.targetId,
    required this.ownerId,
    this.ownerName,
    this.title,
    this.iconSize = 18,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(authProvider)?.uid == ownerId) {
      return const SizedBox.shrink();
    }
    final l10n = L10n.of(context)!;
    final palette = Theme.of(context).extension<DmToolColors>()!;
    final blocked = ref.watch(blockedUsersProvider
        .select((a) => a.valueOrNull?.containsKey(ownerId) ?? false));
    return PopupMenuButton<bool>(
      icon: Icon(Icons.more_vert,
          size: iconSize, color: palette.sidebarLabelSecondary),
      tooltip: l10n.modReport,
      padding: EdgeInsets.zero,
      onSelected: (report) => report
          ? showReportDialog(context, ref,
              target: target,
              targetId: targetId,
              ownerId: ownerId,
              title: title)
          : toggleUserBlock(context, ref,
              userId: ownerId, username: ownerName ?? '?'),
      itemBuilder: (_) => moderationMenuItems(
        l10n,
        blocked: blocked,
        reportLabel: target == ReportTarget.profile
            ? l10n.modReportUser
            : l10n.modReport,
      ),
    );
  }
}

/// `true` = şikâyet, `false` = engelle / engeli kaldır.
List<PopupMenuEntry<bool>> moderationMenuItems(
  L10n l10n, {
  required bool blocked,
  String? reportLabel,
}) =>
    [
      PopupMenuItem(
        value: true,
        child: Row(
          children: [
            const Icon(Icons.flag_outlined, size: 18),
            const SizedBox(width: 10),
            Text(reportLabel ?? l10n.modReport),
          ],
        ),
      ),
      PopupMenuItem(
        value: false,
        child: Row(
          children: [
            const Icon(Icons.block, size: 18),
            const SizedBox(width: 10),
            Text(blocked ? l10n.modUnblock : l10n.modBlock),
          ],
        ),
      ),
    ];
