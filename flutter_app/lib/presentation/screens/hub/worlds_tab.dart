import 'package:flutter/material.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../widgets/content_source_row.dart';
import '../../../application/services/pending_write_buffer.dart';
import '../../../application/providers/account_gate.dart';
import '../../../application/providers/campaign_provider.dart';
import '../../../application/providers/cloud_push_provider.dart';
import '../../../application/services/cloud_pull_service.dart'
    show CloudPullResult, CloudWorld;
import '../../../application/providers/global_loading_provider.dart';
import '../../../application/providers/hub_filter_provider.dart';
import '../../../application/providers/hub_tab_provider.dart';
import '../../../application/providers/marketplace_listing_provider.dart';
import '../../../application/providers/online_worlds_provider.dart';
import '../../../application/providers/package_provider.dart';
import '../../../application/providers/role_provider.dart';
import '../../../application/providers/template_provider.dart';
import '../../../application/providers/ui_state_provider.dart';
import '../../../application/providers/world_join_provider.dart';
import '../../../application/providers/world_membership_provider.dart';
import '../../../core/config/app_paths.dart';
import '../../../data/database/database_provider.dart';
import '../../../domain/entities/online/world_role.dart';
import '../../../domain/entities/schema/builtin/builtin_dnd5e_v2_schema.dart'
    show builtinDnd5eV2SchemaId;
import '../../../domain/entities/schema/world_schema.dart';
import '../../../domain/services/free_template.dart' show isSrdLineage;
import '../../../domain/value_objects/media_kind.dart';
import '../../dialogs/join_world_dialog.dart';
import '../../dialogs/share_link_dialog.dart';
import '../../l10n/app_localizations.dart';
import '../templates/template_styles.dart' show TemplatePill;
import '../../theme/dm_tool_colors.dart';
import '../../widgets/banner_metrics.dart';
import '../../widgets/hub_filter_button.dart';
import '../../widgets/marketplace_panel.dart';
import '../../widgets/online_world_section.dart';
import 'social_tab.dart';
import '../../widgets/metadata_editor_section.dart';
import '../../widgets/metadata_list_tile.dart';
import '../../widgets/save_info_section.dart';
import '../../widgets/world_packages_section.dart';
import '../../../application/services/content_transfer/content_item.dart';
import '../../widgets/content_archive_menu.dart';
import '../../widgets/compactable_button.dart';
import '../../../core/config/supabase_config.dart';
import '../../widgets/cloud_only_section.dart';
import '../../widgets/dispose_on_unmount.dart';
import '../../widgets/primary_action_button.dart';
import '../../widgets/styled/kit.dart';
import '../../widgets/styled/library.dart';
import '../../widgets/styled/relative_day.dart';
import '../../widgets/styled/reading_text.dart';
import '../../../application/providers/joined_world_provider.dart';
import '../../../application/services/joined_world.dart';

class WorldsTab extends ConsumerStatefulWidget {
  const WorldsTab({super.key});

  @override
  ConsumerState<WorldsTab> createState() => _WorldsTabState();
}

class _WorldsTabState extends ConsumerState<WorldsTab> {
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
    ref.invalidate(campaignInfoListProvider);
    ref.invalidate(worldPackageNamesProvider);
    setState(() => _refreshing = false);
  }

  /// Applies the active template/package filter to [all]. Single source of
  /// truth for both the ListView and the index-based Load/Delete handlers.
  List<CampaignInfo> _applyFilter(
    List<CampaignInfo> all,
    HubFilter filter,
    Map<String, Set<String>> worldPkgs,
  ) {
    if (filter.isEmpty) return all;
    return all.where((info) {
      if (filter.templates.isNotEmpty &&
          !filter.templates.contains(
            normalizeTemplateName(info.templateName),
          )) {
        return false;
      }
      if (filter.packages.isNotEmpty) {
        final pkgs = worldPkgs[info.id] ?? const <String>{};
        if (!pkgs.any(filter.packages.contains)) return false;
      }
      return true;
    }).toList();
  }

  /// Filtered campaign list as seen by the UI right now — read from providers
  /// so the Load/Delete handlers index into the same list the user sees.
  /// Seçili dünya — `.dmtz` menüsü kimlik ve isim istiyor.
  CampaignInfo? get _selectedWorld {
    final campaigns = _currentFiltered();
    if (_selectedIndex < 0 || _selectedIndex >= campaigns.length) {
      return null;
    }
    return campaigns[_selectedIndex];
  }

  List<CampaignInfo> _currentFiltered() {
    final all = ref.read(campaignInfoListProvider).valueOrNull ?? const [];
    final filter = ref.read(worldsFilterProvider);
    final worldPkgs =
        ref.read(worldPackageNamesProvider).valueOrNull ?? const {};
    return _applyFilter(all, filter, worldPkgs);
  }

  @override
  Widget build(BuildContext context) {
    final joined =
        ref.watch(joinedWorldIdsProvider).valueOrNull ?? const <String>{};
    final selectedJoined = joined.contains(_selectedWorld?.id);
    final palette = Theme.of(context).extension<DmToolColors>()!;
    final l10n = L10n.of(context)!;
    final campaignInfoList = ref.watch(campaignInfoListProvider);
    final cloudWorlds =
        ref.watch(cloudOnlyWorldsProvider).valueOrNull ?? const <CloudWorld>[];
    final memberWorlds = ref.watch(memberWorldsProvider).valueOrNull ??
        const <({String id, String name})>[];
    final filter = ref.watch(worldsFilterProvider);
    final worldPkgs =
        ref.watch(worldPackageNamesProvider).valueOrNull ??
        const <String, Set<String>>{};
    final allCampaigns = campaignInfoList.valueOrNull ?? const <CampaignInfo>[];
    final templateOptions = <String>{
      for (final c in allCampaigns) normalizeTemplateName(c.templateName),
    }.toList();
    final packageOptions = <String>{
      for (final s in worldPkgs.values) ...s,
    }.toList();

    if (palette.isStyled) {
      return _styledBody(
        l10n,
        _applyFilter(allCampaigns, filter, worldPkgs),
        filter,
        [
          FilterSection(
            label: l10n.filterTemplates,
            options: templateOptions,
            selected: filter.templates,
          ),
          FilterSection(
            label: l10n.filterPackages,
            options: packageOptions,
            selected: filter.packages,
          ),
        ],
        cloudWorlds,
        memberWorlds,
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
                builder: (ctx, c) {
                  final title = Text(
                    l10n.worldsHeading,
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: palette.tabActiveText,
                    ),
                  );
                  final actions = <Widget>[
                    OutlinedButton.icon(
                      onPressed: () {
                        ref.read(socialSubTabProvider.notifier).state =
                            'marketplace';
                        ref.read(hubTabIndexProvider.notifier).state = 0;
                      },
                      icon: const Icon(Icons.storefront, size: 16),
                      label: Text(l10n.hubBtnMarketplace),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        minimumSize: const Size(0, 32),
                        visualDensity: VisualDensity.compact,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                    ),
                    if (ref.watch(
                          surfaceAccessProvider(AppSurface.worldSharing),
                        ) ==
                        SurfaceAccess.open) ...[
                      OutlinedButton.icon(
                        onPressed: () => JoinWorldDialog.show(context),
                        icon: const Icon(Icons.login, size: 16),
                        label: Text(l10n.worldsBtnJoin),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          minimumSize: const Size(0, 32),
                          visualDensity: VisualDensity.compact,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                      ),
                    ],
                    HubFilterButton(
                      totalSelected: filter.totalSelected,
                      sections: [
                        FilterSection(
                          label: l10n.filterTemplates,
                          options: templateOptions,
                          selected: filter.templates,
                        ),
                        FilterSection(
                          label: l10n.filterPackages,
                          options: packageOptions,
                          selected: filter.packages,
                        ),
                      ],
                      onChanged: (sel) {
                        ref.read(worldsFilterProvider.notifier).state =
                            HubFilter(templates: sel[0], packages: sel[1]);
                        setState(() => _selectedIndex = -1);
                      },
                    ),
                    Tooltip(
                      message: l10n.hubTooltipRefresh,
                      child: OutlinedButton(
                        onPressed: _refreshing ? null : _doRefresh,
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 4,
                          ),
                          minimumSize: const Size(32, 32),
                          visualDensity: VisualDensity.compact,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: _refreshing
                            ? const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.refresh, size: 16),
                      ),
                    ),
                    OutlinedButton(
                      onPressed: _openCreateWorldDialog,
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 4,
                        ),
                        minimumSize: const Size(32, 32),
                        visualDensity: VisualDensity.compact,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: const Icon(Icons.add, size: 16),
                    ),
                  ];
                  // Dar ekranda basliktan sonra butonlari alt satira sar.
                  if (c.maxWidth < 480) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        title,
                        const SizedBox(height: 8),
                        Wrap(spacing: 4, runSpacing: 4, children: actions),
                      ],
                    );
                  }
                  return Row(
                    spacing: 4,
                    children: [
                      Expanded(child: title),
                      ...actions,
                    ],
                  );
                },
              ),
              const SizedBox(height: 4),
              Text(
                l10n.worldsSubtitle,
                style: TextStyle(
                  fontSize: 12,
                  color: palette.sidebarLabelSecondary,
                ),
              ),
              const SizedBox(height: 16),

              // Kampanya listesi
              campaignInfoList.when(
                data: (campaigns) {
                  final filtered = _applyFilter(campaigns, filter, worldPkgs);
                  return filtered.isEmpty
                      ? Container(
                          padding: const EdgeInsets.all(24),
                          decoration: BoxDecoration(
                            color: palette.featureCardBg,
                            borderRadius: palette.br,
                            border: Border.all(
                              color: palette.featureCardBorder,
                            ),
                          ),
                          child: Center(
                            child: Text(
                              campaigns.isEmpty
                                  ? l10n.worldsEmpty(AppPaths.worldsDir)
                                  : l10n.hubFilterNoResults,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: palette.sidebarLabelSecondary,
                                fontSize: 12,
                              ),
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
                            final metaAsync = ref.watch(
                              campaignMetadataProvider(info.id),
                            );
                            final meta =
                                metaAsync.valueOrNull ??
                                const <String, dynamic>{};
                            // Online + role indicator: user joined this world
                            // either as DM (publisher) or player. Both cases
                            // land in `onlineWorldIds`; role decides which
                            // icon we render.
                            final onlineIds = ref.watch(onlineWorldIdsProvider);
                            final isOnlineMember = onlineIds.contains(info.id);
                            final role = isOnlineMember
                                ? (ref
                                          .watch(worldRoleProvider(info.id))
                                          .valueOrNull ??
                                      WorldRole.none)
                                : WorldRole.none;
                            return InkWell(
                              borderRadius: palette.br,
                              onTap: () =>
                                  setState(() => _selectedIndex = index),
                              onDoubleTap: () => _loadCampaign(info),
                              child: Container(
                                clipBehavior: Clip.antiAlias,
                                decoration: palette.rowDecoration(selected: isSelected),
                                child: MetadataListTile(
                                  icon: Icons.public,
                                  name: info.name,
                                  subtitle: info.templateName,
                                  description:
                                      (meta['description'] as String?) ?? '',
                                  tags: ((meta['tags'] as List?) ?? const [])
                                      .whereType<String>()
                                      .toList(),
                                  coverImagePath:
                                      (meta['cover_image_path'] as String?) ??
                                      '',
                                  isSelected: isSelected,
                                  palette: palette,
                                  layout: MetadataTileLayout.topBanner,
                                  trailingBadges: [
                                    if (info.isFree) ...[
                                      const SizedBox(width: 8),
                                      TemplatePill(
                                        l10n.freeTemplateBetaBadge,
                                        tooltip: l10n.freeTemplateBetaTooltip,
                                        height: 18,
                                      ),
                                    ],
                                  ],
                                  onShare: SupabaseConfig.isConfigured &&
                                          !info.isFree &&
                                          !joined.contains(info.id) &&
                                          role != WorldRole.player
                                      ? () => shareItemLink(
                                            context,
                                            ref,
                                            itemType: 'world',
                                            localId: info.id,
                                            title: info.name,
                                          )
                                      : null,
                                  onSettings: () =>
                                      showWorldSettingsDialog(
                                        context, ref, info.id, info.name,
                                        readOnly: role == WorldRole.player ||
                                            joined.contains(info.id),
                                      ),
                                  topRightOverlay: isOnlineMember
                                      ? [
                                          _OnlineRoleBadge(
                                            role: role,
                                            palette: palette,
                                          ),
                                        ]
                                      : const [],
                                ),
                              ),
                            );
                          },
                        );
                },
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) => Text(l10n.hubErrorGeneric(e.toString())),
              ),

              const SizedBox(height: 12),

              // Load + Copy + Delete butonları
              Row(
                children: [
                  Expanded(
                    child: PrimaryActionButton(
                      onPressed: _selectedIndex >= 0
                          ? () {
                              final campaigns = _currentFiltered();
                              if (_selectedIndex < campaigns.length)
                                _loadCampaign(campaigns[_selectedIndex]);
                            }
                          : null,
                      icon: Icons.folder_open,
                      label: l10n.worldsBtnLoad,
                    ),
                  ),
                  const SizedBox(width: 8),
                  CompactableButton(
                    onPressed: _selectedIndex >= 0 && !selectedJoined
                        ? _copyWorld
                        : null,
                    icon: const Icon(Icons.content_copy, size: 18),
                    label: L10n.of(context)!.charCopyToWorldAction,
                  ),
                  const SizedBox(width: 8),
                  ContentArchiveMenu(
                    type: ContentItemType.world,
                    selectedId: selectedJoined ? null : _selectedWorld?.id,
                    selectedName: selectedJoined ? null : _selectedWorld?.name,
                  ),
                  const SizedBox(width: 8),
                  CompactableButton(
                    filled: true,
                    onPressed: _selectedIndex >= 0
                        ? () => _deleteWorld()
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

              _cloudSection(l10n, cloudWorlds, memberWorlds),
            ],
          ),
        ),
      ),
    );
  }

  Widget _cloudSection(
    L10n l10n,
    List<CloudWorld> cloudWorlds,
    List<({String id, String name})> memberWorlds,
  ) =>
CloudOnlySection(
                items: {
                  for (final w in cloudWorlds) w.id: w.name,
                  for (final w in memberWorlds) w.id: w.name,
                },
                hint: l10n.cloudOnlyWorldsHint,
                download: (id, onProgress) async {
                  // Oyuncu olarak üyesi olunan dünya: içerik indirilmez,
                  // yalnız kabuk kurulur; kartlar dünya açılınca gelir.
                  if (memberWorlds.any((w) => w.id == id)) {
                    final w = memberWorlds.firstWhere((w) => w.id == id);
                    try {
                      await ref
                          .read(worldJoinServiceProvider)
                          .materializeWorld(w.id, w.name);
                      return const CloudPullResult();
                    } catch (e) {
                      return CloudPullResult(error: e);
                    }
                  }
                  final svc = ref.read(cloudPullServiceProvider);
                  if (svc == null) return const CloudPullResult(skipped: true);
                  return svc.downloadWorld(
                    cloudWorlds.firstWhere((w) => w.id == id),
                    onProgress: onProgress,
                  );
                },
                onDownloaded: () {
                  ref.invalidate(campaignInfoListProvider);
                  // İnen dünya online: rol rozeti, oyuncu ekranı ve paylaş
                  // düğmesinin gizlenmesi bu kümeye bakıyor. DM isteği
                  // onayladığında küme kendiliğinden güncellenmiyor.
                  ref.read(onlineWorldIdsProvider.notifier).refresh();
                },
              );

  void _openMarketplace() {
    ref.read(socialSubTabProvider.notifier).state = 'marketplace';
    ref.read(hubTabIndexProvider.notifier).state = 0;
  }

  /// When the world was last open: its saved view or its last write.
  DateTime? _lastPlayed(CampaignInfo info, Map<String, int> touched) {
    final ms = touched[info.id];
    final seen = ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
    final saved = info.updatedAt?.toLocal();
    if (seen == null || saved == null) return seen ?? saved;
    return seen.isAfter(saved) ? seen : saved;
  }

  /// Rulebook and Gallery: same data and actions, in the library layout.
  /// The world played last leads the page.
  Widget _styledBody(
    L10n l10n,
    List<CampaignInfo> list,
    HubFilter filter,
    List<FilterSection> sections,
    List<CloudWorld> cloudWorlds,
    List<({String id, String name})> memberWorlds,
  ) {
    final touched = ref.watch(
      uiStateProvider.select((s) => s.viewTouchedByWorld),
    );
    final onlineIds = ref.watch(onlineWorldIdsProvider);
    final joinedIds =
        ref.watch(joinedWorldIdsProvider).valueOrNull ?? const <String>{};
    final order = [for (var i = 0; i < list.length; i++) i]
      ..sort((a, b) {
        final ta = _lastPlayed(list[a], touched);
        final tb = _lastPlayed(list[b], touched);
        if (ta == null || tb == null) return tb == null ? (ta == null ? 0 : -1) : 1;
        return tb.compareTo(ta);
      });

    LibraryItem item(int i) {
      final info = list[i];
      final meta =
          ref.watch(campaignMetadataProvider(info.id)).valueOrNull ??
          const <String, dynamic>{};
      final online = onlineIds.contains(info.id);
      final role = online
          ? ref.watch(worldRoleProvider(info.id)).valueOrNull ?? WorldRole.none
          : WorldRole.none;
      final played = _lastPlayed(info, touched);
      void act(VoidCallback f) {
        setState(() => _selectedIndex = i);
        f();
      }

      final joined = joinedIds.contains(info.id);
      return LibraryItem(
        title: info.name,
        subtitle: [
          info.templateName,
          if (played != null) l10n.libLastPlayed(relativeDay(l10n, played)),
        ].where((s) => s.isNotEmpty).join(' · '),
        note: switch (role) {
          WorldRole.dm => l10n.libOnlineDm,
          WorldRole.player => l10n.libOnlinePlayer,
          WorldRole.none => online ? l10n.worldsRoleBadgeNone : null,
        },
        description: (meta['description'] as String?) ?? '',
        art: ArtSource(path: (meta['cover_image_path'] as String?) ?? ''),
        badges: [
          if (info.isFree)
            TemplatePill(
              l10n.freeTemplateBetaBadge,
              tooltip: l10n.freeTemplateBetaTooltip,
              height: 18,
            ),
        ],
        onOpen: () => _loadCampaign(info),
        actions: [
          if (SupabaseConfig.isConfigured &&
              !info.isFree &&
              !joined &&
              role != WorldRole.player)
            StyledAction(
              Icons.ios_share,
              l10n.shareLinkButton,
              () => shareItemLink(
                context,
                ref,
                itemType: 'world',
                localId: info.id,
                title: info.name,
              ),
            ),
          StyledAction(
            Icons.tune,
            l10n.tabSettings,
            () => showWorldSettingsDialog(
              context,
              ref,
              info.id,
              info.name,
              readOnly: role == WorldRole.player || joined,
            ),
          ),
          // Someone else's world is neither copied nor exported.
          if (!joined) ...[
            StyledAction(
              Icons.content_copy,
              l10n.charCopyToWorldAction,
              () => act(_copyWorld),
            ),
            StyledAction(
              Icons.file_upload_outlined,
              l10n.contentArchiveExport,
              () => ContentArchiveMenu(
                type: ContentItemType.world,
                selectedId: info.id,
                selectedName: info.name,
              ).exportFile(context, ref),
            ),
          ],
          StyledAction(
            Icons.delete_outline,
            l10n.btnDelete,
            () => act(_deleteWorld),
            danger: true,
          ),
        ],
      );
    }

    final all = ref.watch(campaignInfoListProvider);
    return StyledLibrary(
      heading: l10n.libYourWorlds,
      intro: l10n.worldsSubtitle,
      feature: true,
      openLabel: l10n.libContinue,
      loading: all.isLoading,
      emptyIcon: Icons.public,
      emptyText: all.valueOrNull?.isEmpty ?? true
          ? l10n.worldsSubtitle
          : l10n.hubFilterNoResults,
      items: [for (final i in order) item(i)],
      create: [
        StyledAction(Icons.add, l10n.worldsCreateTitle, _openCreateWorldDialog),
      ],
      tools: [
        StyledAction(Icons.storefront, l10n.hubBtnMarketplace, _openMarketplace),
        if (ref.watch(surfaceAccessProvider(AppSurface.worldSharing)) ==
            SurfaceAccess.open)
          StyledAction(
            Icons.login,
            l10n.worldsBtnJoin,
            () => JoinWorldDialog.show(context),
          ),
        StyledAction(Icons.filter_alt_outlined, l10n.hubTooltipFilter, () async {
          final sel = await showHubFilterDialog(context, sections: sections);
          if (sel == null || !mounted) return;
          ref.read(worldsFilterProvider.notifier).state = HubFilter(
            templates: sel[0],
            packages: sel[1],
          );
        }, badge: filter.totalSelected),
        StyledAction(Icons.refresh, l10n.libRefresh, _doRefresh),
        StyledAction(
          Icons.file_download_outlined,
          l10n.libImport,
          () => const ContentArchiveMenu(
            type: ContentItemType.world,
          ).importFile(context, ref),
        ),
      ],
      footer: _cloudSection(l10n, cloudWorlds, memberWorlds),
    );
  }

  Future<void> _openCreateWorldDialog() async {
    final palette = Theme.of(context).extension<DmToolColors>()!;
    final l10n = L10n.of(context)!;
    final templatesAsync = [
      ...await ref.read(allTemplatesProvider.future),
      ...await ref.read(userTemplatesProvider.future),
    ];
    if (!mounted) return;
    if (templatesAsync.isEmpty) {
      await showDialog<void>(
        context: context,
        builder: (ctx) => ReadingText(child: AlertDialog(
          title: Text(l10n.worldsNoTemplatesTitle),
          content: Text(l10n.worldsNoTemplatesBody),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(l10n.btnCancel),
            ),
            FilledButton.icon(
              onPressed: () {
                Navigator.pop(ctx);
                ref.read(socialSubTabProvider.notifier).state = 'marketplace';
                ref.read(hubTabIndexProvider.notifier).state = 0;
              },
              icon: const Icon(Icons.storefront, size: 16),
              label: Text(l10n.worldsBtnGoToMarketplace),
            ),
          ],
        )),
      );
      return;
    }
    final seen = <String>{};
    final uniqueTemplates = templatesAsync
        .where((t) => seen.add(t.schemaId))
        .toList();
    final matched = uniqueTemplates
        .where((t) => t.schemaId == _selectedTemplate?.schemaId)
        .firstOrNull;
    _selectedTemplate = matched ?? uniqueTemplates.first;
    _includeSrd = false;
    _nameController.clear();
    final nameFocus = FocusNode();
    // Dialog transition + IME açılışı aynı frame'e binince mobilde gecikme
    // hissediliyor; dialog mount sonrası focus iste.
    Future.delayed(const Duration(milliseconds: 180), () {
      if (nameFocus.canRequestFocus) nameFocus.requestFocus();
    });

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => ReadingText(child: AlertDialog(
          title: Text(l10n.worldsCreateTitle),
          content: SizedBox(
            width: 380,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: _selectedTemplate!.schemaId,
                  decoration: InputDecoration(
                    labelText: l10n.worldsTemplateLabel,
                  ),
                  items: uniqueTemplates
                      .map(
                        (t) => DropdownMenuItem(
                          value: t.schemaId,
                          child: Text(
                            L10n.of(context)!.templateCategoryCount(t.name, '${t.categories.length}'),
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                      )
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
                  decoration: InputDecoration(hintText: l10n.worldsNameHint),
                  onSubmitted: (_) async {
                    Navigator.pop(ctx);
                    await _createCampaign();
                  },
                ),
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
              child: Text(l10n.btnCancel),
            ),
            FilledButton.icon(
              onPressed: () async {
                Navigator.pop(ctx);
                await _createCampaign();
              },
              icon: const Icon(Icons.add, size: 16),
              label: Text(l10n.btnCreate),
              style: FilledButton.styleFrom(
                backgroundColor: palette.isStyled ? palette.primaryFill : palette.successBtnBg,
                foregroundColor: palette.isStyled ? palette.onPrimaryFill : palette.successBtnText,
              ),
            ),
          ],
        )),
      ),
    );
  }

  Future<void> _deleteWorld() async {
    final l10n = L10n.of(context)!;
    final campaigns = _currentFiltered();
    if (_selectedIndex < 0 || _selectedIndex >= campaigns.length) return;
    final name = campaigns[_selectedIndex].name;
    final worldId = campaigns[_selectedIndex].id;
    // Online role decides the UX: a player "deleting" the world is really
    // leaving it — server-side trigger releases their owned characters
    // back into the claim pool, and the local mirror is purged directly
    // (no `.trash/` indirection). DM keeps the existing soft-delete flow.
    // Taze oku: önbellek DM onayından (109) önceki `none`'da kalmış olabilir
    // → oyuncu owner-delete yoluna düşüp "owner değilsiniz" alıyordu.
    // Ağ yoksa provider `none` döner; o zaman önbellekteki role güven.
    final cached = ref.read(worldRoleProvider(worldId)).valueOrNull;
    final fresh = await ref.refresh(worldRoleProvider(worldId).future);
    if (!mounted) return;
    final role = fresh != WorldRole.none ? fresh : cached ?? WorldRole.none;
    // Çevrimdışıyken rol `none` döner; yerel işaret oyuncuyu yine tanır.
    final isPlayer = role == WorldRole.player ||
        (ref.read(joinedWorldIdsProvider).valueOrNull?.contains(worldId) ??
            false);

    // Marketplace listing kontrolü — offline-safe local index okuması.
    // Sadece DM-delete yolunda; player Leave dünyayı silmez, listing'i
    // etkilemez.
    var hasListings = false;
    if (!isPlayer) {
      try {
        final ids = await ref
            .read(marketplaceLinksLocalDsProvider)
            .getOwnedListingIds('world', worldId);
        hasListings = ids.isNotEmpty;
      } catch (_) {
        /* ignore */
      }
    }
    if (!mounted) return;

    showDialog(
      context: context,
      builder: (ctx) => ReadingText(child: AlertDialog(
        title: Text(isPlayer ? l10n.worldsLeaveTitle : l10n.worldsDeleteTitle),
        content: Text(
          isPlayer
              ? l10n.worldsLeaveBody(name)
              : hasListings
              ? '${l10n.worldsDeleteBody(name)}\n\n'
                    '${l10n.worldsDeleteMarketplaceWarning}'
              : l10n.worldsDeleteBody(name),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(l10n.btnCancel),
          ),
          FilledButton(
            onPressed: () async {
              Navigator.pop(ctx);
              final wasOnline = ref
                  .read(onlineWorldIdsProvider)
                  .contains(worldId);
              try {
                if (isPlayer) {
                  await _leaveOnlineAndPurge(worldId);
                } else {
                  await ref
                      .read(activeCampaignProvider.notifier)
                      .delete(worldId);
                  ref.invalidate(trashListProvider);
                }
              } catch (e) {
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(l10n.worldsDeleteFailed(e.toString())),
                    duration: const Duration(seconds: 6),
                  ),
                );
                return;
              }
              ref.invalidate(campaignInfoListProvider);
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      isPlayer
                          ? l10n.worldsLeftSnack(name)
                          : wasOnline
                          ? l10n.worldsDeletedCloudSnack
                          : l10n.worldsDeletedSnack,
                    ),
                    duration: const Duration(seconds: 5),
                  ),
                );
              }
              setState(() => _selectedIndex = -1);
            },
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(
                context,
              ).extension<DmToolColors>()!.dangerBtnBg,
              foregroundColor: Theme.of(
                context,
              ).extension<DmToolColors>()!.dangerBtnText,
            ),
            child: Text(isPlayer ? l10n.worldsBtnLeave : l10n.btnDelete),
          ),
        ],
      )),
    );
  }

  Future<void> _copyWorld() async {
    final campaigns = _currentFiltered();
    final allCampaigns =
        ref.read(campaignInfoListProvider).valueOrNull ?? [];
    if (_selectedIndex < 0 || _selectedIndex >= campaigns.length) return;
    final sourceId = campaigns[_selectedIndex].id;
    final source = campaigns[_selectedIndex].name;

    String dest = '$source (Copy)';
    final existingNames = allCampaigns.map((c) => c.name).toSet();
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
        title: Text(L10n.of(context)!.copyWorldTitle),
        content: TextField(
          controller: controller,
          focusNode: focusNode,
          decoration: InputDecoration(labelText: L10n.of(context)!.newWorldName),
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

    try {
      await ref.read(campaignRepositoryProvider).copy(
            sourceId: sourceId,
            destinationName: newName,
          );
      ref.invalidate(campaignInfoListProvider);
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

  /// Player-side "delete world" path: leave online membership (server-side
  /// trigger releases owned characters back to the claim pool), then purge
  /// the local mirror without going through `.trash/`.
  Future<void> _leaveOnlineAndPurge(String worldId) async {
    try {
      await ref.read(worldMembershipServiceProvider).leaveWorld(worldId);
    } catch (e) {
      // Best effort — proceed with local purge even if leave call fails
      // (e.g. already-removed by DM). Surface for diagnostics.
      debugPrint('leaveWorld error: $e');
    }
    ref.read(onlineWorldIdsProvider.notifier).remove(worldId);
    ref.invalidate(currentWorldRoleProvider);
    ref.invalidate(worldRoleProvider(worldId));
    await ref.read(activeCampaignProvider.notifier).purge(worldId);
    ref.invalidate(packageListProvider);
  }

  Future<void> _loadCampaign(CampaignInfo info) async {
    // Optimistic two-phase open: synchronously flip the active campaign +
    // navigate so the route change happens in the same frame as the tap,
    // then run the heavy flush + file IO in [completeLoad]. Skeletons in
    // the affected tabs watch `activeCampaignLoadingProvider` for the
    // in-between state.
    final notifier = ref.read(activeCampaignProvider.notifier);
    // Açılış-anı rol ipucunu seed et: worlds listesi kartı online world
    // için `worldRoleProvider(id)`'ı zaten watch etmiş → cache hazır.
    // MainScreen ilk frame'de bu ipucuyla player/DM shell seçer.
    final isOnline = ref.read(onlineWorldIdsProvider).contains(info.id);
    // Online world: kartın watch ettiği cache'lenmiş rol (dm/player).
    // Lokal world: kesin DM modu → ipucu dm, splash gösterme.
    ref.read(worldRoleHintProvider.notifier).state = isOnline
        ? ref.read(worldRoleProvider(info.id)).valueOrNull
        : WorldRole.dm;
    notifier.beginLoad(info.id);
    if (!mounted) return;
    context.go('/main');
    final success = await notifier.completeLoad();
    if (!success && mounted) {
      final l10n = L10n.of(context)!;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(l10n.worldsOpenFailed(info.name))));
    }
  }

  Future<void> _createCampaign() async {
    final l10n = L10n.of(context)!;
    final name = _nameController.text.trim();
    if (name.isEmpty) return;
    final templateFinal = _selectedTemplate;
    if (templateFinal == null) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(l10n.worldsInstallTemplate)));
      }
      return;
    }
    final success = await withLoading(
      ref.read(globalLoadingProvider.notifier),
      'create-world-$name',
      l10n.worldsCreatingLoad(name),
      () => ref
          .read(activeCampaignProvider.notifier)
          .create(name, template: templateFinal, includeSrd: _includeSrd),
    );
    ref.invalidate(campaignInfoListProvider);
    if (success && mounted) {
      context.go('/main');
    }
  }
}

/// Small pill rendered on the top-right of an online world card. Shows a
/// cloud glyph plus a role-specific icon (shield for DM, person for player).
/// Colors come from the active theme palette so it adapts across themes.
class _OnlineRoleBadge extends StatelessWidget {
  final WorldRole role;
  final DmToolColors palette;
  const _OnlineRoleBadge({required this.role, required this.palette});

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context)!;
    final (IconData roleIcon, String tooltip) = switch (role) {
      WorldRole.dm => (Icons.shield, l10n.worldsRoleBadgeDm),
      WorldRole.player => (Icons.person, l10n.worldsRoleBadgePlayer),
      WorldRole.none => (Icons.help_outline, l10n.worldsRoleBadgeNone),
    };
    return Tooltip(
      message: tooltip,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        decoration: BoxDecoration(
          color: palette.tabBg.withValues(alpha: 0.85),
          borderRadius: palette.chr,
          border: Border.all(color: palette.featureCardAccent),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.cloud, size: 12, color: palette.featureCardAccent),
            const SizedBox(width: 4),
            Icon(roleIcon, size: 12, color: palette.tabActiveText),
          ],
        ),
      ),
    );
  }
}

/// Dünya ayarları (ad, açıklama, tag, kapak, online, paketler). Hub kartı
/// ve dünya içindeki ayarlar butonu ortak kullanır. [readOnly] —
/// multiplayer dünyada oyuncu: yalnız görüntüler, kaydetmez.
Future<void> showWorldSettingsDialog(
  BuildContext context,
  WidgetRef ref,
  String worldId,
  String worldName, {
  bool readOnly = false,
}) async {
  readOnly = readOnly ||
      await isJoinedWorld(ref.read(appDatabaseProvider), worldId);
  if (!context.mounted) return;
  final l10n = L10n.of(context)!;
  final palette = Theme.of(context).extension<DmToolColors>()!;
  // Açık dünya/paket/karakter ekranından çağrılabilir — bekleyen yazımlar
  // diske insin ki aşağıdaki okuma güncel olsun.
  await ref.read(pendingWriteBufferProvider).flush();

  // Load campaign data and check drift against its source template.
  Map<String, dynamic> data;
  try {
    data = await ref.read(campaignRepositoryProvider).load(worldId);
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.worldsLoadFailed(e.toString()))),
      );
    }
    return;
  }

  // Fetch local updatedAt from the DB row for SaveInfoSection.
  final campaignRow =
      await ref.read(appDatabaseProvider).worldsDao.getById(worldId);
  final localUpdatedAt = campaignRow?.updatedAt;

  if (!context.mounted) return;

  final schemaMap = data['world_schema'] as Map<String, dynamic>?;
  final templateName =
      schemaMap?['name'] as String? ?? l10n.worldsUnknownTemplate;

  // Mutable metadata working copy — committed on Save.
  final existingMeta = data['metadata'];
  final workingMeta = existingMeta is Map
      ? Map<String, dynamic>.from(existingMeta)
      : <String, dynamic>{};
  workingMeta['description'] ??= '';
  workingMeta['tags'] ??= <String>[];
  workingMeta['cover_image_path'] ??= '';
  var workingName = worldName;
  var savedName = worldName;

  await showDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setDialogState) => ReadingText(child: AlertDialog(
        title: Text(l10n.worldsSettingsTitle(savedName)),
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
                  onDescriptionChanged: (v) => workingMeta['description'] = v,
                  onTagsChanged: (v) =>
                      setDialogState(() => workingMeta['tags'] = v),
                  onCoverChanged: (v) => setDialogState(
                    () => workingMeta['cover_image_path'] = v,
                  ),
                  coverKind: MediaKind.worldCover,
                  coverScopeId: worldId,
                  readOnly: readOnly,
                ),
                const SizedBox(height: 12),
                Divider(height: 1, color: palette.featureCardBorder),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Icon(
                      Icons.description,
                      size: 16,
                      color: palette.sidebarLabelSecondary,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      l10n.worldsTemplateLine(templateName),
                      style: TextStyle(
                        fontSize: 13,
                        color: palette.tabActiveText,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                SaveInfoSection(
                  localUpdatedAt: localUpdatedAt,
                ),
                ContentSourceRow(itemType: 'world', localId: worldId),
                // K6: a free template never goes to the marketplace.
                if (!readOnly && schemaMap?['freeRootId'] == null) ...[
                  const SizedBox(height: 12),
                  MarketplacePanel(
                    itemType: 'world',
                    localId: worldId,
                    title: savedName,
                  ),
                ],
                const SizedBox(height: 12),
                Divider(height: 1, color: palette.featureCardBorder),
                const SizedBox(height: 12),
                OnlineWorldSection(
                  campaignId: worldId,
                  campaignName: savedName,
                ),
                const SizedBox(height: 12),
                Divider(height: 1, color: palette.featureCardBorder),
                const SizedBox(height: 12),
                WorldPackagesSection(campaignId: worldId, readOnly: readOnly),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(readOnly ? l10n.btnClose : l10n.btnCancel),
          ),
          if (!readOnly)
          FilledButton(
            onPressed: () async {
              // Ad değiştiyse etiketi güncelle. Kimlik değişmiyor, yani
              // açık dünyayı yeniden yüklemeye gerek yok — yalnız
              // gövdedeki etiket tazeleniyor.
              if (workingName != savedName) {
                try {
                  await ref
                      .read(campaignRepositoryProvider)
                      .renameWorld(worldId, workingName);
                } catch (e) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(L10n.of(context)!.renameFailed('$e'))),
                    );
                  }
                  return;
                }
                if (ref.read(activeCampaignProvider) == worldId) {
                  await ref.read(activeCampaignProvider.notifier).reload();
                }
                savedName = workingName;
                if (ctx.mounted) {
                  setDialogState(() {});
                }
              }
              await updateCampaignMetadata(ref, worldId, workingMeta);
              ref.invalidate(campaignInfoListProvider);
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(l10n.worldsSettingsSaved)),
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
