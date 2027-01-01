import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../application/providers/campaign_provider.dart';
import '../../application/providers/package_provider.dart';
import '../../domain/services/content_translator.dart';
import '../../domain/entities/schema/entity_category_schema.dart';
import '../../domain/entities/schema/world_schema.dart';
import '../theme/dm_tool_colors.dart';
import '../l10n/app_localizations.dart';
import '../widgets/styled/reading_text.dart';

/// Embeddable panel: pick a source world, filter entities, export as package.
///
/// Reads entities directly via campaignRepository so it works without that
/// campaign being the active one. Can be embedded inline (no dialog wrapper)
/// or used through [ExportPackageDialog].
class ExportPackagePanel extends ConsumerStatefulWidget {
  /// If set, locks the source world to this name and hides the world picker.
  final String? lockedWorldName;

  /// Called after a successful export so hosts can dismiss / show feedback.
  final VoidCallback? onExported;

  const ExportPackagePanel({
    super.key,
    this.lockedWorldName,
    this.onExported,
  });

  @override
  ConsumerState<ExportPackagePanel> createState() => _ExportPackagePanelState();
}

class _EntityRow {
  final String id;
  final String name;
  final String categorySlug;
  final String source;
  final Map<String, dynamic> raw;
  _EntityRow({
    required this.id,
    required this.name,
    required this.categorySlug,
    required this.source,
    required this.raw,
  });
}

class _ExportPackagePanelState extends ConsumerState<ExportPackagePanel> {
  final _nameController = TextEditingController();
  final _searchController = TextEditingController();

  String? _sourceWorldName;
  bool _loadingEntities = false;
  String? _loadError;
  List<_EntityRow> _entities = const [];
  WorldSchema? _sourceSchema;
  Map<String, dynamic>? _sourceWorldSchemaJson;
  String? _sourceTemplateId;
  String? _sourceTemplateHash;
  String? _sourceTemplateOriginalHash;

  final Set<String> _selectedSlugs = <String>{};
  final Set<String> _selectedSources = <String>{};
  final Set<String> _selectedEntityIds = <String>{};
  String _searchQuery = '';
  bool _exporting = false;

  @override
  void initState() {
    super.initState();
    _searchController.addListener(() {
      if (_searchQuery != _searchController.text) {
        setState(() => _searchQuery = _searchController.text);
      }
    });
    if (widget.lockedWorldName != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _loadFromWorld(widget.lockedWorldName!);
      });
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadFromWorld(String worldName) async {
    setState(() {
      _loadingEntities = true;
      _loadError = null;
      _entities = const [];
      _selectedEntityIds.clear();
      _selectedSlugs.clear();
      _selectedSources.clear();
      _sourceWorldName = worldName;
    });
    try {
      final data =
          await ref.read(campaignRepositoryProvider).load(worldName);
      final entitiesRaw =
          (data['entities'] as Map?)?.cast<String, dynamic>() ?? const {};
      final rows = <_EntityRow>[];
      for (final e in entitiesRaw.entries) {
        final m = Map<String, dynamic>.from(e.value as Map);
        final src = (m['source'] as String?) ?? '';
        if (isSrdCard(src)) continue;
        rows.add(_EntityRow(
          id: e.key,
          name: (m['name'] as String?) ?? 'Unknown',
          categorySlug: ((m['type'] as String?) ?? 'npc')
              .toLowerCase()
              .replaceAll(' ', '-'),
          source: src,
          raw: m,
        ));
      }
      rows.sort((a, b) => a.name.compareTo(b.name));

      final schemaJson = data['world_schema'] as Map<String, dynamic>?;
      WorldSchema? schema;
      if (schemaJson != null) {
        try {
          schema = WorldSchema.fromJson(Map<String, dynamic>.from(schemaJson));
        } catch (_) {}
      }

      if (!mounted) return;
      setState(() {
        _entities = rows;
        _sourceSchema = schema;
        _sourceWorldSchemaJson = schemaJson;
        _sourceTemplateId = data['template_id'] as String?;
        _sourceTemplateHash = data['template_hash'] as String?;
        _sourceTemplateOriginalHash =
            data['template_original_hash'] as String?;
        _loadingEntities = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadError = e.toString();
        _loadingEntities = false;
      });
    }
  }

  List<_EntityRow> get _filtered {
    final q = _searchQuery.trim().toLowerCase();
    return _entities.where((r) {
      if (_selectedSlugs.isNotEmpty &&
          !_selectedSlugs.contains(r.categorySlug)) {
        return false;
      }
      if (_selectedSources.isNotEmpty &&
          !_selectedSources.contains(r.source)) {
        return false;
      }
      if (q.isNotEmpty) {
        if (!r.name.toLowerCase().contains(q) &&
            !r.source.toLowerCase().contains(q)) {
          return false;
        }
      }
      return true;
    }).toList();
  }

  Set<String> get _allSources {
    final s = <String>{};
    for (final r in _entities) {
      if (r.source.isNotEmpty) s.add(r.source);
    }
    return s;
  }

  List<EntityCategorySchema> get _categories =>
      _sourceSchema?.categories.where((c) => !c.isArchived).toList() ??
      const [];

  Future<void> _export() async {
    final name = _nameController.text.trim();
    if (name.isEmpty || _selectedEntityIds.isEmpty || _sourceSchema == null) {
      return;
    }
    final repo = ref.read(packageRepositoryProvider);
    final existing = await repo.getAvailable();
    if (existing.contains(name)) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(L10n.of(context)!.packageNameExists(name))),
      );
      return;
    }

    setState(() => _exporting = true);

    try {
      final entitiesMap = <String, dynamic>{};
      for (final r in _entities) {
        if (!_selectedEntityIds.contains(r.id)) continue;
        final m = r.raw;
        entitiesMap[r.id] = {
          'name': m['name'] ?? r.name,
          'type': m['type'] ?? r.categorySlug,
          'source': m['source'] ?? r.source,
          'description': m['description'] ?? '',
          'image_path': m['image_path'] ?? '',
          'images': m['images'] ?? const [],
          'tags': m['tags'] ?? const [],
          'dm_notes': m['dm_notes'] ?? '',
          'pdfs': m['pdfs'] ?? const [],
          'location_id': m['location_id'],
          'attributes': m['attributes'] ?? const {},
        };
      }

      final data = <String, dynamic>{
        'package_id': const Uuid().v4(),
        'package_name': name,
        'created_at': DateTime.now().toIso8601String(),
        'entities': entitiesMap,
        if (_sourceWorldSchemaJson != null)
          'world_schema': _sourceWorldSchemaJson,
        if (_sourceTemplateId != null) 'template_id': _sourceTemplateId,
        if (_sourceTemplateHash != null) 'template_hash': _sourceTemplateHash,
        if (_sourceTemplateOriginalHash != null)
          'template_original_hash': _sourceTemplateOriginalHash,
      };

      await repo.save(name, data);
      ref.invalidate(packageListProvider);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text(
                L10n.of(context)!.exportPackageDone(name, '${entitiesMap.length}'))),
      );
      widget.onExported?.call();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(L10n.of(context)!.exportFailed('$e'))),
      );
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = Theme.of(context).extension<DmToolColors>()!;
    final filtered = _filtered;
    final infoAsync = ref.watch(campaignInfoListProvider);
    final locked = widget.lockedWorldName != null;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (!locked)
          Padding(
            padding: const EdgeInsets.fromLTRB(0, 4, 0, 4),
            child: infoAsync.when(
              data: (worlds) => DropdownButtonFormField<String>(
                initialValue: _sourceWorldName,
                decoration: InputDecoration(
                  labelText: L10n.of(context)!.exportSourceWorld,
                  isDense: true,
                ),
                items: worlds
                    .map((w) => DropdownMenuItem(
                          value: w.name,
                          child: Text(
                              '${w.name}  (${w.templateName})',
                              style: const TextStyle(fontSize: 12)),
                        ))
                    .toList(),
                onChanged: (v) {
                  if (v != null) _loadFromWorld(v);
                },
              ),
              loading: () => const LinearProgressIndicator(),
              error: (e, _) => Text(L10n.of(context)!.hubErrorGeneric('$e')),
            ),
          ),
        if (_sourceWorldName != null && !_loadingEntities)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(
              children: [
                TextField(
                  controller: _searchController,
                  decoration: InputDecoration(
                    hintText: L10n.of(context)!.exportSearchEntities,
                    prefixIcon: const Icon(Icons.search, size: 18),
                    isDense: true,
                    border: const OutlineInputBorder(),
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _categories.isEmpty
                            ? null
                            : () => _openCategoryDialog(palette),
                        icon: const Icon(Icons.filter_list, size: 16),
                        label: Text(
                          _selectedSlugs.isEmpty
                              ? 'All Categories'
                              : '${_selectedSlugs.length}/${_categories.length}',
                          style: const TextStyle(fontSize: 12),
                          overflow: TextOverflow.ellipsis,
                        ),
                        style: OutlinedButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          minimumSize: const Size(0, 32),
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _allSources.isEmpty
                            ? null
                            : () => _openSourceDialog(palette),
                        icon: const Icon(Icons.label_outline, size: 16),
                        label: Text(
                          _selectedSources.isEmpty
                              ? 'All Sources'
                              : '${_selectedSources.length}/${_allSources.length}',
                          style: const TextStyle(fontSize: 12),
                          overflow: TextOverflow.ellipsis,
                        ),
                        style: OutlinedButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          minimumSize: const Size(0, 32),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Text(
                      L10n.of(context)!.exportSelectionSummary('${_selectedEntityIds.length}', '${filtered.length}', '${_entities.length}'),
                      style: TextStyle(
                          fontSize: 11,
                          color: palette.sidebarLabelSecondary),
                    ),
                    const Spacer(),
                    TextButton(
                      onPressed: filtered.isEmpty
                          ? null
                          : () => setState(() {
                                _selectedEntityIds
                                    .addAll(filtered.map((r) => r.id));
                              }),
                      child: Text(L10n.of(context)!.btnSelectAll,
                          style: const TextStyle(fontSize: 11)),
                    ),
                    TextButton(
                      onPressed: _selectedEntityIds.isEmpty
                          ? null
                          : () => setState(_selectedEntityIds.clear),
                      child: Text(L10n.of(context)!.marketplaceFilterClear,
                          style: const TextStyle(fontSize: 11)),
                    ),
                  ],
                ),
              ],
            ),
          ),
        Divider(height: 1, color: palette.sidebarDivider),
        Expanded(
          child: _sourceWorldName == null
              ? Center(
                  child: Text(L10n.of(context)!.exportPickWorld,
                      style: TextStyle(
                          fontSize: 12,
                          color: palette.sidebarLabelSecondary)),
                )
              : _loadingEntities
                  ? const Center(child: CircularProgressIndicator())
                  : _loadError != null
                      ? Center(child: Text(L10n.of(context)!.hubErrorGeneric('$_loadError')))
                      : filtered.isEmpty
                          ? Center(
                              child: Text(L10n.of(context)!.exportNoMatch,
                                  style: TextStyle(
                                      fontSize: 12,
                                      color:
                                          palette.sidebarLabelSecondary)))
                          : ListView.builder(
                              itemCount: filtered.length,
                              itemBuilder: (_, i) {
                                final r = filtered[i];
                                final on =
                                    _selectedEntityIds.contains(r.id);
                                return InkWell(
                                  onTap: () => setState(() {
                                    if (on) {
                                      _selectedEntityIds.remove(r.id);
                                    } else {
                                      _selectedEntityIds.add(r.id);
                                    }
                                  }),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 4, vertical: 4),
                                    child: Row(
                                      children: [
                                        SizedBox(
                                          width: 20,
                                          height: 20,
                                          child: Checkbox(
                                            value: on,
                                            visualDensity:
                                                const VisualDensity(
                                                    horizontal: -4,
                                                    vertical: -4),
                                            materialTapTargetSize:
                                                MaterialTapTargetSize
                                                    .shrinkWrap,
                                            onChanged: (_) => setState(() {
                                              if (on) {
                                                _selectedEntityIds
                                                    .remove(r.id);
                                              } else {
                                                _selectedEntityIds
                                                    .add(r.id);
                                              }
                                            }),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(r.name,
                                                  style: TextStyle(
                                                      fontSize: 13,
                                                      color: palette
                                                          .tabActiveText),
                                                  overflow: TextOverflow
                                                      .ellipsis),
                                              if (r.source.isNotEmpty)
                                                Text(r.source,
                                                    style: TextStyle(
                                                        fontSize: 10,
                                                        color: palette
                                                            .sidebarLabelSecondary),
                                                    overflow: TextOverflow
                                                        .ellipsis),
                                            ],
                                          ),
                                        ),
                                        Text(r.categorySlug,
                                            style: TextStyle(
                                                fontSize: 10,
                                                color: palette
                                                    .sidebarLabelSecondary)),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
        ),
        Divider(height: 1, color: palette.sidebarDivider),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _nameController,
                  decoration: InputDecoration(
                    hintText: L10n.of(context)!.newPackageName,
                    isDense: true,
                    border: const OutlineInputBorder(),
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 8),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.icon(
                onPressed: (_exporting ||
                        _selectedEntityIds.isEmpty ||
                        _sourceSchema == null ||
                        _nameController.text.trim().isEmpty)
                    ? null
                    : _export,
                icon: _exporting
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.upload, size: 16),
                label: Text(_exporting ? 'Exporting…' : 'Export'),
                style: FilledButton.styleFrom(
                    backgroundColor: palette.isStyled ? palette.primaryFill : palette.successBtnBg,
                    foregroundColor: palette.isStyled ? palette.onPrimaryFill : palette.successBtnText),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _openCategoryDialog(DmToolColors palette) async {
    final cats = _categories;
    final working = Set<String>.from(_selectedSlugs);
    await showDialog<void>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(builder: (ctx, setDialogState) {
          return ReadingText(child: AlertDialog(
            title: Text(L10n.of(context)!.filterCategoriesTitle),
            content: SizedBox(
              width: 360,
              height: 420,
              child: ListView.builder(
                itemCount: cats.length,
                itemBuilder: (_, i) {
                  final c = cats[i];
                  final on = working.contains(c.slug);
                  return InkWell(
                    onTap: () => setDialogState(() {
                      if (on) {
                        working.remove(c.slug);
                      } else {
                        working.add(c.slug);
                      }
                    }),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 4, vertical: 2),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 20,
                            height: 20,
                            child: Checkbox(
                              value: on,
                              visualDensity: const VisualDensity(
                                  horizontal: -4, vertical: -4),
                              materialTapTargetSize:
                                  MaterialTapTargetSize.shrinkWrap,
                              onChanged: (_) => setDialogState(() {
                                if (on) {
                                  working.remove(c.slug);
                                } else {
                                  working.add(c.slug);
                                }
                              }),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(c.name,
                                style: const TextStyle(fontSize: 12),
                                overflow: TextOverflow.ellipsis),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => setDialogState(working.clear),
                child: Text(L10n.of(context)!.marketplaceFilterClear),
              ),
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(L10n.of(context)!.btnCancel),
              ),
              FilledButton(
                onPressed: () {
                  setState(() {
                    _selectedSlugs
                      ..clear()
                      ..addAll(working);
                  });
                  Navigator.pop(ctx);
                },
                child: Text(L10n.of(context)!.hubFilterApply),
              ),
            ],
          ));
        });
      },
    );
  }

  Future<void> _openSourceDialog(DmToolColors palette) async {
    final sorted = _allSources.toList()..sort();
    final working = Set<String>.from(_selectedSources);
    await showDialog<void>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(builder: (ctx, setDialogState) {
          return ReadingText(child: AlertDialog(
            title: Text(L10n.of(context)!.filterSourcesTitle),
            content: SizedBox(
              width: 360,
              height: 420,
              child: ListView.builder(
                itemCount: sorted.length,
                itemBuilder: (_, i) {
                  final s = sorted[i];
                  final on = working.contains(s);
                  return InkWell(
                    onTap: () => setDialogState(() {
                      if (on) {
                        working.remove(s);
                      } else {
                        working.add(s);
                      }
                    }),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 4, vertical: 2),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 20,
                            height: 20,
                            child: Checkbox(
                              value: on,
                              visualDensity: const VisualDensity(
                                  horizontal: -4, vertical: -4),
                              materialTapTargetSize:
                                  MaterialTapTargetSize.shrinkWrap,
                              onChanged: (_) => setDialogState(() {
                                if (on) {
                                  working.remove(s);
                                } else {
                                  working.add(s);
                                }
                              }),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(s,
                                style: const TextStyle(fontSize: 12),
                                overflow: TextOverflow.ellipsis),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => setDialogState(working.clear),
                child: Text(L10n.of(context)!.marketplaceFilterClear),
              ),
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(L10n.of(context)!.btnCancel),
              ),
              FilledButton(
                onPressed: () {
                  setState(() {
                    _selectedSources
                      ..clear()
                      ..addAll(working);
                  });
                  Navigator.pop(ctx);
                },
                child: Text(L10n.of(context)!.hubFilterApply),
              ),
            ],
          ));
        });
      },
    );
  }
}
