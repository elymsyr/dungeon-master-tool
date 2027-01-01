import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:pasteboard/pasteboard.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../application/services/report_image.dart';
import '../../application/providers/account_gate.dart';
import '../../application/providers/auth_provider.dart';
import '../../application/providers/moderation_provider.dart';
import '../../core/utils/error_format.dart';
import '../../data/datasources/remote/moderation_remote_ds.dart';
import '../l10n/app_localizations.dart';
import '../theme/dm_tool_colors.dart';
import 'styled/reading_text.dart';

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
  final input = await showDialog<
      ({String reason, String details, List<Uint8List> images})>(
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
          images: input.images,
        );
    messenger.showSnackBar(SnackBar(content: Text(l10n.modReportSent)));
  } catch (e) {
    messenger.showSnackBar(
      SnackBar(content: Text(l10n.modReportFailed(formatError(e)))),
    );
  }
}

const _cancelled = 'cancelled';

class _ReportDialog extends StatefulWidget {
  const _ReportDialog();

  @override
  State<_ReportDialog> createState() => _ReportDialogState();
}

class _ReportDialogState extends State<_ReportDialog> {
  final _details = TextEditingController();
  String? _reason;
  final List<Uint8List> _images = [];
  bool _busy = false;
  bool _error = false;

  Future<void> _add(Future<List<Uint8List>> Function() load,
      {bool fromShortcut = false}) async {
    if (_busy || _images.length >= kReportMaxImages) return;
    setState(() {
      _busy = true;
      _error = false;
    });
    var failed = false;
    try {
      final raw = await load();
      // Ctrl+V metin yapıştırırken resim yoktur; ses çıkarma.
      failed = raw.isEmpty && !fromShortcut;
      for (final bytes in raw.take(kReportMaxImages - _images.length)) {
        final small = await shrinkReportImage(bytes);
        if (small == null) {
          failed = true;
        } else if (mounted) {
          setState(() => _images.add(small));
        }
      }
    } catch (e) {
      debugPrint('report image: $e');
      failed = e != _cancelled;
    }
    if (mounted) {
      setState(() {
        _busy = false;
        _error = failed;
      });
    }
  }

  Future<List<Uint8List>> _pick() async {
    final result = await FilePicker.platform.pickFiles(
        type: FileType.image, allowMultiple: true, withData: true);
    if (result == null) return Future.error(_cancelled);
    return [
      for (final f in result.files)
        if (f.bytes != null) f.bytes!,
    ];
  }

  Future<List<Uint8List>> _paste() async {
    final image = await Pasteboard.image;
    if (image != null) return [image];
    // Masaüstünde kopyalanan dosya, resim değil yol olarak gelir.
    return [
      for (final path in await Pasteboard.files())
        if (RegExp(r'\.(png|jpe?g|webp|gif|bmp)$', caseSensitive: false)
            .hasMatch(path))
          await File(path).readAsBytes(),
    ];
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    final keys = HardwareKeyboard.instance;
    if (event is KeyDownEvent &&
        event.logicalKey == LogicalKeyboardKey.keyV &&
        (keys.isControlPressed || keys.isMetaPressed)) {
      _add(_paste, fromShortcut: true);
    }
    // Metin yapıştırma alanın kendisinde kalsın.
    return KeyEventResult.ignored;
  }

  @override
  void dispose() {
    _details.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context)!;
    final palette = Theme.of(context).extension<DmToolColors>()!;
    return Focus(
      autofocus: true,
      onKeyEvent: _onKey,
      child: ReadingText(child: AlertDialog(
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
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  OutlinedButton.icon(
                    onPressed: _busy || _images.length >= kReportMaxImages
                        ? null
                        : () => _add(_pick),
                    icon: const Icon(Icons.add_photo_alternate_outlined,
                        size: 18),
                    label: Text(l10n.modReportAddImage),
                  ),
                  OutlinedButton.icon(
                    onPressed: _busy || _images.length >= kReportMaxImages
                        ? null
                        : () => _add(_paste),
                    icon: const Icon(Icons.content_paste, size: 18),
                    label: Text(l10n.modReportPasteImage),
                  ),
                  if (_busy)
                    const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                ],
              ),
              if (_images.isNotEmpty) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (var i = 0; i < _images.length; i++)
                      Stack(
                        children: [
                          ClipRRect(
                            borderRadius: palette.chr,
                            child: Image.memory(_images[i],
                                width: 72, height: 72, fit: BoxFit.cover),
                          ),
                          Positioned(
                            top: 2,
                            right: 2,
                            child: IconButton.filled(
                              iconSize: 14,
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints.tightFor(
                                  width: 24, height: 24),
                              style: IconButton.styleFrom(
                                backgroundColor: Colors.black54,
                                foregroundColor: Colors.white,
                                shape: RoundedRectangleBorder(
                                    borderRadius: palette.chr),
                                tapTargetSize:
                                    MaterialTapTargetSize.shrinkWrap,
                              ),
                              tooltip: l10n.btnDelete,
                              onPressed: () =>
                                  setState(() => _images.removeAt(i)),
                              icon: const Icon(Icons.close),
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ],
              if (_error)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(l10n.modReportNoImage,
                      style: TextStyle(
                          fontSize: 12,
                          color: Theme.of(context).colorScheme.error)),
                ),
              const SizedBox(height: 10),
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
          onPressed: _reason == null || _busy
              ? null
              : () => Navigator.pop(context, (
                    reason: _reason!,
                    details: _details.text,
                    images: List<Uint8List>.of(_images),
                  )),
          child: Text(l10n.modReportSend),
        ),
      ],
      )),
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
      builder: (ctx) => ReadingText(child: AlertDialog(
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
      )),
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

/// İçerikte doğrudan şikâyet düğmesi; engelleme profilde. Kendi içeriğinde
/// hiç çizilmez.
class ReportContentButton extends ConsumerWidget {
  final ReportTarget target;
  final String targetId;
  final String ownerId;
  final String? title;

  const ReportContentButton({
    super.key,
    required this.target,
    required this.targetId,
    required this.ownerId,
    this.title,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(authProvider)?.uid == ownerId) {
      return const SizedBox.shrink();
    }
    final l10n = L10n.of(context)!;
    final palette = Theme.of(context).extension<DmToolColors>()!;
    return OutlinedButton.icon(
      onPressed: () => showReportDialog(context, ref,
          target: target, targetId: targetId, ownerId: ownerId, title: title),
      style: OutlinedButton.styleFrom(
        foregroundColor: palette.tabText,
        side: BorderSide(color: palette.featureCardBorder),
        shape: RoundedRectangleBorder(borderRadius: palette.chr),
        padding: const EdgeInsets.symmetric(horizontal: 10),
        textStyle: TextStyle(fontFamily: palette.bodyFont, fontSize: 12),
      ),
      icon: const Icon(Icons.flag_outlined, size: 16),
      label: Text(l10n.modReport),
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
