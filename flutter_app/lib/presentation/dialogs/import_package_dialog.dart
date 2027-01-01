import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/providers/campaign_provider.dart';
import '../../application/providers/entity_provider.dart';
import '../../application/providers/package_link_provider.dart';
import '../../application/providers/package_provider.dart';
import '../../application/services/template_compatibility_service.dart';
import '../../data/database/database_provider.dart';
import '../../domain/entities/package_info.dart';
import '../../domain/entities/schema/template_compatibility.dart';
import '../../domain/entities/schema/world_schema.dart';
import '../l10n/app_localizations.dart';
import '../theme/dm_tool_colors.dart';
import 'export_package_dialog.dart';
import '../widgets/styled/reading_text.dart';

/// Paket / karakter import dialogu — aktif dünyaya paket veya karakter
/// import etmek için. Üstteki segmented control ile kaynak seçilir.
///
/// `viewOnly: true` ile import/remove butonları gizlenir, kaynak seçici de
/// kaldırılır — sadece kurulu paketleri listeler. Player rolünde kullanılır.
class ImportPackageDialog extends ConsumerStatefulWidget {
  final bool viewOnly;
  const ImportPackageDialog({super.key, this.viewOnly = false});

  static Future<void> show(BuildContext context, {bool viewOnly = false}) {
    return showDialog(
      context: context,
      builder: (_) => ImportPackageDialog(viewOnly: viewOnly),
    );
  }

  @override
  ConsumerState<ImportPackageDialog> createState() =>
      _ImportPackageDialogState();
}

class _ImportPackageDialogState extends ConsumerState<ImportPackageDialog> {
  bool _importing = false;
  Set<String> _installedPackageNames = const {};
  bool _exportMode = false;

  @override
  void initState() {
    super.initState();
    _loadInstalled();
  }

  Future<void> _loadInstalled() async {
    final db = ref.read(appDatabaseProvider);
    final campaignId =
        ref.read(activeCampaignProvider.notifier).data?['world_id'] as String?;
    if (campaignId == null) return;
    final rows = await db.installedPackagesDao.getByWorld(campaignId);
    if (!mounted) return;
    setState(() {
      _installedPackageNames = rows.map((r) => r.packageName).toSet();
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context)!;
    final palette = Theme.of(context).extension<DmToolColors>()!;
    final worldSchema = ref.read(worldSchemaProvider);
    final compatService = TemplateCompatibilityService();
    final activeWorld = ref.watch(activeCampaignProvider);
    final canExport = !widget.viewOnly && activeWorld != null;

    return ReadingText(child: AlertDialog(
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(widget.viewOnly
              ? 'Packages'
              : (_exportMode ? 'Export Package' : l10n.importPackageTitle)),
          if (canExport) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _PillTab(
                  label: L10n.of(context)!.btnImport,
                  icon: Icons.download,
                  active: !_exportMode,
                  palette: palette,
                  onTap: _importing
                      ? null
                      : () => setState(() => _exportMode = false),
                ),
                _PillTab(
                  label: L10n.of(context)!.btnExport,
                  icon: Icons.upload,
                  active: _exportMode,
                  palette: palette,
                  onTap: _importing
                      ? null
                      : () => setState(() => _exportMode = true),
                ),
              ],
            ),
          ],
        ],
      ),
      content: SizedBox(
        width: MediaQuery.of(context).size.width < 500
            ? MediaQuery.of(context).size.width - 48
            : 500,
        height: 480,
        child: _exportMode && canExport
            ? ExportPackagePanel(
                lockedWorldName: activeWorld,
                onExported: () {
                  if (mounted) Navigator.pop(context);
                },
              )
            : _packagesBody(l10n, palette, worldSchema, compatService),
      ),
      actions: [
        TextButton(
          onPressed: _importing ? null : () => Navigator.pop(context),
          child: Text(l10n.btnCancel),
        ),
      ],
    ));
  }

  Widget _packagesBody(L10n l10n, DmToolColors palette,
      WorldSchema worldSchema, TemplateCompatibilityService compatService) {
    final packageList = ref.watch(packageListProvider);
    return packageList.when(
      data: (packages) {
        if (packages.isEmpty) {
          return Center(
            child: Text(l10n.noPackages,
                style: TextStyle(color: palette.sidebarLabelSecondary)),
          );
        }
        return ListView.separated(
          itemCount: packages.length,
          separatorBuilder: (_, _) => const SizedBox(height: 6),
          itemBuilder: (context, index) {
            final info = packages[index];
            return _PackageImportCard(
              info: info,
              worldSchema: worldSchema,
              compatService: compatService,
              palette: palette,
              l10n: l10n,
              importing: _importing,
              alreadyInstalled: _installedPackageNames.contains(info.name),
              viewOnly: widget.viewOnly,
              onImport: () => _importPackage(info, worldSchema),
              onRemove: () => _removePackage(info),
            );
          },
        );
      },
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text(L10n.of(context)!.hubErrorGeneric('$e'))),
    );
  }

  Future<void> _removePackage(PackageInfo info) async {
    final palette = Theme.of(context).extension<DmToolColors>()!;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => ReadingText(child: AlertDialog(
        title: Text(L10n.of(context)!.removePackageFromWorldTitle(info.name)),
        content: Text(
          L10n.of(context)!.removePackageFromWorldBody,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(L10n.of(context)!.btnCancel),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: palette.dangerBtnBg),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(L10n.of(context)!.btnRemove),
          ),
        ],
      )),
    );
    if (confirmed != true) return;

    setState(() => _importing = true);
    try {
      final db = ref.read(appDatabaseProvider);
      final pkgRow = await db.packagesDao.getByName(info.name);
      final activeNotifier = ref.read(activeCampaignProvider.notifier);
      final campaignId = activeNotifier.data?['world_id'] as String?;
      if (pkgRow == null || campaignId == null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(L10n.of(context)!.removeMissingContext)),
          );
        }
        return;
      }
      // Only this package — packages it links stay installed (the user removes
      // them explicitly). See [WorldPackageInstaller].
      final result = await ref
          .read(worldPackageInstallerProvider)
          .uninstallFromWorld(worldId: campaignId, packageId: pkgRow.id);
      await activeNotifier.reload();
      await _loadInstalled();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
                L10n.of(context)!.removePackageDone(info.name, '${result.removed}', '${result.detachedSurvived}')),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(L10n.of(context)!.removeFailed('$e'))),
        );
      }
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  Future<void> _importPackage(
      PackageInfo info, WorldSchema worldSchema) async {
    setState(() => _importing = true);

    try {
      final db = ref.read(appDatabaseProvider);
      final pkgRow = await db.packagesDao.getByName(info.name);
      if (pkgRow == null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(L10n.of(context)!.packageNotFound)),
          );
        }
        return;
      }

      final activeNotifier = ref.read(activeCampaignProvider.notifier);
      final campaignId = activeNotifier.data?['world_id'] as String?;
      if (campaignId == null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(L10n.of(context)!.noActiveWorld)),
          );
        }
        return;
      }

      // Live-link install: register the package (and everything it links),
      // then sync each. New pack rows come in as linked entities — pack
      // updates propagate, user edits detach to homebrew.
      final result = await ref
          .read(worldPackageInstallerProvider)
          .installIntoWorld(worldId: campaignId, packageId: pkgRow.id);
      // Reload campaign so the entity provider picks up the new rows.
      await activeNotifier.reload();

      if (mounted) {
        Navigator.pop(context);
        final l10n = L10n.of(context)!;
        final deps = result.dependencyCount;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(deps > 0
                ? '${l10n.importSuccess(result.added)} '
                    '${l10n.packageLinkedAlsoInstalled(deps)}'
                : l10n.importSuccess(result.added)),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(L10n.of(context)!.importFailed('$e'))),
        );
      }
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

}

/// Tek bir paket kartı — uyumluluk bilgisi ile.
class _PackageImportCard extends StatefulWidget {
  final PackageInfo info;
  final WorldSchema worldSchema;
  final TemplateCompatibilityService compatService;
  final DmToolColors palette;
  final L10n l10n;
  final bool importing;
  final bool alreadyInstalled;
  final bool viewOnly;
  final VoidCallback onImport;
  final VoidCallback onRemove;

  const _PackageImportCard({
    required this.info,
    required this.worldSchema,
    required this.compatService,
    required this.palette,
    required this.l10n,
    required this.importing,
    required this.alreadyInstalled,
    required this.onImport,
    required this.onRemove,
    this.viewOnly = false,
  });

  @override
  State<_PackageImportCard> createState() => _PackageImportCardState();
}

class _PackageImportCardState extends State<_PackageImportCard> {
  TemplateCompatibility? _compat;
  bool _expanded = false;
  bool _loading = true;

  /// Packages this one links — they get installed alongside it, so the card
  /// says so before the user commits.
  int _linkedCount = 0;

  @override
  void initState() {
    super.initState();
    _checkCompatibility();
    _countLinks();
  }

  Future<void> _countLinks() async {
    try {
      final container = ProviderScope.containerOf(context, listen: false);
      final closure = await container
          .read(packageLinkServiceProvider)
          .closure(widget.info.name);
      // Closure ends with the package itself.
      if (mounted && closure.length > 1) {
        setState(() => _linkedCount = closure.length - 1);
      }
    } catch (_) {/* links are advisory — never block the card */}
  }

  Future<void> _checkCompatibility() async {
    try {
      final container = ProviderScope.containerOf(context, listen: false);
      final repo = container.read(packageRepositoryProvider);
      final data = await repo.load(widget.info.name);
      final schemaMap = data['world_schema'] as Map<String, dynamic>?;
      if (schemaMap != null && mounted) {
        final pkgSchema =
            WorldSchema.fromJson(Map<String, dynamic>.from(schemaMap));
        final entities = data['entities'];
        final usedSlugs = {
          if (entities is Map)
            for (final e in entities.values)
              if (e is Map && e['type'] is String) e['type'] as String,
        };
        setState(() {
          _compat = widget.compatService.check(
            pkgSchema,
            widget.worldSchema,
            usedCategorySlugs: usedSlugs,
          );
          _loading = false;
        });
        return;
      }
    } catch (_) {}
    if (mounted) {
      setState(() {
        _compat = const TemplateCompatibility(
            level: CompatibilityLevel.incompatible,
            warnings: ['Failed to load package template']);
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = widget.palette;
    final l10n = widget.l10n;

    final isIncompatible = _compat?.level == CompatibilityLevel.incompatible;
    final canImport = !_loading && !widget.importing && _compat != null;

    final hasDetails = _compat != null &&
        (_compat!.warnings.isNotEmpty ||
            _compat!.addedFields.isNotEmpty ||
            _compat!.removedFields.isNotEmpty ||
            _compat!.removedCategories.isNotEmpty ||
            _compat!.addedCategories.isNotEmpty);

    return Container(
      decoration: BoxDecoration(
        color: palette.featureCardBg,
        borderRadius: context.dmRadius(4),
        border: Border.all(color: palette.featureCardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            borderRadius: context.dmRadius(4),
            onTap: hasDetails
                ? () => setState(() => _expanded = !_expanded)
                : null,
            child: Padding(
              padding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(
                children: [
                  Icon(Icons.inventory_2, size: 18, color: palette.tabText),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(widget.info.name,
                            style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                                color: palette.tabActiveText)),
                        Text(
                          '${widget.info.templateName} · ${l10n.packageEntityCount(widget.info.entityCount)}',
                          style: TextStyle(
                              fontSize: 11,
                              color: palette.sidebarLabelSecondary),
                        ),
                        if (_linkedCount > 0)
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.link,
                                  size: 11,
                                  color: palette.featureCardAccent),
                              const SizedBox(width: 3),
                              Text(
                                l10n.packageLinkedAlsoInstalled(_linkedCount),
                                style: TextStyle(
                                    fontSize: 11,
                                    color: palette.featureCardAccent),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (widget.viewOnly)
                    const SizedBox.shrink()
                  else if (widget.alreadyInstalled)
                    SizedBox(
                      height: 28,
                      child: OutlinedButton.icon(
                        onPressed: widget.importing ? null : widget.onRemove,
                        icon: const Icon(Icons.delete_outline, size: 14),
                        label: Text(L10n.of(context)!.btnRemove),
                        style: OutlinedButton.styleFrom(
                          padding:
                              const EdgeInsets.symmetric(horizontal: 10),
                          textStyle: const TextStyle(fontSize: 12),
                          foregroundColor: palette.dangerBtnBg,
                          side: BorderSide(color: palette.dangerBtnBg),
                        ),
                      ),
                    )
                  else
                    SizedBox(
                      height: 28,
                      child: isIncompatible
                          ? OutlinedButton(
                              onPressed: canImport
                                  ? () => _confirmForceImport(context)
                                  : null,
                              style: OutlinedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 12),
                                textStyle: const TextStyle(fontSize: 12),
                                foregroundColor: palette.dangerBtnBg,
                                side: BorderSide(color: palette.dangerBtnBg),
                              ),
                              child: Text(L10n.of(context)!.importForce),
                            )
                          : FilledButton(
                              onPressed: !canImport
                                  ? null
                                  : (_compat!.byKey &&
                                          _compat!.level !=
                                              CompatibilityLevel.perfect)
                                      ? () => _confirmKeyedInstall(context)
                                      : widget.onImport,
                              style: FilledButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 12),
                                textStyle: const TextStyle(fontSize: 12),
                              ),
                              child: Text(l10n.btnImport),
                            ),
                    ),
                  if (hasDetails)
                    Icon(
                      _expanded
                          ? Icons.expand_less
                          : Icons.expand_more,
                      size: 18,
                      color: palette.sidebarLabelSecondary,
                    ),
                ],
              ),
            ),
          ),
          if (_expanded && _compat != null) ...[
            Divider(height: 1, color: palette.featureCardBorder),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (_compat!.warnings.isNotEmpty) ...[
                    Row(
                      children: [
                        Icon(
                          _compat!.level == CompatibilityLevel.incompatible
                              ? Icons.cancel
                              : Icons.warning_amber,
                          size: 13,
                          color: _compat!.level == CompatibilityLevel.incompatible
                              ? palette.dangerBtnBg
                              : palette.uiAutosaveTextEditing,
                        ),
                        const SizedBox(width: 4),
                        Text(l10n.importDifferences,
                            style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: palette.tabActiveText)),
                      ],
                    ),
                    const SizedBox(height: 2),
                    ..._compat!.warnings.map((w) => Padding(
                          padding: const EdgeInsets.only(left: 8, bottom: 1),
                          child: Text('• $w',
                              style: TextStyle(
                                  fontSize: 11,
                                  color: palette.sidebarLabelSecondary)),
                        )),
                    const SizedBox(height: 6),
                  ],
                  if (_compat!.addedFields.isNotEmpty) ...[
                    Text(l10n.importFieldsMissing,
                        style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: palette.tabActiveText)),
                    const SizedBox(height: 2),
                    ..._compat!.addedFields.map((f) => Padding(
                          padding: const EdgeInsets.only(left: 8, bottom: 1),
                          child: Text('• $f',
                              style: TextStyle(
                                  fontSize: 11,
                                  color: palette.sidebarLabelSecondary)),
                        )),
                    const SizedBox(height: 6),
                  ],
                  if (_compat!.removedFields.isNotEmpty) ...[
                    Text(
                        _compat!.byKey
                            ? l10n.freeInstallFields
                            : l10n.importFieldsExtra,
                        style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: palette.tabActiveText)),
                    const SizedBox(height: 2),
                    ..._compat!.removedFields.map((f) => Padding(
                          padding: const EdgeInsets.only(left: 8, bottom: 1),
                          child: Text('• $f',
                              style: TextStyle(
                                  fontSize: 11,
                                  color: palette.sidebarLabelSecondary)),
                        )),
                    const SizedBox(height: 6),
                  ],
                  if (_compat!.removedCategories.isNotEmpty) ...[
                    Text(
                        _compat!.byKey
                            ? l10n.freeInstallCategories
                            : l10n.importCategoriesNotInWorld,
                        style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: palette.tabActiveText)),
                    const SizedBox(height: 2),
                    ..._compat!.removedCategories.map((c) => Padding(
                          padding: const EdgeInsets.only(left: 8, bottom: 1),
                          child: Text('• $c',
                              style: TextStyle(
                                  fontSize: 11,
                                  color: palette.sidebarLabelSecondary)),
                        )),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// D11: paket farklı template'li — eşleşmeyenler listelenir, veri pakette
  /// kalır. Vazgeç / Yine de kur.
  Future<void> _confirmKeyedInstall(BuildContext context) async {
    final l10n = widget.l10n;
    final c = _compat!;
    Widget list(String title, List<String> items) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 12),
            Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
            for (final i in items)
              Padding(
                padding: const EdgeInsets.only(left: 8, top: 2),
                child: Text('• $i'),
              ),
          ],
        );
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => ReadingText(child: AlertDialog(
        title: Text(l10n.freeInstallTitle),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l10n.freeInstallBody),
              if (c.removedCategories.isNotEmpty)
                list(l10n.freeInstallCategories, c.removedCategories),
              if (c.removedFields.isNotEmpty)
                list(l10n.freeInstallFields, c.removedFields),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l10n.btnCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l10n.freeInstallAnyway),
          ),
        ],
      )),
    );
    if (ok == true) widget.onImport();
  }

  void _confirmForceImport(BuildContext context) {
    final palette = widget.palette;
    showDialog<bool>(
      context: context,
      builder: (ctx) => ReadingText(child: AlertDialog(
        title: Row(
          children: [
            Icon(Icons.warning, color: palette.dangerBtnBg, size: 22),
            const SizedBox(width: 8),
            Text(L10n.of(context)!.importForceTitle),
          ],
        ),
        content: Text(
          L10n.of(context)!.importForceBody,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(L10n.of(context)!.btnCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(
              backgroundColor: palette.dangerBtnBg,
              foregroundColor: palette.dangerBtnText,
            ),
            child: Text(L10n.of(context)!.importForceTitle),
          ),
        ],
      )),
    ).then((confirmed) {
      if (confirmed == true) widget.onImport();
    });
  }
}

class _PillTab extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool active;
  final DmToolColors palette;
  final VoidCallback? onTap;

  const _PillTab({
    required this.label,
    required this.icon,
    required this.active,
    required this.palette,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final fg = active ? Colors.white : palette.tabText;
    return InkWell(
      borderRadius: palette.br,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: active ? palette.featureCardAccent : Colors.transparent,
          borderRadius: palette.br,
          border: Border.all(
            color: active ? palette.featureCardAccent : palette.featureCardBorder,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: fg),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: fg,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

