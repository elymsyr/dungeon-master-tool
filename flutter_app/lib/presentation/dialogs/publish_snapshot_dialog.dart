import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../widgets/moderation_menu.dart';
import '../../application/providers/marketplace_listing_provider.dart';
import '../../application/services/publish_media_pinner.dart';
import '../../core/utils/world_languages.dart';
import '../../domain/entities/marketplace_listing.dart';
import '../l10n/app_localizations.dart';
import '../theme/dm_tool_colors.dart';
import '../widgets/tag_input.dart';
import '../widgets/styled/reading_text.dart';

/// Owner-side: collects metadata for a brand-new immutable snapshot. Each
/// invocation always produces a *new*, independent listing — there is no
/// "edit existing" path and no lineage relationship between publishes.
///
/// Returns the freshly published [MarketplaceListing] on success, or null
/// when the user cancels.
Future<MarketplaceListing?> showPublishSnapshotDialog({
  required BuildContext context,
  required String itemType,
  required String localId,
  required String defaultTitle,
  String? defaultDescription,
}) {
  return showDialog<MarketplaceListing?>(
    context: context,
    builder: (_) => _PublishSnapshotDialog(
      itemType: itemType,
      localId: localId,
      defaultTitle: defaultTitle,
      defaultDescription: defaultDescription,
    ),
  );
}

class _PublishSnapshotDialog extends ConsumerStatefulWidget {
  final String itemType;
  final String localId;
  final String defaultTitle;
  final String? defaultDescription;

  const _PublishSnapshotDialog({
    required this.itemType,
    required this.localId,
    required this.defaultTitle,
    this.defaultDescription,
  });

  @override
  ConsumerState<_PublishSnapshotDialog> createState() =>
      _PublishSnapshotDialogState();
}

class _PublishSnapshotDialogState
    extends ConsumerState<_PublishSnapshotDialog> {
  late final TextEditingController _titleCtrl;
  late final TextEditingController _descCtrl;
  late final TextEditingController _changelogCtrl;
  String? _language = 'en';
  List<String> _tags = const [];
  bool _matureContent = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _titleCtrl = TextEditingController(text: widget.defaultTitle);
    _descCtrl = TextEditingController(text: widget.defaultDescription ?? '');
    _changelogCtrl = TextEditingController();
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _descCtrl.dispose();
    _changelogCtrl.dispose();
    super.dispose();
  }

  String? _error;

  Future<void> _publish() async {
    final l10n = L10n.of(context)!;
    final missing = <String>[];
    if (_titleCtrl.text.trim().isEmpty) missing.add(l10n.publishDialogTitleLabel);
    if (_language == null || _language!.isEmpty) {
      missing.add(l10n.publishDialogLanguageLabel);
    }
    if (missing.isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(l10n.publishDialogMissingFields(missing.join(', '))),
        ),
      );
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final listing = await ref
          .read(marketplaceListingNotifierProvider.notifier)
          .publishSnapshot(
            itemType: widget.itemType,
            localId: widget.localId,
            title: _titleCtrl.text.trim(),
            description: _descCtrl.text.trim().isEmpty
                ? null
                : _descCtrl.text.trim(),
            language: _language,
            tags: _tags,
            changelog: _changelogCtrl.text.trim().isEmpty
                ? null
                : _changelogCtrl.text.trim(),
            contentRating: _matureContent ? 'mature' : 'all',
          );
      if (!mounted) return;
      Navigator.pop(context, listing);
    } catch (e) {
      if (!mounted) return;
      // Pencerenin içinde: snackbar diyaloğun arkasında kalıyor.
      setState(() {
        _busy = false;
        _error = e is PublishMediaPinFailure
            ? l10n.publishDialogMediaPinFailed(e.count)
            : l10n.publishDialogFailed(moderationErrorText(l10n, e));
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context)!;
    final palette = Theme.of(context).extension<DmToolColors>()!;

    return ReadingText(child: AlertDialog(
      title: Text(l10n.publishSnapshotDialogHeading),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              _ImmutabilityNotice(palette: palette),
              const SizedBox(height: 12),
              TextField(
                controller: _titleCtrl,
                decoration: InputDecoration(
                  labelText: l10n.publishDialogTitleLabel,
                  border: const OutlineInputBorder(),
                  isDense: true,
                ),
                style: const TextStyle(fontSize: 13),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _descCtrl,
                maxLines: 3,
                maxLength: 500,
                decoration: InputDecoration(
                  labelText: l10n.publishDialogDescriptionLabel,
                  border: const OutlineInputBorder(),
                  isDense: true,
                  counterText: '',
                ),
                style: const TextStyle(fontSize: 13),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: _language,
                isExpanded: true,
                isDense: true,
                decoration: InputDecoration(
                  labelText: l10n.publishDialogLanguageLabel,
                  border: const OutlineInputBorder(),
                  isDense: true,
                ),
                items: worldLanguages
                    .map((lang) => DropdownMenuItem(
                          value: lang.code,
                          child: Text(
                            lang.native,
                            style: const TextStyle(fontSize: 13),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ))
                    .toList(),
                onChanged: (v) => setState(() => _language = v),
              ),
              const SizedBox(height: 10),
              TagInput(
                tags: _tags,
                label: l10n.publishDialogTagsLabel,
                hint: l10n.publishDialogTagsHint,
                onChanged: (v) => setState(() => _tags = v),
              ),
              const SizedBox(height: 10),
              if (_error != null) ...[
                Text(
                  _error!,
                  style: TextStyle(fontSize: 12, color: palette.dangerBtnBg),
                ),
                const SizedBox(height: 10),
              ],
              const CommunityRulesNote(),
              const SizedBox(height: 10),
              _MatureContentCheckbox(
                value: _matureContent,
                onChanged: (v) => setState(() => _matureContent = v),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _changelogCtrl,
                maxLines: 2,
                maxLength: 280,
                decoration: InputDecoration(
                  labelText: l10n.publishDialogChangelogLabel,
                  hintText: l10n.publishDialogChangelogHint,
                  border: const OutlineInputBorder(),
                  isDense: true,
                  counterText: '',
                ),
                style: const TextStyle(fontSize: 13),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context, null),
          child: Text(l10n.btnCancel),
        ),
        FilledButton(
          onPressed: _busy ? null : _publish,
          child: _busy
              ? const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: Colors.white),
                )
              : Text(l10n.publishDialogPublish),
        ),
      ],
    ));
  }
}

class _ImmutabilityNotice extends StatelessWidget {
  final DmToolColors palette;
  const _ImmutabilityNotice({required this.palette});

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context)!;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: palette.featureCardBg,
        border: Border.all(color: palette.featureCardBorder),
        borderRadius: palette.cbr,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.lock_outline,
              size: 16, color: palette.featureCardAccent),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              l10n.publishDialogImmutabilityNoticeNew,
              style: TextStyle(fontSize: 11, color: palette.tabActiveText),
            ),
          ),
        ],
      ),
    );
  }
}

class _MatureContentCheckbox extends StatelessWidget {
  final bool value;
  final ValueChanged<bool> onChanged;
  const _MatureContentCheckbox({required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context)!;
    final palette = Theme.of(context).extension<DmToolColors>()!;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: value
            ? Colors.orange.withValues(alpha: 0.08)
            : palette.featureCardBg,
        border: Border.all(
          color: value ? Colors.orange.withValues(alpha: 0.4) : palette.featureCardBorder,
        ),
        borderRadius: palette.cbr,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  value: value,
                  onChanged: (v) => onChanged(v ?? false),
                  title: Text(
                    l10n.publishDialogMatureLabel,
                    style: TextStyle(fontSize: 12, color: palette.tabActiveText),
                  ),
                  subtitle: Text(
                    l10n.publishDialogMatureHint,
                    style: TextStyle(fontSize: 10, color: palette.sidebarLabelSecondary),
                  ),
                ),
              ),
            ],
          ),
          if (value) ...[
            const SizedBox(height: 4),
            Row(
              children: [
                const Icon(Icons.info_outline, size: 12, color: Colors.orange),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    l10n.publishDialogMatureWarning,
                    style: TextStyle(fontSize: 10, color: Colors.orange.shade700),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

