import 'package:collection/collection.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../widgets/styled/kit.dart';
import '../../widgets/styled/library.dart';
import 'package:go_router/go_router.dart';

import '../../widgets/content_source_row.dart';
import '../../../application/services/pending_write_buffer.dart';
import '../../../application/providers/auth_provider.dart';
import '../../../application/providers/campaign_provider.dart';
import '../../../application/providers/character_provider.dart';
import '../../../application/providers/entity_provider.dart';
import '../../../application/providers/hub_filter_provider.dart';
import '../../../application/providers/hub_tab_provider.dart';
import '../../../application/providers/marketplace_listing_provider.dart';
import '../../../application/providers/role_provider.dart';
import '../../../application/services/builtin_srd_entities.dart';
import '../../../application/services/package_source_entities.dart';
import '../../../domain/entities/character.dart';
import '../../../domain/entities/character_ext.dart';
import '../../../domain/entities/entity.dart';
import '../../../domain/value_objects/media_kind.dart';
import '../../l10n/app_localizations.dart';
import '../../theme/dm_tool_colors.dart';
import '../../widgets/banner_metrics.dart';
import '../../widgets/character_stat_chips.dart';
import '../../widgets/hub_filter_button.dart';
import '../../widgets/marketplace_panel.dart';
import 'social_tab.dart';
import '../../widgets/metadata_editor_section.dart';
import '../../widgets/metadata_list_tile.dart';
import '../../widgets/save_info_section.dart';
import '../../widgets/save_sync_indicator.dart' show CharacterOnlineRow;
import '../../widgets/cloud_only_section.dart';
import '../../widgets/compactable_button.dart';
import '../../widgets/content_archive_menu.dart';
import '../../../application/services/content_transfer/content_item.dart';
import '../../../application/providers/cloud_push_provider.dart';
import '../../../application/services/cloud_pull_service.dart';
import '../../../data/database/database_provider.dart';
import '../../widgets/dispose_on_unmount.dart';
import '../../widgets/primary_action_button.dart';
import '../../widgets/styled/reading_text.dart';

/// View + manage all characters across worlds. Creation also available here;
/// per-world creation lives in the campaign Characters sidebar.
class CharactersTab extends ConsumerStatefulWidget {
  const CharactersTab({super.key});

  @override
  ConsumerState<CharactersTab> createState() => _CharactersTabState();
}

class _CharactersTabState extends ConsumerState<CharactersTab> {
  // U2: ValueNotifier — seçim değişimi tüm tab build()'ini değil yalnızca
  // satır + aksiyon paneli VLB'lerini rebuild eder (100+ karakterde kritik).
  final ValueNotifier<int> _selectedIndex = ValueNotifier<int>(-1);
  bool _releasing = false;
  bool _refreshing = false;

  @override
  void dispose() {
    _selectedIndex.dispose();
    super.dispose();
  }

  Future<void> _doRefresh() async {
    if (_refreshing) return;
    setState(() => _refreshing = true);
    // Bulut çekme yok — yenileme yerel listeyi tazeler.
    if (!mounted) return;
    // `invalidate` yerine `refresh()`: invalidate notifier'ı yok edip yenisini
    // `AsyncValue.loading()` ile kurar → liste bir frame boş kalır → karakter
    // "gelip kayboluyor" titremesi. `refresh()` = `_load()`, loading emit
    // etmez; mevcut data state'i diskten yeniden yükleyerek günceller.
    await ref.read(characterListProvider.notifier).refresh();
    if (!mounted) return;
    setState(() => _refreshing = false);
  }

  /// Char tab visibility is own-only: signed-in users see characters whose
  /// `ownerId == auth.uid`. Pre-auth (offline) data has `ownerId == null`
  /// AND `selfUid == null` — treat that as owned so the local-only flow
  /// still shows the user's characters.
  bool _isOwned(Character c, String? selfUid) => c.isOwnedBy(selfUid);

  /// Matches a character against the active template/world filter. World is
  /// matched by display label (world names are unique; orphan label distinct).
  bool _matchesFilter(Character c, HubFilter filter, L10n l10n) {
    if (filter.templates.isNotEmpty &&
        !filter.templates.contains(normalizeTemplateName(c.templateName))) {
      return false;
    }
    if (filter.worlds.isNotEmpty &&
        !filter.worlds.contains(_worldLabel(c, l10n))) {
      return false;
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final palette = Theme.of(context).extension<DmToolColors>()!;
    final l10n = L10n.of(context)!;
    // H3: single screen-level entity merge instead of per-row
    // readCharacterEntities calls. 200 rows × 3 provider watches → 3
    // watches total. Lazy CombinedMapView so reads stay O(1) per id.
    final builtin = ref.watch(builtinSrdEntitiesProvider);
    final activeWorldId =
        ref.watch(activeCampaignIdProvider).valueOrNull;
    // Alan düzenlemeleri map'i yerinde değiştirip yeni instance ürettiği için
    // filtresiz `watch` her tuş vuruşunda bu ağacı yeniden build ediyordu.
    // Yalnız ekle/çıkar (length) izlenir; gövde `read` ile okunur — karakter
    // editöründeki `_readEntitiesFor` ile aynı, belgelenmiş takas.
    ref.watch(entityProvider.select((m) => m.length));
    final campaign = ref.read(entityProvider);
    final merged = (activeWorldId == null || campaign.isEmpty)
        ? builtin
        : UnmodifiableMapView<String, Entity>(
            CombinedMapView<String, Entity>([campaign, builtin]),
          );
    Map<String, Entity> entitiesFor(Character c) {
      final base = (c.worldId == null || c.worldId != activeWorldId)
          ? builtin
          : merged;
      // Layer the character's own source packages — without them a character
      // built from a non-builtin pack renders "—" for species/class. No-op
      // (and no extra watch) for characters with no source packages.
      return withCharacterPackages(ref.watch, base, c);
    }

    final charactersAsync = ref.watch(characterListProvider);
    final filter = ref.watch(charactersFilterProvider);
    final selfUid = ref.watch(authProvider)?.uid;
    final owned = ref
        .watch(sortedCharactersProvider)
        .where((c) => _isOwned(c, selfUid))
        .toList();
    final templateOptions = <String>{
      for (final c in owned) normalizeTemplateName(c.templateName)
    }.toList();
    final worldOptions = <String>{
      for (final c in owned) _worldLabel(c, l10n)
    }.toList();

    if (palette.isStyled) {
      return _styledBody(
        palette,
        l10n,
        owned.where((c) => _matchesFilter(c, filter, l10n)).toList(),
        filter,
        [
          FilterSection(
            label: l10n.filterTemplates,
            options: templateOptions,
            selected: filter.templates,
          ),
          FilterSection(
            label: l10n.filterWorlds,
            options: worldOptions,
            selected: filter.worlds,
          ),
        ],
        entitiesFor,
        loading: charactersAsync.isLoading,
        anyOwned: owned.isNotEmpty,
      );
    }

    // Eskiden `SingleChildScrollView` + `Column` + `ListView(shrinkWrap: true,
    // physics: NeverScrollable)`. Bu kombinasyon viewport culling'i tamamen
    // kapatıyor: 200 karakterlik listede her rebuild'de 200 satırın HEPSİ
    // build ediliyordu. CustomScrollView ile yalnız görünen satırlar inşa
    // edilir. Genişlik sınırı scroll view'in dışına alındı, padding
    // sliver'lara taşındı (24 + 24 = +48).
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: kCardMaxWidth + 48),
        child: CustomScrollView(
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
              sliver: SliverList.list(children: [
              Row(
                children: [
                  Expanded(
                    child: Text(l10n.charactersHeading,
                        style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                            color: palette.tabActiveText)),
                  ),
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
                          horizontal: 10, vertical: 4),
                      minimumSize: const Size(0, 32),
                      visualDensity: VisualDensity.compact,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                  ),
                  const SizedBox(width: 4),
                  HubFilterButton(
                    totalSelected: filter.totalSelected,
                    sections: [
                      FilterSection(
                        label: l10n.filterTemplates,
                        options: templateOptions,
                        selected: filter.templates,
                      ),
                      FilterSection(
                        label: l10n.filterWorlds,
                        options: worldOptions,
                        selected: filter.worlds,
                      ),
                    ],
                    onChanged: (sel) {
                      ref.read(charactersFilterProvider.notifier).state =
                          HubFilter(templates: sel[0], worlds: sel[1]);
                      _selectedIndex.value = -1;
                    },
                  ),
                  const SizedBox(width: 4),
                  Tooltip(
                    message: l10n.hubTooltipRefresh,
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
                  ),
                  const SizedBox(width: 4),
                  OutlinedButton(
                    onPressed: () => context.push('/character/new'),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                      minimumSize: const Size(32, 32),
                      visualDensity: VisualDensity.compact,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: const Icon(Icons.add, size: 16),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(l10n.charactersSubtitle,
                  style: TextStyle(
                      fontSize: 12,
                      color: palette.sidebarLabelSecondary)),
              const SizedBox(height: 16),
              ]),
            ),

            charactersAsync.when(
                data: (all) {
                  // H3: sort hoisted to provider via `owned` (computed at the
                  // top of build from sortedCharactersProvider + ownership).
                  // `all` parameter retained to keep the AsyncValue.when type
                  // contract; we use the cached `owned` list instead.
                  final sorted = owned
                      .where((c) => _matchesFilter(c, filter, l10n))
                      .toList();
                  if (sorted.isEmpty) {
                    return SliverPadding(
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      sliver: SliverToBoxAdapter(
                          child: Container(
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        color: palette.featureCardBg,
                        borderRadius: palette.br,
                        border:
                            Border.all(color: palette.featureCardBorder),
                      ),
                      child: Center(
                        child: Text(
                          owned.isEmpty
                              ? l10n.charactersEmpty
                              : l10n.hubFilterNoResults,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              color: palette.sidebarLabelSecondary,
                              fontSize: 12),
                        ),
                      ),
                    )),
                    );
                  }
                  return SliverPadding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    sliver: SliverList.separated(
                    itemCount: sorted.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 6),
                    itemBuilder: (context, index) {
                      final c = sorted[index];
                      // Ağır iş (stat satırları + entity çözümü) itemBuilder
                      // gövdesinde bir kez hesaplanır — seçim değişiminde
                      // VLB builder'ında TEKRARLANMAZ.
                      final infoChips = CharacterStatChips(
                        lines: characterChipLines(
                          context,
                          ref,
                          c,
                          entitiesFor(c),
                          ownerLabel: resolveCharacterOwnerLabel(ref, c),
                        ),
                        palette: palette,
                        compact: true,
                      );
                      return RepaintBoundary(
                        child: ValueListenableBuilder<int>(
                          valueListenable: _selectedIndex,
                          builder: (context, selectedIdx, _) {
                            final isSelected = index == selectedIdx;
                            return InkWell(
                              borderRadius: palette.br,
                              onTap: () => _selectedIndex.value = index,
                              onDoubleTap: () => _openCharacter(c),
                              child: ConstrainedBox(
                                constraints:
                                    const BoxConstraints(minHeight: 140),
                                child: Container(
                                  clipBehavior: Clip.antiAlias,
                                  decoration: palette.rowDecoration(selected: isSelected),
                                  child: MetadataListTile(
                                    icon: Icons.person,
                                    name: c.entity.name,
                                    subtitle: _subInfo(c, l10n),
                                    description: c.entity.description,
                                    tags: c.entity.tags,
                                    coverImagePath: c.entity.imagePath,
                                    isSelected: isSelected,
                                    palette: palette,
                                    layout: MetadataTileLayout.leftAvatar,
                                    onSettings: () =>
                                        showCharacterSettingsDialog(context, ref, c.id),
                                    infoChips: infoChips,
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      );
                    },
                  ),
                  );
                },
                loading: () => const SliverToBoxAdapter(
                    child: Center(child: CircularProgressIndicator())),
                error: (e, _) => SliverToBoxAdapter(
                    child: Text(l10n.hubErrorGeneric(e.toString()))),
              ),

            SliverPadding(
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
              sliver: SliverToBoxAdapter(
                  child: ValueListenableBuilder<int>(
                valueListenable: _selectedIndex,
                builder: (context, selectedIdx, _) {
                final list = _visibleList(l10n);
                final selected =
                    (selectedIdx >= 0 && selectedIdx < list.length)
                        ? list[selectedIdx]
                        : null;
                // Hard delete only when char has no owner AND no world.
                // Otherwise the action releases ownership: char stays in
                // its world ownerless (or, for the worldless self-owned
                // case, becomes deletable on the next press once owner
                // is cleared — handled in `_releaseOrDeleteSelected`).
                final isHardDelete = selected != null &&
                    selected.ownerId == null &&
                    selected.worldId == null;
                final actionButton = CompactableButton(
                  filled: true,
                  onPressed: selected == null || _releasing
                      ? null
                      : _releaseOrDeleteSelected,
                  icon: _releasing
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Icon(
                          isHardDelete
                              ? Icons.delete_outline
                              : Icons.logout,
                          size: 18,
                        ),
                  label: isHardDelete ? l10n.btnDelete : l10n.charBtnRelease,
                  style: FilledButton.styleFrom(
                    backgroundColor: palette.dangerBtnBg,
                    foregroundColor: palette.dangerBtnText,
                  ),
                );
                return Row(
                  children: [
                    Expanded(
                      child: PrimaryActionButton(
                        onPressed: selected != null
                            ? () => _openCharacter(selected)
                            : null,
                        icon: Icons.folder_open,
                        label: l10n.charBtnOpen,
                      ),
                    ),
                    const SizedBox(width: 8),
                    CompactableButton(
                      onPressed: selected != null ? _copyCharacter : null,
                      icon: const Icon(Icons.content_copy, size: 18),
                      label: L10n.of(context)!.charCopyToWorldAction,
                    ),
                    const SizedBox(width: 8),
                    ContentArchiveMenu(
                      type: ContentItemType.character,
                      selectedId: selected?.id,
                      selectedName: selected?.entity.name,
                    ),
                    const SizedBox(width: 8),
                    actionButton,
                  ],
                );
              })),
            ),
            // Faz 5g — başka cihazda online yapılmış karakterler.
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
              sliver: SliverToBoxAdapter(
                child: _cloudSection(l10n),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _cloudSection(L10n l10n) => CloudOnlySection(
    items: {
      for (final c
          in ref.watch(cloudOnlyCharactersProvider).valueOrNull ??
              const <CloudCharacter>[])
        c.id: c.name.isEmpty ? c.id : c.name,
    },
    hint: l10n.cloudOnlyCharactersHint,
    download: (id, onProgress) async {
      final svc = ref.read(cloudPullServiceProvider);
      if (svc == null) return const CloudPullResult(skipped: true);
      return svc.downloadCharacter(id);
    },
    onDownloaded: () => ref.read(characterListProvider.notifier).refresh(),
  );

  /// Rulebook and Gallery: the library layout, led by the character edited
  /// last.
  Widget _styledBody(
    DmToolColors palette,
    L10n l10n,
    List<Character> list,
    HubFilter filter,
    List<FilterSection> sections,
    Map<String, Entity> Function(Character) entitiesFor, {
    required bool loading,
    required bool anyOwned,
  }) {
    LibraryItem item(int i) {
      final c = list[i];
      void act(VoidCallback f) {
        _selectedIndex.value = i;
        f();
      }

      final hardDelete = c.ownerId == null && c.worldId == null;
      return LibraryItem(
        title: c.entity.name,
        subtitle: _subInfo(c, l10n),
        description: c.entity.description,
        art: ArtSource(path: c.entity.imagePath, icon: Icons.person),
        info: CharacterStatChips(
          lines: characterChipLines(
            context,
            ref,
            c,
            entitiesFor(c),
            ownerLabel: resolveCharacterOwnerLabel(ref, c),
          ),
          palette: palette,
          compact: true,
        ),
        onOpen: () => _openCharacter(c),
        actions: [
          StyledAction(
            Icons.tune,
            l10n.tabSettings,
            () => showCharacterSettingsDialog(context, ref, c.id),
          ),
          StyledAction(
            Icons.content_copy,
            l10n.charCopyToWorldAction,
            () => act(_copyCharacter),
          ),
          StyledAction(
            Icons.file_upload_outlined,
            l10n.contentArchiveExport,
            () => ContentArchiveMenu(
              type: ContentItemType.character,
              selectedId: c.id,
              selectedName: c.entity.name,
            ).exportFile(context, ref),
          ),
          StyledAction(
            hardDelete ? Icons.delete_outline : Icons.logout,
            hardDelete ? l10n.btnDelete : l10n.charBtnRelease,
            _releasing ? null : () => act(_releaseOrDeleteSelected),
            danger: true,
          ),
        ],
      );
    }

    return StyledLibrary(
      heading: l10n.libYourHeroes,
      intro: l10n.charactersSubtitle,
      feature: true,
      posterAspect: 0.8,
      openLabel: l10n.charBtnOpen,
      loading: loading,
      emptyIcon: Icons.person_outline,
      emptyText: anyOwned ? l10n.hubFilterNoResults : l10n.charactersEmpty,
      items: [for (var i = 0; i < list.length; i++) item(i)],
      create: [
        StyledAction(
          Icons.add,
          l10n.libNewHero,
          () => context.push('/character/new'),
        ),
      ],
      tools: [
        StyledAction(Icons.storefront, l10n.hubBtnMarketplace, () {
          ref.read(socialSubTabProvider.notifier).state = 'marketplace';
          ref.read(hubTabIndexProvider.notifier).state = 0;
        }),
        StyledAction(Icons.filter_alt_outlined, l10n.hubTooltipFilter, () async {
          final sel = await showHubFilterDialog(context, sections: sections);
          if (sel == null || !mounted) return;
          ref.read(charactersFilterProvider.notifier).state = HubFilter(
            templates: sel[0],
            worlds: sel[1],
          );
        }, badge: filter.totalSelected),
        StyledAction(Icons.refresh, l10n.libRefresh, _doRefresh),
        StyledAction(
          Icons.file_download_outlined,
          l10n.libImport,
          () => const ContentArchiveMenu(
            type: ContentItemType.character,
          ).importFile(context, ref),
        ),
      ],
      footer: _cloudSection(l10n),
    );
  }

  /// Loads the character's world (so entityProvider populates and relation
  /// fields resolve names) before pushing to the editor.
  Future<void> _openCharacter(Character c) async {
    final l10n = L10n.of(context)!;
    final worldId = c.worldId;
    if (worldId != null) {
      final infos =
          ref.read(campaignInfoListProvider).valueOrNull ?? const [];
      final worldName = c.resolvedWorldName(infos);
      if (worldName.isEmpty) {
        // Online karakterin dünyası bu cihazda olmayabilir (başka cihazdan
        // indi, Faz 5g): bağ korunur, yoksa tur karakteri dünyasından
        // kopararak buluta yazardı.
        final row = await ref
            .read(appDatabaseProvider)
            .worldCharactersDao
            .getById(c.id);
        if (!mounted) return;
        if (row?.isOnline ?? false) {
          context.push('/character/${c.id}');
          return;
        }
        // Dünya silinmiş (ya da bu cihazda hiç yok): karakteri kilitleme,
        // yalnız bağını kopar ve orphan olarak aç. `orphanForWorld` bunu
        // silme anında yapıyor; burası eski/kaçmış satırların telafisi.
        await ref
            .read(characterListProvider.notifier)
            .update(c.copyWith(worldId: null));
        if (!mounted) return;
        context.push('/character/${c.id}');
        return;
      }
      final active = ref.read(activeCampaignProvider);
      if (active != worldId) {
        // Optimistic flip (B1 pattern): sync state change so the editor
        // route pushes immediately. Heavy flush + file IO completes in the
        // background; relation widgets render with the default schema until
        // _data lands and the revision bump triggers a reparse.
        final notifier = ref.read(activeCampaignProvider.notifier);
        notifier.beginLoad(worldId);
        if (!mounted) return;
        context.push('/character/${c.id}');
        final ok = await notifier.completeLoad();
        if (!ok && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(l10n.charWorldMissingOnDisk(worldName)),
            ),
          );
        }
        return;
      }
    }
    if (!mounted) return;
    context.push('/character/${c.id}');
  }

  /// Own-only view. Char tab shows characters whose owner is the signed-in
  /// user (or, pre-auth, the local fallback). Action buttons share this
  /// output with the list builder so selection indices line up.
  List<Character> _visibleList(L10n l10n) {
    final sorted = ref.read(sortedCharactersProvider);
    final selfUid = ref.read(authProvider)?.uid;
    final filter = ref.read(charactersFilterProvider);
    return sorted
        .where((c) => _isOwned(c, selfUid))
        .where((c) => _matchesFilter(c, filter, l10n))
        .toList();
  }

  String _subInfo(Character c, L10n l10n) {
    final parts = <String>[c.templateName];
    parts.add(_worldLabel(c, l10n));
    return parts.join(' · ');
  }

  /// Display label: `worldId` üzerinden `campaignInfoListProvider`'den ad
  /// çözer. NULL veya bulunamadıysa orphan label döner.
  String _worldLabel(Character c, L10n l10n) {
    final infos = ref.read(campaignInfoListProvider).valueOrNull ?? const [];
    final name = c.resolvedWorldName(infos);
    return name.isEmpty ? l10n.charWorldOrphan : name;
  }

  /// Char tab's destructive action. Branches on the canonical
  /// "ownerless AND worldless" delete predicate:
  ///   - Both true: hard delete (row gone, cloud backup wiped).
  ///   - World-bound: release ownership. Online world uses the
  ///     `release_character` RPC so RLS + CDC stay coherent. Offline
  ///     world clears `ownerId` locally — char stays in its world for
  ///     other players (or the DM) to see.
  ///   - Worldless + self-owned: clear ownerId locally, then immediately
  ///     hard delete since the row is now ownerless+worldless.
  Future<void> _releaseOrDeleteSelected() async {
    final l10n = L10n.of(context)!;
    final list = _visibleList(l10n);
    final idx = _selectedIndex.value;
    if (idx < 0 || idx >= list.length) return;
    final c = list[idx];
    final palette = Theme.of(context).extension<DmToolColors>()!;
    final isHardDelete = c.ownerId == null && c.worldId == null;
    final infos =
        ref.read(campaignInfoListProvider).valueOrNull ?? const [];
    final worldName = c.resolvedWorldName(infos);

    // Marketplace listing kontrolü — yalnızca hard delete'te (release
    // listing'i korur). Offline-safe local index okuması.
    var hasListings = false;
    if (isHardDelete) {
      try {
        final ids = await ref
            .read(marketplaceLinksLocalDsProvider)
            .getOwnedListingIds('character', c.id);
        hasListings = ids.isNotEmpty;
      } catch (_) {/* ignore */}
    }
    if (!mounted) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => ReadingText(child: AlertDialog(
        title: Text(isHardDelete ? l10n.charDeleteTitle : l10n.charReleaseTitle),
        content: Text(
          isHardDelete
              ? (hasListings
                  ? '${l10n.charDeleteBody(c.entity.name)}\n\n'
                      '${l10n.charDeleteMarketplaceWarning}'
                  : l10n.charDeleteBody(c.entity.name))
              : c.worldId != null
                  ? (worldName.isNotEmpty
                      ? l10n.charReleaseBodyInWorldNamed(c.entity.name, worldName)
                      : l10n.charReleaseBodyInWorldUnnamed(c.entity.name))
                  : l10n.charReleaseBodyNoWorld(c.entity.name),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l10n.btnCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(
              backgroundColor: palette.dangerBtnBg,
              foregroundColor: palette.dangerBtnText,
            ),
            child: Text(isHardDelete ? l10n.btnDelete : l10n.charBtnRelease),
          ),
        ],
      )),
    );
    if (confirmed != true) return;

    setState(() => _releasing = true);
    try {
      // 039 model: provider.delete(id) server-side router.
      //   - world-bound → remove_from_world RPC (owner varsa orphan'a düşür)
      //   - orphan → delete_character RPC (hard delete)
      await ref.read(characterListProvider.notifier).delete(c.id);
      if (mounted) _selectedIndex.value = -1;
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    } finally {
      if (mounted) setState(() => _releasing = false);
    }
  }

  Future<void> _copyCharacter() async {
    final list = _visibleList(L10n.of(context)!);
    final idx = _selectedIndex.value;
    if (idx < 0 || idx >= list.length) return;
    final source = list[idx];
    final allChars =
        ref.read(characterListProvider).valueOrNull ?? const [];

    String dest = '${source.entity.name} (Copy)';
    final existingNames = allChars.map((c) => c.entity.name).toSet();
    var n = 2;
    while (existingNames.contains(dest)) {
      dest = '${source.entity.name} (Copy $n)';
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
        title: Text(L10n.of(context)!.copyCharacterTitle),
        content: TextField(
          controller: controller,
          focusNode: focusNode,
          decoration: InputDecoration(labelText: L10n.of(context)!.newCharacterName),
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
          SnackBar(content: Text(L10n.of(context)!.characterNameExists(newName))),
        );
      }
      return;
    }

    try {
      await ref.read(characterListProvider.notifier).copyCharacter(
            sourceId: source.id,
            destinationName: newName,
          );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text(L10n.of(context)!.copiedFromTo(source.entity.name, newName))),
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

}

/// Karakter ayarları (ad, açıklama, tag, portre, online). Hub kartı ve
/// karakter editöründeki ayarlar butonu ortak kullanır.
Future<void> showCharacterSettingsDialog(
  BuildContext context,
  WidgetRef ref,
  String characterId,
) async {
  final l10n = L10n.of(context)!;
  final palette = Theme.of(context).extension<DmToolColors>()!;
  // Açık dünya/paket/karakter ekranından çağrılabilir — bekleyen yazımlar
  // diske insin ki aşağıdaki okuma güncel olsun.
  await ref.read(pendingWriteBufferProvider).flush();
  final list = ref.read(characterListProvider).valueOrNull ?? const [];
  final c = list.where((x) => x.id == characterId).firstOrNull;
  if (c == null || !context.mounted) return;

  DateTime? updatedAt;
  try {
    updatedAt = DateTime.parse(c.updatedAt);
  } catch (_) {}

  var workingName = c.entity.name;
  var workingDescription = c.entity.description;
  var workingTags = [...c.entity.tags];
  var workingCover = c.entity.imagePath;

  await showDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setDialogState) => ReadingText(child: AlertDialog(
        title: Text(l10n.charSettingsTitle(c.entity.name)),
        content: SizedBox(
          width: 440,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                MetadataEditorSection(
                  name: workingName,
                  description: workingDescription,
                  tags: workingTags,
                  coverImagePath: workingCover,
                  onNameChanged: (v) => workingName = v,
                  onDescriptionChanged: (v) => workingDescription = v,
                  onTagsChanged: (v) =>
                      setDialogState(() => workingTags = v),
                  onCoverChanged: (v) =>
                      setDialogState(() => workingCover = v),
                  coverKind: MediaKind.characterPortrait,
                  coverScopeId: c.id,
                ),
                const SizedBox(height: 16),
                Divider(height: 1, color: palette.featureCardBorder),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Icon(Icons.description,
                        size: 16, color: palette.sidebarLabelSecondary),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(l10n.charTemplateLine(c.templateName),
                          style: TextStyle(
                              fontSize: 13,
                              color: palette.tabActiveText)),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Icon(Icons.public,
                        size: 16, color: palette.sidebarLabelSecondary),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        () {
                          final infos = ref.read(campaignInfoListProvider).valueOrNull ??
                              const [];
                          final worldName = c.resolvedWorldName(infos);
                          final label = worldName.isEmpty
                              ? l10n.charWorldOrphan
                              : worldName;
                          return c.worldId == null &&
                                  label == l10n.charWorldOrphan
                              ? label
                              : l10n.charWorldLine(label);
                        }(),
                        style: TextStyle(
                            fontSize: 13, color: palette.tabActiveText),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (updatedAt != null)
                  Row(
                    children: [
                      Icon(Icons.access_time,
                          size: 16,
                          color: palette.sidebarLabelSecondary),
                      const SizedBox(width: 6),
                      Text(
                        l10n.charLastEdited(updatedAt.toLocal().toString().split('.').first),
                        style: TextStyle(
                            fontSize: 12, color: palette.tabActiveText),
                      ),
                    ],
                  ),
                const SizedBox(height: 12),
                SaveInfoSection(
                  localUpdatedAt: updatedAt,
                ),
                const SizedBox(height: 12),
                CharacterOnlineRow(palette: palette, characterId: c.id),
                ContentSourceRow(itemType: 'character', localId: c.id),
                const SizedBox(height: 12),
                MarketplacePanel(
                  itemType: 'character',
                  localId: c.id,
                  title: c.entity.name,
                ),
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
              await ref.read(characterListProvider.notifier).updateMetadata(
                    id: c.id,
                    name: workingName,
                    description: workingDescription,
                    tags: workingTags,
                    coverImagePath: workingCover,
                  );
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
