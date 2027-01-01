import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../widgets/styled/kit.dart';
import '../../widgets/styled/library.dart';
import 'package:go_router/go_router.dart';

import '../../widgets/content_source_row.dart';
import '../../../application/services/pending_write_buffer.dart';
import '../../../application/providers/global_loading_provider.dart';
import '../../../application/providers/hub_filter_provider.dart';
import '../../../application/providers/hub_tab_provider.dart';
import '../../../application/providers/marketplace_listing_provider.dart';
import '../../../application/providers/package_link_provider.dart';
import '../../../application/providers/package_provider.dart';
import '../../../application/services/srd_core_package_bootstrap.dart';
import '../../../data/database/database_provider.dart';
import '../../../application/providers/template_provider.dart';
import '../../../application/providers/campaign_provider.dart';
import '../../../domain/entities/package_info.dart';
import '../../../domain/entities/schema/world_schema.dart';
import '../../../domain/entities/schema/builtin/builtin_dnd5e_v2_schema.dart'
    show builtinDnd5eV2SchemaId;
import '../../../domain/services/free_template.dart' show isSrdLineage;
import '../../../domain/value_objects/media_kind.dart';
import '../../l10n/app_localizations.dart';
import '../../theme/dm_tool_colors.dart';
import '../../widgets/banner_metrics.dart';
import '../../widgets/hub_filter_button.dart';
import '../../widgets/marketplace_panel.dart';
import 'social_tab.dart';
import '../../widgets/metadata_editor_section.dart';
import '../../widgets/metadata_list_tile.dart';
import '../../widgets/save_info_section.dart';
import '../../widgets/save_sync_indicator.dart' show PackageOnlineRow;
import '../../../application/services/content_transfer/content_item.dart';
import '../../widgets/content_archive_menu.dart';
import '../../widgets/compactable_button.dart';
import '../../widgets/cloud_only_section.dart';
import '../../../application/providers/cloud_push_provider.dart';
import '../../../application/services/cloud_pull_service.dart'
    show CloudPackage, CloudPullResult;
import '../../../core/utils/error_format.dart';
import '../../widgets/dispose_on_unmount.dart';
import '../../widgets/primary_action_button.dart';
import '../../widgets/styled/reading_text.dart';
import '../../../application/providers/joined_world_provider.dart';
import '../../../application/services/joined_world.dart';

class PackagesTab extends ConsumerStatefulWidget {
  const PackagesTab({super.key});

  @override
  ConsumerState<PackagesTab> createState() => _PackagesTabState();
}

class _PackagesTabState extends ConsumerState<PackagesTab> {
  final _nameController = TextEditingController();
  int _selectedIndex = -1;
  WorldSchema? _selectedTemplate;
  bool _includeSrd = false;
  bool _refreshing = false;

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _doRefresh() async {
    if (_refreshing) return;
    setState(() => _refreshing = true);
    // Bulut çekme yok — yenileme yerel listeyi tazeler.
    if (!mounted) return;
    ref.invalidate(packageListProvider);
    setState(() => _refreshing = false);
  }

  /// Applies the active template filter to [all]. Single source of truth for
  /// both the ListView and the index-based Load/Copy/Delete handlers.
  List<PackageInfo> _applyFilter(List<PackageInfo> all, HubFilter filter) {
    if (filter.templates.isEmpty) return all;
    return all
        .where((info) =>
            filter.templates.contains(normalizeTemplateName(info.templateName)))
        .toList();
  }

  /// Filtered package list as seen by the UI right now.
  /// Seçili paket — `.dmtz` menüsü için. `PackageInfo` id taşımıyor,
  /// isimle eşleşiyoruz (paket isimleri benzersiz).
  PackageInfo? get _selectedPackage {
    final packages = _currentFiltered();
    if (_selectedIndex < 0 || _selectedIndex >= packages.length) {
      return null;
    }
    return packages[_selectedIndex];
  }

  List<PackageInfo> _currentFiltered() {
    final all = ref.read(packageListProvider).valueOrNull ?? const [];
    return _applyFilter(all, ref.read(packagesFilterProvider));
  }

  @override
  Widget build(BuildContext context) {
    final selectedShared =
        (ref.watch(sharedToMePackagesProvider).valueOrNull ?? const <String>{})
            .contains(_selectedPackage?.name);
    final palette = Theme.of(context).extension<DmToolColors>()!;
    final l10n = L10n.of(context)!;
    final packageList = ref.watch(packageListProvider);
    final cloudPackages = ref.watch(cloudOnlyPackagesProvider).valueOrNull ??
        const <CloudPackage>[];
    final filter = ref.watch(packagesFilterProvider);
    final allPackages = packageList.valueOrNull ?? const <PackageInfo>[];
    final templateOptions = <String>{
      for (final p in allPackages) normalizeTemplateName(p.templateName)
    }.toList();

    if (palette.isStyled) {
      return _styledBody(
        l10n,
        _applyFilter(allPackages, filter),
        filter,
        templateOptions,
        cloudPackages,
      );
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: kCardMaxWidth),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              LayoutBuilder(
                builder: (ctx, constraints) {
                  final title = Text(
                    l10n.tabPackages,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: palette.tabActiveText),
                  );
                  final marketBtn = OutlinedButton.icon(
                    onPressed: () {
                      ref.read(socialSubTabProvider.notifier).state = 'marketplace';
                      ref.read(hubTabIndexProvider.notifier).state = 0;
                    },
                    icon: const Icon(Icons.storefront, size: 16),
                    label: Text(L10n.of(context)!.hubBtnMarketplace),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 4),
                      minimumSize: const Size(32, 32),
                      visualDensity: VisualDensity.compact,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                  );
                  final refreshBtn = Tooltip(
                    message: L10n.of(context)!.hubTooltipRefresh,
                    child: OutlinedButton(
                      onPressed: _refreshing ? null : _doRefresh,
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                        minimumSize: const Size(32, 32),
                        visualDensity: VisualDensity.compact,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: _refreshing
                          ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.refresh, size: 16),
                    ),
                  );
                  final addBtn = OutlinedButton(
                    onPressed: _openCreatePackageDialog,
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                      minimumSize: const Size(32, 32),
                      visualDensity: VisualDensity.compact,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: const Icon(Icons.add, size: 16),
                  );
                  return Row(
                    children: [
                      Expanded(child: title),
                      marketBtn,
                      const SizedBox(width: 4),
                      HubFilterButton(
                        totalSelected: filter.totalSelected,
                        sections: [
                          FilterSection(
                            label: l10n.filterTemplates,
                            options: templateOptions,
                            selected: filter.templates,
                          ),
                        ],
                        onChanged: (sel) {
                          ref.read(packagesFilterProvider.notifier).state =
                              HubFilter(templates: sel[0]);
                          setState(() => _selectedIndex = -1);
                        },
                      ),
                      const SizedBox(width: 4),
                      refreshBtn,
                      const SizedBox(width: 4),
                      addBtn,
                    ],
                  );
                },
              ),
              const SizedBox(height: 4),
              Text(L10n.of(context)!.packagesSubtitle,
                  style: TextStyle(
                      fontSize: 12, color: palette.sidebarLabelSecondary)),
              const SizedBox(height: 16),

              // Paket listesi
              packageList.when(
                data: (packages) {
                  final filtered = _applyFilter(packages, filter);
                  return filtered.isEmpty
                    ? Container(
                        padding: const EdgeInsets.all(24),
                        decoration: BoxDecoration(
                          color: palette.featureCardBg,
                          borderRadius: palette.br,
                          border: Border.all(color: palette.featureCardBorder),
                        ),
                        child: Center(
                          child: Text(
                            packages.isEmpty
                                ? l10n.noPackages
                                : l10n.hubFilterNoResults,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                                color: palette.sidebarLabelSecondary,
                                fontSize: 12),
                          ),
                        ),
                      )
                    : ListView.separated(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: filtered.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 4),
                        itemBuilder: (context, index) {
                          final info = filtered[index];
                          final isSelected = index == _selectedIndex;
                          final isBuiltin = isBuiltinPackageName(info.name);
                          // H5: narrow watch to `valueOrNull` only. The
                          // loading/error transitions of the metadata
                          // future no longer trigger a tile rebuild —
                          // only when the resolved metadata map flips.
                          final meta = ref.watch(
                            packageMetadataProvider(info.name)
                                .select((a) => a.valueOrNull ?? const <String, dynamic>{}),
                          );
                          final isAssets =
                              meta['installed_from'] == 'assets';
                          final subtitle = isBuiltin
                              ? 'Built-in · ${info.templateName} · ${l10n.packageEntityCount(info.entityCount)}'
                              : isAssets
                                  ? '(assets) · ${info.templateName} · ${l10n.packageEntityCount(info.entityCount)}'
                                  : '${info.templateName} · ${l10n.packageEntityCount(info.entityCount)}';
                          return InkWell(
                            borderRadius: palette.br,
                            onTap: () =>
                                setState(() => _selectedIndex = index),
                            onDoubleTap: () => _loadPackage(info.name),
                            child: Container(
                              clipBehavior: Clip.antiAlias,
                              decoration: palette.rowDecoration(selected: isSelected),
                              child: MetadataListTile(
                                icon: isBuiltin
                                    ? Icons.auto_stories
                                    : Icons.inventory_2,
                                name: info.name,
                                subtitle: subtitle,
                                description:
                                    (meta['description'] as String?) ?? '',
                                tags: ((meta['tags'] as List?) ?? const [])
                                    .whereType<String>()
                                    .toList(),
                                coverImagePath:
                                    (meta['cover_image_path'] as String?) ?? '',
                                coverAssetPath: isBuiltin
                                    ? 'assets/first_party/banners/dnd5e-package-builtin.jpg'
                                    : null,
                                isSelected: isSelected,
                                palette: palette,
                                layout: MetadataTileLayout.topBanner,
                                onSettings: () =>
                                    showPackageSettingsDialog(context, ref, info.name),
                              ),
                            ),
                          );
                        },
                      );
                },
                loading: () =>
                    const Center(child: CircularProgressIndicator()),
                error: (e, _) => Text(L10n.of(context)!.hubErrorGeneric('$e')),
              ),

              const SizedBox(height: 12),

              // Load + Delete butonları
              Row(
                children: [
                  Expanded(
                    child: PrimaryActionButton(
                      onPressed: _selectedIndex >= 0
                          ? () {
                              final packages = _currentFiltered();
                              if (_selectedIndex < packages.length) {
                                _loadPackage(packages[_selectedIndex].name);
                              }
                            }
                          : null,
                      icon: Icons.folder_open,
                      label: L10n.of(context)!.loadPackage,
                    ),
                  ),
                  const SizedBox(width: 8),
                  CompactableButton(
                    onPressed: _selectedIndex >= 0 && !selectedShared
                        ? _copyPackage
                        : null,
                    icon: const Icon(Icons.content_copy, size: 18),
                    label: L10n.of(context)!.charCopyToWorldAction,
                  ),
                  const SizedBox(width: 8),
                  ContentArchiveMenu(
                    type: ContentItemType.package,
                    selectedName:
                        selectedShared ? null : _selectedPackage?.name,
                  ),
                  const SizedBox(width: 8),
                  CompactableButton(
                    filled: true,
                    onPressed: _selectedIndex >= 0 && !_isBuiltinSelected()
                        ? () => _deletePackage()
                        : null,
                    icon: const Icon(Icons.delete_outline, size: 18),
                    label: l10n.btnDelete,
                    style: FilledButton.styleFrom(
                      backgroundColor: palette.dangerBtnBg,
                      foregroundColor: palette.dangerBtnText,
                    ),
                  ),
                ],
              ),

              _cloudSection(l10n, cloudPackages),
            ],
          ),
        ),
      ),
    );
  }

  Widget _cloudSection(L10n l10n, List<CloudPackage> cloudPackages) =>
      CloudOnlySection(
        items: {for (final p in cloudPackages) p.id: p.name},
        hint: l10n.cloudOnlyPackagesHint,
        download: (id, onProgress) async {
          final svc = ref.read(cloudPullServiceProvider);
          if (svc == null) return const CloudPullResult(skipped: true);
          return svc.downloadPackage(
            cloudPackages.firstWhere((p) => p.id == id),
            onProgress: onProgress,
          );
        },
        onDownloaded: () => ref.invalidate(packageListProvider),
      );

  /// Rulebook and Gallery: the library layout.
  Widget _styledBody(
    L10n l10n,
    List<PackageInfo> list,
    HubFilter filter,
    List<String> templateOptions,
    List<CloudPackage> cloudPackages,
  ) {
    final shared =
        ref.watch(sharedToMePackagesProvider).valueOrNull ?? const <String>{};
    LibraryItem item(int i) {
      final info = list[i];
      final builtin = isBuiltinPackageName(info.name);
      final meta = ref.watch(
        packageMetadataProvider(
          info.name,
        ).select((a) => a.valueOrNull ?? const <String, dynamic>{}),
      );
      void act(VoidCallback f) {
        setState(() => _selectedIndex = i);
        f();
      }

      return LibraryItem(
        title: info.name,
        subtitle: [
          l10n.packageEntityCount(info.entityCount),
          info.templateName,
        ].where((s) => s.isNotEmpty).join(' · '),
        description: (meta['description'] as String?) ?? '',
        art: ArtSource(
          path: (meta['cover_image_path'] as String?) ?? '',
          asset: builtin
              ? 'assets/first_party/banners/dnd5e-package-builtin.jpg'
              : null,
          icon: builtin ? Icons.auto_stories : Icons.inventory_2,
        ),
        onOpen: () => _loadPackage(info.name),
        actions: [
          StyledAction(
            Icons.tune,
            l10n.tabSettings,
            () => showPackageSettingsDialog(context, ref, info.name),
          ),
          // A package shared from someone else's world stays there.
          if (!shared.contains(info.name)) ...[
            StyledAction(
              Icons.content_copy,
              l10n.charCopyToWorldAction,
              () => act(_copyPackage),
            ),
            StyledAction(
              Icons.file_upload_outlined,
              l10n.contentArchiveExport,
              () => ContentArchiveMenu(
                type: ContentItemType.package,
                selectedName: info.name,
              ).exportFile(context, ref),
            ),
          ],
          if (!builtin)
            StyledAction(
              Icons.delete_outline,
              l10n.btnDelete,
              () => act(_deletePackage),
              danger: true,
            ),
        ],
      );
    }

    final all = ref.watch(packageListProvider);
    return StyledLibrary(
      heading: l10n.tabPackages,
      intro: l10n.packagesSubtitle,
      posterAspect: 1.25,
      openLabel: l10n.loadPackage,
      loading: all.isLoading,
      emptyIcon: Icons.inventory_2_outlined,
      emptyText: all.valueOrNull?.isEmpty ?? true
          ? l10n.noPackages
          : l10n.hubFilterNoResults,
      items: [for (var i = 0; i < list.length; i++) item(i)],
      create: [
        StyledAction(Icons.add, l10n.packageCreate, _openCreatePackageDialog),
      ],
      tools: [
        StyledAction(Icons.storefront, l10n.hubBtnMarketplace, () {
          ref.read(socialSubTabProvider.notifier).state = 'marketplace';
          ref.read(hubTabIndexProvider.notifier).state = 0;
        }),
        StyledAction(Icons.filter_alt_outlined, l10n.hubTooltipFilter, () async {
          final sel = await showHubFilterDialog(
            context,
            sections: [
              FilterSection(
                label: l10n.filterTemplates,
                options: templateOptions,
                selected: filter.templates,
              ),
            ],
          );
          if (sel == null || !mounted) return;
          ref.read(packagesFilterProvider.notifier).state = HubFilter(
            templates: sel[0],
          );
        }, badge: filter.totalSelected),
        StyledAction(Icons.refresh, l10n.libRefresh, _doRefresh),
        StyledAction(
          Icons.file_download_outlined,
          l10n.libImport,
          () => const ContentArchiveMenu(
            type: ContentItemType.package,
          ).importFile(context, ref),
        ),
      ],
      footer: _cloudSection(l10n, cloudPackages),
    );
  }

  Future<void> _openCreatePackageDialog() async {
    final l10n = L10n.of(context)!;
    final palette = Theme.of(context).extension<DmToolColors>()!;
    final templates = [
      ...await ref.read(allTemplatesProvider.future),
      ...await ref.read(userTemplatesProvider.future),
    ];
    if (!mounted) return;
    if (templates.isEmpty) {
      await showDialog<void>(
        context: context,
        builder: (ctx) => ReadingText(child: AlertDialog(
          title: Text(L10n.of(context)!.worldsNoTemplatesTitle),
          content: Text(
              L10n.of(context)!.packagesNoTemplatesBody),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(L10n.of(context)!.btnCancel)),
            FilledButton.icon(
              onPressed: () {
                Navigator.pop(ctx);
                ref.read(socialSubTabProvider.notifier).state = 'marketplace';
                ref.read(hubTabIndexProvider.notifier).state = 0;
              },
              icon: const Icon(Icons.storefront, size: 16),
              label: Text(L10n.of(context)!.worldsBtnGoToMarketplace),
            ),
          ],
        )),
      );
      return;
    }
    final seen = <String>{};
    final uniqueTemplates =
        templates.where((t) => seen.add(t.schemaId)).toList();
    final matched = uniqueTemplates
        .where((t) => t.schemaId == _selectedTemplate?.schemaId)
        .firstOrNull;
    _selectedTemplate = matched ?? uniqueTemplates.first;
    _includeSrd = false;
    _nameController.clear();
    final nameFocus = FocusNode();
    Future.delayed(const Duration(milliseconds: 180), () {
      if (nameFocus.canRequestFocus) nameFocus.requestFocus();
    });

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => ReadingText(child: AlertDialog(
          title: Text(l10n.packageCreate),
          content: SizedBox(
            width: 380,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: _selectedTemplate!.schemaId,
                  decoration: InputDecoration(labelText: L10n.of(context)!.worldsTemplateLabel),
                  items: uniqueTemplates
                      .map((t) => DropdownMenuItem(
                            value: t.schemaId,
                            child: Text(
                                L10n.of(context)!.templateCategoryCount(t.name, '${t.categories.length}'),
                                style: const TextStyle(fontSize: 12)),
                          ))
                      .toList(),
                  onChanged: (id) {
                    if (id == null) return;
                    for (final t in uniqueTemplates) {
                      if (t.schemaId == id) {
                        setLocal(() => _selectedTemplate = t);
                        break;
                      }
                    }
                  },
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _nameController,
                  focusNode: nameFocus,
                  decoration: InputDecoration(hintText: l10n.packageName),
                  onSubmitted: (_) async {
                    Navigator.pop(ctx);
                    await _createPackage();
                  },
                ),
                // Same choice as a new world: the SRD cards shown in the
                // package as references (never copied into it).
                if (_selectedTemplate!.schemaId == builtinDnd5eV2SchemaId ||
                    isSrdLineage(_selectedTemplate!))
                  CheckboxListTile(
                    value: _includeSrd,
                    onChanged: (v) =>
                        setLocal(() => _includeSrd = v ?? false),
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    title: Text(
                      l10n.worldsIncludeSrd,
                      style: const TextStyle(fontSize: 13),
                    ),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(L10n.of(context)!.btnCancel)),
            FilledButton.icon(
              onPressed: () async {
                Navigator.pop(ctx);
                await _createPackage();
              },
              icon: const Icon(Icons.add, size: 16),
              label: Text(l10n.btnCreate),
              style: FilledButton.styleFrom(
                  backgroundColor: palette.isStyled ? palette.primaryFill : palette.successBtnBg,
                  foregroundColor: palette.isStyled ? palette.onPrimaryFill : palette.successBtnText),
            ),
          ],
        )),
      ),
    );
  }

  Future<void> _copyPackage() async {
    final packages = _currentFiltered();
    // Collision detection must consider ALL packages, not just the filtered view.
    final allPackages = ref.read(packageListProvider).valueOrNull ?? [];
    if (_selectedIndex < 0 || _selectedIndex >= packages.length) return;
    final source = packages[_selectedIndex].name;

    // Suggest a unique destination name. For the built-in pack the convention
    // is "<name> (Copy)"; on collisions append " (Copy 2)", " (Copy 3)", …
    String dest = source == srdCorePackageName
        ? '$source (Copy)'
        : '$source (Copy)';
    final existingNames =
        allPackages.map((p) => p.name).toSet();
    var n = 2;
    while (existingNames.contains(dest)) {
      dest = '$source (Copy $n)';
      n++;
    }

    final controller = TextEditingController(text: dest);
    final focusNode = FocusNode();
    Future.delayed(const Duration(milliseconds: 180), () {
      if (focusNode.canRequestFocus) focusNode.requestFocus();
    });
    final newName = await showDialog<String>(
      context: context,
      builder: (ctx) => DisposeOnUnmount(
        owned: [controller, focusNode],
        child: ReadingText(child: AlertDialog(
        title: Text(L10n.of(context)!.copyPackageTitle),
        content: TextField(
          controller: controller,
          focusNode: focusNode,
          decoration: InputDecoration(labelText: L10n.of(context)!.newPackageName),
          onSubmitted: (v) => Navigator.pop(ctx, v.trim()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(L10n.of(context)!.btnCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: Text(L10n.of(context)!.charCopyToWorldAction),
          ),
        ],
      )),
      ),
    );
    if (newName == null || newName.isEmpty) return;
    if (existingNames.contains(newName)) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(L10n.of(context)!.packageNameExists(newName))),
        );
      }
      return;
    }

    try {
      await ref.read(packageRepositoryProvider).copy(
            sourceName: source,
            destinationName: newName,
          );
      ref.invalidate(packageListProvider);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(L10n.of(context)!.copiedFromTo(source, newName))),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(L10n.of(context)!.copyFailed('$e'))),
        );
      }
    }
  }

  bool _isBuiltinSelected() {
    final packages = _currentFiltered();
    if (_selectedIndex < 0 || _selectedIndex >= packages.length) return false;
    return isBuiltinPackageName(packages[_selectedIndex].name);
  }

  Future<void> _deletePackage() async {
    final packages = _currentFiltered();
    if (_selectedIndex < 0 || _selectedIndex >= packages.length) return;
    final name = packages[_selectedIndex].name;
    final l10n = L10n.of(context)!;

    // Marketplace listing kontrolü — offline-safe local index okuması.
    var hasListings = false;
    try {
      final ids = await ref
          .read(marketplaceLinksLocalDsProvider)
          .getOwnedListingIds('package', name);
      hasListings = ids.isNotEmpty;
    } catch (_) {/* ignore */}

    // Deleting a linked-to package is allowed — the links just stop resolving
    // (soft-ref semantics), so warn rather than block.
    var linkWarning = '';
    try {
      final linkers =
          await ref.read(packageLinkServiceProvider).reverseLinks(name);
      if (linkers.isNotEmpty) {
        linkWarning = l10n.packageDeleteLinkedWarning(
          linkers.length,
          linkers.map((p) => p.name).join(', '),
        );
      }
    } catch (_) {/* ignore */}
    if (!mounted) return;

    showDialog(
      context: context,
      builder: (ctx) => ReadingText(child: AlertDialog(
        title: Text(l10n.packageDelete),
        content: Text([
          l10n.packageDeleteConfirm(name),
          if (hasListings) l10n.packageDeleteMarketplaceWarning,
          if (linkWarning.isNotEmpty) linkWarning,
        ].join('\n\n')),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(l10n.btnCancel)),
          FilledButton(
            onPressed: () async {
              Navigator.pop(ctx);
              try {
                await ref.read(activePackageProvider.notifier).delete(name);
              } catch (e) {
                // Online paketin bulut kopyası silinemedi — yerel de
                // silinmedi (bkz. ActivePackageNotifier.delete).
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                      content: Text(l10n.worldsDeleteFailed(formatError(e)))));
                }
                return;
              }
              ref.invalidate(packageListProvider);
              ref.invalidate(trashListProvider);
              setState(() => _selectedIndex = -1);
            },
            style: FilledButton.styleFrom(
              backgroundColor:
                  Theme.of(context).extension<DmToolColors>()!.dangerBtnBg,
              foregroundColor:
                  Theme.of(context).extension<DmToolColors>()!.dangerBtnText,
            ),
            child: Text(l10n.btnDelete),
          ),
        ],
      )),
    );
  }

  Future<void> _loadPackage(String name) async {
    final l10n = L10n.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    var synced = true;
    final success = await withLoading(
      ref.read(globalLoadingProvider.notifier),
      'open-package-$name',
      l10n.loadingOpeningPackage(name),
      () async {
        // Faz 5c — online paket açılmadan önce bulutla uzlaşır; offline
        // pakette hiçbir şey yapmaz.
        synced = await ref.read(cloudPushPumpProvider).syncPackage(name);
        return ref.read(activePackageProvider.notifier).load(name);
      },
    );
    // Faz 9 — zaman aşımında sessizce yerel halle açılmasın.
    if (!synced) {
      messenger.showSnackBar(SnackBar(content: Text(l10n.packageSyncTimedOut)));
    }
    if (!success || !mounted) return;
    if (mounted) context.go('/package');
  }

  Future<void> _createPackage() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) return;
    final l10n = L10n.of(context)!;
    final packages = ref.read(packageListProvider).valueOrNull ?? [];
    if (packages.any((p) => p.name == name)) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(l10n.packageAlreadyExists)));
      }
      return;
    }

    final templateFinal = _selectedTemplate;
    final includeSrd = _includeSrd &&
        templateFinal != null &&
        (templateFinal.schemaId == builtinDnd5eV2SchemaId ||
            isSrdLineage(templateFinal));
    final success = await withLoading(
      ref.read(globalLoadingProvider.notifier),
      'create-package-$name',
      L10n.of(context)!.loadingCreatingPackage(name),
      () => ref
          .read(activePackageProvider.notifier)
          .create(name, template: templateFinal, includeSrd: includeSrd),
    );
    if (success) {
      ref.invalidate(packageListProvider);
      if (mounted) context.go('/package');
    }
  }
}

/// Paket ayarları (ad, açıklama, tag, kapak, online). Hub kartı ve paket
/// ekranındaki ayarlar butonu ortak kullanır.
Future<void> showPackageSettingsDialog(
  BuildContext context,
  WidgetRef ref,
  String packageName,
) async {
  final l10n = L10n.of(context)!;
  final palette = Theme.of(context).extension<DmToolColors>()!;
  // Açık dünya/paket/karakter ekranından çağrılabilir — bekleyen yazımlar
  // diske insin ki aşağıdaki okuma güncel olsun.
  await ref.read(pendingWriteBufferProvider).flush();

  Map<String, dynamic> data;
  try {
    data = await ref.read(packageRepositoryProvider).load(packageName);
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(L10n.of(context)!.packageLoadFailed('$e'))),
      );
    }
    return;
  }

  final shared = (await sharedToMePackageNames(ref.read(appDatabaseProvider)))
      .contains(packageName);

  // Fetch local updatedAt from the DB row for SaveInfoSection.
  final packageRow =
      await ref.read(appDatabaseProvider).packagesDao.getByName(packageName);
  final localUpdatedAt = packageRow?.updatedAt;
  if (!context.mounted) return;

  final schemaMap = data['world_schema'] as Map<String, dynamic>?;
  final templateName = schemaMap?['name'] as String? ?? 'Unknown';

  final existingMeta = data['metadata'];
  final workingMeta = existingMeta is Map
      ? Map<String, dynamic>.from(existingMeta)
      : <String, dynamic>{};
  workingMeta['description'] ??= '';
  workingMeta['tags'] ??= <String>[];
  workingMeta['cover_image_path'] ??= '';
  var workingName = packageName;

  await showDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setDialogState) => ReadingText(child: AlertDialog(
      title: Text(L10n.of(context)!.worldsSettingsTitle(packageName)),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            MetadataEditorSection(
              showNameField: true,
              name: workingName,
              description: workingMeta['description'] as String? ?? '',
              tags: ((workingMeta['tags'] as List?) ?? const [])
                  .whereType<String>()
                  .toList(),
              coverImagePath:
                  workingMeta['cover_image_path'] as String? ?? '',
              onNameChanged: (v) => workingName = v,
              onDescriptionChanged: (v) =>
                  workingMeta['description'] = v,
              onTagsChanged: (v) =>
                  setDialogState(() => workingMeta['tags'] = v),
              onCoverChanged: (v) => setDialogState(
                  () => workingMeta['cover_image_path'] = v),
              coverKind: MediaKind.packageCover,
              coverScopeId: packageName,
            ),
            const SizedBox(height: 12),
            Divider(height: 1, color: palette.featureCardBorder),
            const SizedBox(height: 12),
            Row(
              children: [
                Icon(Icons.description, size: 16, color: palette.sidebarLabelSecondary),
                const SizedBox(width: 6),
                Text(L10n.of(context)!.worldsTemplateLine(templateName),
                    style: TextStyle(fontSize: 13, color: palette.tabActiveText)),
              ],
            ),
            const SizedBox(height: 12),
            SaveInfoSection(
              localUpdatedAt: localUpdatedAt,
            ),
            // Faz 5e — paketi hub'dan online yapmak / yerele almak.
            if (packageRow != null) ...[
              const SizedBox(height: 12),
              PackageOnlineRow(palette: palette, packageId: packageRow.id),
            ],
            ContentSourceRow(itemType: 'package', localId: packageName),
            // K6: a free template never goes to the marketplace.
            if (schemaMap?['freeRootId'] == null) ...[
              const SizedBox(height: 12),
              if (!shared)
                MarketplacePanel(
                itemType: 'package',
                localId: packageName,
                title: packageName,
              ),
            ],
          ],
        ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: Text(l10n.btnCancel),
        ),
        FilledButton(
          onPressed: () async {
            // Ad değiştiyse adı yeniden adlandır.
            if (workingName != packageName) {
              try {
                await ref.read(packageRepositoryProvider).renamePackage(
                      packageName,
                      workingName,
                    );
              } catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(L10n.of(context)!.renameFailed('$e'))),
                  );
                }
                return;
              }
              await ref.read(marketplaceLinksLocalDsProvider).move(
                    itemType: 'package',
                    from: packageName,
                    to: workingName,
                  );
              ref.invalidate(marketplaceSourceProvider);
              // Aktif paket yeniden adlandırıldıysa provider'ı güncelle.
              if (ref.read(activePackageProvider) == packageName) {
                await ref
                    .read(activePackageProvider.notifier)
                    .load(workingName);
              }
              packageName = workingName;
              if (ctx.mounted) {
                setDialogState(() {});
              }
            }
            await updatePackageMetadata(ref, packageName, workingMeta);
            ref.invalidate(packageListProvider);
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text(l10n.settingsSaved)),
              );
            }
          },
          child: Text(l10n.btnSave),
        ),
      ],
    )),
    ),
  );
}
