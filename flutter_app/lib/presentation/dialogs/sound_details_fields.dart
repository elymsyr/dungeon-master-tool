import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../theme/dm_tool_colors.dart';
import '../widgets/banner_metrics.dart';
import '../widgets/styled/reading_text.dart';

/// Sesin kapağı: boşken ekleme kutusu, doluyken görsel ve kaldırma düğmesi.
class CoverPickField extends StatelessWidget {
  const CoverPickField({super.key, required this.path, required this.onChanged});

  final String? path;
  final ValueChanged<String?> onChanged;

  Future<void> _pick() async {
    final result = await FilePicker.platform.pickFiles(type: FileType.image);
    final picked = result?.files.firstOrNull?.path;
    if (picked != null) onChanged(picked);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context)!;
    final palette = Theme.of(context).extension<DmToolColors>()!;
    return AspectRatio(
      aspectRatio: kBannerCoverAspect,
      child: Material(
        color: palette.featureCardBg,
        shape: RoundedRectangleBorder(
            borderRadius: palette.br,
            side: BorderSide(color: palette.sidebarDivider)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: _pick,
          child: path == null
              ? Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.add_photo_alternate_outlined,
                        color: palette.featureCardAccent),
                    const SizedBox(height: 4),
                    Text(l10n.soundpadAddCover,
                        style: TextStyle(
                            fontSize: 12,
                            color: palette.sidebarLabelSecondary)),
                  ],
                )
              : Stack(
                  fit: StackFit.expand,
                  children: [
                    Image.file(File(path!), fit: BoxFit.cover),
                    Positioned(
                      top: 4,
                      right: 4,
                      child: IconButton(
                        tooltip: l10n.btnRemove,
                        icon: Icon(Icons.clear,
                            size: 16, color: palette.tabActiveText),
                        padding: EdgeInsets.zero,
                        visualDensity: VisualDensity.compact,
                        constraints: const BoxConstraints(
                            minWidth: 32, minHeight: 32),
                        style: IconButton.styleFrom(
                          backgroundColor:
                              palette.tabBg.withValues(alpha: 0.85),
                          side: BorderSide(color: palette.featureCardBorder),
                          shape: RoundedRectangleBorder(
                              borderRadius: palette.br),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        onPressed: () => onChanged(null),
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

class SoundDetails {
  const SoundDetails(
      {required this.name, required this.description, this.coverPath});

  final String name;
  final String description;
  final String? coverPath;
}

/// Ses adı, açıklaması ve kapağı. [editName] false ise yalnız kapak ve
/// açıklama düzenlenir. null dönerse vazgeçilmiştir.
class SoundDetailsDialog extends StatefulWidget {
  const SoundDetailsDialog({
    super.key,
    required this.title,
    required this.name,
    this.description = '',
    this.coverPath,
    this.editName = true,
  });

  final String title;
  final String name;
  final String description;
  final String? coverPath;
  final bool editName;

  @override
  State<SoundDetailsDialog> createState() => _SoundDetailsDialogState();
}

class _SoundDetailsDialogState extends State<SoundDetailsDialog> {
  late final _name = TextEditingController(text: widget.name);
  late final _description = TextEditingController(text: widget.description);
  late String? _cover = widget.coverPath;

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context)!;
    final palette = Theme.of(context).extension<DmToolColors>()!;
    InputDecoration field(String label) => InputDecoration(
        labelText: label,
        border: OutlineInputBorder(borderRadius: palette.br));
    return ReadingText(child: AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      title: Text(widget.title),
      content: SizedBox(
        width: 400,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 4),
              if (widget.editName) ...[
                TextField(
                    controller: _name,
                    decoration: field(l10n.soundpadSoundName),
                    onChanged: (_) => setState(() {})),
                const SizedBox(height: 12),
              ],
              TextField(
                  controller: _description,
                  maxLines: 2,
                  decoration: field(l10n.soundpadSoundDescription)),
              const SizedBox(height: 12),
              CoverPickField(
                  path: _cover,
                  onChanged: (v) => setState(() => _cover = v)),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(l10n.btnCancel)),
        FilledButton(
          onPressed: _name.text.trim().isEmpty
              ? null
              : () => Navigator.pop(
                  context,
                  SoundDetails(
                      name: _name.text.trim(),
                      description: _description.text.trim(),
                      coverPath: _cover)),
          child: Text(widget.editName ? l10n.btnAdd : l10n.btnSave),
        ),
      ],
    ));
  }
}
