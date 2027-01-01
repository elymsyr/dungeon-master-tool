import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../theme/dm_tool_colors.dart';
import '../l10n/app_localizations.dart';
import 'sound_details_fields.dart';
import '../widgets/dispose_on_unmount.dart';
import '../widgets/styled/reading_text.dart';

/// Müzik (tema) oluşturma: ad + dosya yeter; açıklama, kapak, katmanlar ve
/// durumlar isteğe bağlı. Ortada pencere, içerik kayar.
class ThemeBuilderDialog extends StatefulWidget {
  final DmToolColors palette;

  const ThemeBuilderDialog({super.key, required this.palette});

  /// Dialog'u açar. null dönerse iptal edilmiştir.
  static Future<ThemeBuilderResult?> show(BuildContext context, DmToolColors palette) {
    return showDialog<ThemeBuilderResult>(
      context: context,
      builder: (_) => ThemeBuilderDialog(palette: palette),
    );
  }

  @override
  State<ThemeBuilderDialog> createState() => _ThemeBuilderDialogState();
}

class ThemeBuilderResult {
  final String name;
  final String id;
  final Map<String, Map<String, String>> stateMap; // {stateName: {trackKey: filePath}}

  final String description;
  final String? coverPath;

  ThemeBuilderResult({
    required this.name,
    required this.id,
    required this.stateMap,
    this.description = '',
    this.coverPath,
  });
}

class _ThemeBuilderDialogState extends State<ThemeBuilderDialog> {
  final _nameController = TextEditingController();
  final _descriptionController = TextEditingController();
  String? _cover;

  // States: ordered list of state names
  final List<String> _states = ['normal'];
  int _selectedStateIndex = 0;
  bool _advanced = false;

  // Track files: {stateName: {trackKey: filePath}}
  final Map<String, Map<String, String>> _trackFiles = {
    'normal': {},
  };

  @override
  void dispose() {
    _nameController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  String _slugify(String name) {
    return name
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
  }

  /// Bir katmanın dosyası: satırın tamamı seçiciyi açar.
  Widget _track(String trackKey, String label) {
    final palette = widget.palette;
    final l10n = L10n.of(context)!;
    final path = _trackFiles[_states[_selectedStateIndex]]?[trackKey] ?? '';
    final fileName = path.split(RegExp(r'[/\\]')).last;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: OutlinedButton(
        onPressed: () => _pickFile(trackKey),
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
          shape: RoundedRectangleBorder(borderRadius: palette.br),
          side: BorderSide(color: palette.sidebarDivider),
        ),
        child: Row(
          children: [
            Icon(path.isEmpty ? Icons.upload_file : Icons.audiotrack,
                size: 20, color: palette.featureCardAccent),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label,
                      style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: palette.tabActiveText)),
                  if (path.isNotEmpty)
                    Text(fileName,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 11,
                            color: palette.sidebarLabelSecondary)),
                ],
              ),
            ),
            if (path.isEmpty)
              const SizedBox(width: 32, height: 32)
            else
              IconButton(
                icon: const Icon(Icons.clear, size: 16),
                tooltip: l10n.btnRemove,
                padding: EdgeInsets.zero,
                visualDensity: VisualDensity.compact,
                constraints:
                    const BoxConstraints(minWidth: 32, minHeight: 32),
                style: const ButtonStyle(
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap),
                onPressed: () => _clearFile(trackKey),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = widget.palette;
    final l10n = L10n.of(context)!;
    final body = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 4),
        TextField(
          controller: _nameController,
          decoration: InputDecoration(
            labelText: l10n.themeBuilderName,
            border: OutlineInputBorder(borderRadius: palette.br),
          ),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 12),
        // Ana ses: ilk durumun temel katmanı. Gelişmiş kısım kapalıyken
        // seçili durum hep o.
        if (!_advanced) _track('base', l10n.soundpadSelectAudio),
        TextField(
          controller: _descriptionController,
          maxLines: 2,
          decoration: InputDecoration(
            labelText: l10n.soundpadSoundDescription,
            border: OutlineInputBorder(borderRadius: palette.br),
          ),
        ),
        const SizedBox(height: 12),
        CoverPickField(
            path: _cover, onChanged: (v) => setState(() => _cover = v)),
        const SizedBox(height: 4),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => setState(() {
              _advanced = !_advanced;
              _selectedStateIndex = 0;
            }),
            icon: Icon(_advanced ? Icons.expand_less : Icons.expand_more,
                size: 18),
            label: Text(l10n.themeBuilderAdvanced),
          ),
        ),
        if (_advanced) ...[
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (var i = 0; i < _states.length; i++)
                InputChip(
                  label: Text(_states[i]),
                  selected: i == _selectedStateIndex,
                  onSelected: (_) => setState(() => _selectedStateIndex = i),
                  onDeleted:
                      _states.length > 1 ? () => _removeState(i) : null,
                ),
              ActionChip(
                avatar: const Icon(Icons.add, size: 16),
                label: Text(l10n.themeBuilderAddState),
                onPressed: _addState,
              ),
            ],
          ),
          const SizedBox(height: 12),
          _track('base', l10n.soundpadIntensityBase),
          _track('level1', l10n.soundpadIntensityLow),
          _track('level2', l10n.soundpadIntensityMedium),
          _track('level3', l10n.soundpadIntensityHigh),
        ],
      ],
    );
    return ReadingText(child: AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      title: Text(l10n.soundpadCreateTheme),
      content: SizedBox(
        width: 400,
        child: SingleChildScrollView(child: body),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(l10n.btnCancel)),
        FilledButton(
          onPressed: _canCreate ? _onCreate : null,
          child: Text(l10n.btnCreate),
        ),
      ],
    ));
  }

  bool get _canCreate {
    if (_nameController.text.trim().isEmpty) return false;
    // En az bir state'de en az base track olmalı
    return _trackFiles.values.any((tracks) => tracks['base']?.isNotEmpty == true);
  }

  void _addState() async {
    final controller = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => DisposeOnUnmount(
        owned: [controller],
        child: ReadingText(child: AlertDialog(
        title: Text(L10n.of(context)!.themeBuilderAddState),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: InputDecoration(labelText: L10n.of(context)!.themeBuilderStateName),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(L10n.of(context)!.btnCancel)),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim().toLowerCase()),
            child: Text(L10n.of(context)!.btnAdd),
          ),
        ],
      )),
      ),
    );
    if (name == null || name.isEmpty) return;
    final slug = _slugify(name);
    if (slug.isEmpty || _states.contains(slug)) return;

    setState(() {
      _states.add(slug);
      _trackFiles[slug] = {};
      _selectedStateIndex = _states.length - 1;
    });
  }

  void _removeState(int index) {
    setState(() {
      final removed = _states.removeAt(index);
      _trackFiles.remove(removed);
      if (_selectedStateIndex >= _states.length) {
        _selectedStateIndex = _states.length - 1;
      }
    });
  }

  Future<void> _pickFile(String trackKey) async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['wav', 'mp3', 'ogg', 'flac'],
    );
    if (result == null || result.files.isEmpty || result.files.first.path == null) return;

    setState(() {
      final stateName = _states[_selectedStateIndex];
      _trackFiles.putIfAbsent(stateName, () => {});
      _trackFiles[stateName]![trackKey] = result.files.first.path!;
    });
  }

  void _clearFile(String trackKey) {
    setState(() {
      final stateName = _states[_selectedStateIndex];
      _trackFiles[stateName]?.remove(trackKey);
    });
  }

  void _onCreate() {
    // Boş state'leri filtrele
    final filteredMap = <String, Map<String, String>>{};
    for (final entry in _trackFiles.entries) {
      final nonEmpty = Map<String, String>.fromEntries(
        entry.value.entries.where((e) => e.value.isNotEmpty),
      );
      if (nonEmpty.isNotEmpty) filteredMap[entry.key] = nonEmpty;
    }

    Navigator.pop(
      context,
      ThemeBuilderResult(
        name: _nameController.text.trim(),
        // Ad Latin dışı olabilir, aynı ad iki kez verilebilir: id benzersiz.
        id: 'theme_'
            '${DateTime.now().millisecondsSinceEpoch.toRadixString(36)}',
        stateMap: filteredMap,
        description: _descriptionController.text.trim(),
        coverPath: _cover,
      ),
    );
  }
}
