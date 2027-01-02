import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/providers/builtin_package_provider.dart';
import '../../application/providers/content_translator_provider.dart';
import '../../application/providers/character_provider.dart'
    show kPlayerCategorySlugs;
import '../../core/utils/screen_type.dart';
import '../../application/providers/entity_provider.dart';
import '../../application/providers/entity_sidebar_provider.dart';
import '../../application/providers/pinned_entity_provider.dart';
import '../../application/providers/role_provider.dart';
import '../../application/providers/shared_entity_provider.dart';
import '../../application/providers/ui_state_provider.dart';
import '../../application/providers/visible_entity_provider.dart';
import '../../application/services/entity_share_prepare.dart';
import '../../domain/entities/online/world_role.dart';
import '../../domain/entities/schema/builtin/content.dart'
    show seedExcludedSlugs, tier1Slugs;
import '../../domain/entities/schema/builtin/lookups.dart'
    show dmAuthoredLookupSlugs, tier0Slugs;
import '../../domain/entities/schema/entity_category_schema.dart';
import '../../domain/entities/schema/world_schema.dart';
import '../../domain/services/content_translator.dart';
import '../../domain/services/free_template.dart'
    show builtinTier, isFreeTemplate;
import '../l10n/app_localizations.dart';
import '../theme/dm_tool_colors.dart';
import '../../domain/services/entity_search.dart';
import '../../application/providers/campaign_provider.dart';
import '../screens/database/database_screen.dart' show dbRecentEntitiesProvider;
import '../screens/map/world_map_screen.dart' show mapIconFromName;
import 'styled/codex_index.dart';
import 'styled/kit.dart';
import 'styled/reading_text.dart';

/// Sol sidebar — entity listesi, arama, kategori filtresi.
/// Python ui/widgets/entity_sidebar.py karşılığı.
class EntitySidebar extends ConsumerStatefulWidget {
  final WorldSchema? schema;
  final void Function(String entityId)? onEntitySelected;
  final void Function(String categorySlug)? onCreateEntity;

  /// Pinning writes to the active *world*'s settings — meaningless (and
  /// wrong-world) when this sidebar lists a package's entities.
  final bool pinning;

  /// Key the persisted category/source/share/sort filters are stored under.
  /// Defaults to the active world id. A package screen must pass its own key:
  /// `activeCampaignIdProvider` is not overridden there, so every package
  /// would otherwise share one bucket and inherit the last package's filters.
  final String? filterScope;

  /// Rulebook and Gallery: drawn as a page of its own (phone), not as the
  /// index beside one.
  final bool page;

  const EntitySidebar({
    this.page = false,
    this.schema,
    this.onEntitySelected,
    this.onCreateEntity,
    this.pinning = true,
    this.filterScope,
    super.key,
  });

  @override
  ConsumerState<EntitySidebar> createState() => _EntitySidebarState();
}

enum _SortMode { name, category, source }

/// Sharing filter modes. Empty selection = show all. Dünya offline'ken de
/// anlamlı: paylaşım işareti çevrimdışı konulabiliyor, DM neyi işaretlediğini
/// görebilmeli.
enum _ShareFilter { builtin, shared, notShared }

// Row tuple type moved to `entity_sidebar_provider.dart` as `EntitySummary`
// so the memoized provider can return a stable list reference.
typedef _EntitySummary = EntitySummary;

const int _kPageSize = 50;

class _EntitySidebarState extends ConsumerState<EntitySidebar> {
  late final TextEditingController _searchController;
  late final ScrollController _scrollController;
  String _searchQuery = '';

  /// Selected category slugs. Empty = show all.
  final Set<String> _selectedSlugs = <String>{};

  /// Selected source labels. Empty = show all.
  final Set<String> _selectedSources = <String>{};

  /// Selected sharing-state modes (DM-only). Empty = show all.
  final Set<_ShareFilter> _selectedShareModes = <_ShareFilter>{};
  _SortMode _sortMode = _SortMode.name;
  int _visibleLimit = _kPageSize;

  /// World key whose persisted filters are currently loaded into the State
  /// above. `null` until the first `build`. Drives the per-world reload.
  String? _loadedFilterWorld;

  /// Debounces search-text writes into `_searchQuery` so each keystroke
  /// doesn't fan out a setState → full filter+sort over the entire
  /// (~7 K) entity map. 200 ms is fast enough that the UI feels live
  /// and slow enough that bulk typing only triggers one rebuild.
  Timer? _searchDebounce;

  /// Cached filter+sort output keyed by an Object.hash of inputs. Rebuilds
  /// driven by keyboard `viewInsets` change still re-enter `build` but the
  /// 7K-row filter+sort pass returns from cache in O(1).
  int? _filterSig;
  List<_EntitySummary>? _matchedCache;
  List<_EntitySummary>? _othersCache;

  /// SRD içerik çevirisi: adı çevrilmiş özet listesi (yalnızca görüntü) ve
  /// çevrilen satırların İngilizce adı — arama iki dilde de eşleşsin diye.
  List<_EntitySummary>? _shownSrc;
  ContentTranslator? _shownTx;
  List<_EntitySummary> _shown = const [];
  Map<String, String> _enNames = const {};

  /// Arama metni, [summaries] ile aynı sırada: katlanmış ad, İngilizce ad,
  /// kaynak ve etiketler. Liste değişince bir kez kurulur; her sorguda 7 K
  /// satırı yeniden küçük harfe çevirmek yerine tek `contains`.
  List<_EntitySummary>? _haySrc;
  List<String> _hay = const [];

  List<String> _haystack(List<_EntitySummary> summaries) {
    if (identical(summaries, _haySrc)) return _hay;
    _haySrc = summaries;
    return _hay = [
      for (final e in summaries)
        searchFold(
            [e.name, _enNames[e.id] ?? '', e.source, ...e.tags].join('\n')),
    ];
  }

  List<_EntitySummary> _translated(
      List<_EntitySummary> src, ContentTranslator tx) {
    if (identical(src, _shownSrc) && identical(tx, _shownTx)) return _shown;
    final en = <String, String>{};
    final out = <_EntitySummary>[];
    for (final e in src) {
      final n = isSrdCard(e.source) ? tx.tr(e.categorySlug, e.name) : e.name;
      if (n == e.name) {
        out.add(e);
        continue;
      }
      en[e.id] = e.name;
      out.add(EntitySummary(
        id: e.id,
        name: n,
        categorySlug: e.categorySlug,
        source: e.source,
        tags: e.tags,
        packageId: e.packageId,
        linked: e.linked,
      ));
    }
    _shownSrc = src;
    _shownTx = tx;
    _enNames = en;
    return _shown = tx.isIdentity ? src : out;
  }

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController();
    _searchController.addListener(() {
      if (_searchQuery == _searchController.text) return;
      _searchDebounce?.cancel();
      _searchDebounce = Timer(const Duration(milliseconds: 200), () {
        if (!mounted) return;
        if (_searchQuery == _searchController.text) return;
        setState(() {
          _searchQuery = _searchController.text;
          _visibleLimit = _kPageSize;
        });
        _persistFilter();
      });
    });
    _scrollController = ScrollController()..addListener(_onScroll);
    // Per-world filters are restored in `build` via `_loadFiltersForWorld` —
    // it runs on first build and on every world switch.
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _scrollController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final pos = _scrollController.position;
    if (pos.pixels >= pos.maxScrollExtent - 240) {
      if (mounted) setState(() => _visibleLimit += _kPageSize);
    }
  }

  /// Persists all four filter selections for the currently-loaded world.
  void _persistFilter() {
    final key = _loadedFilterWorld ?? '';
    ref.read(uiStateProvider.notifier).update(
          (s) => s.copyWith(
            dbFilterSlugsByWorld: {
              ...s.dbFilterSlugsByWorld,
              key: _selectedSlugs.toList(),
            },
            dbFilterSourcesByWorld: {
              ...s.dbFilterSourcesByWorld,
              key: _selectedSources.toList(),
            },
            dbFilterShareModesByWorld: {
              ...s.dbFilterShareModesByWorld,
              key: _selectedShareModes.map((e) => e.name).toList(),
            },
            dbSortModeByWorld: {
              ...s.dbSortModeByWorld,
              key: _sortMode.name,
            },
            dbSearchByWorld: {
              ...s.dbSearchByWorld,
              key: _searchQuery,
            },
          ),
        );
  }

  /// Loads persisted per-world filters into local State when the active world
  /// changes. Called from `build` — mutates State directly without `setState`
  /// (the values are consumed by the filter pass immediately below, and a
  /// `setState` inside `build` is illegal anyway).
  void _loadFiltersForWorld(String worldKey) {
    if (_loadedFilterWorld == worldKey) return;
    _loadedFilterWorld = worldKey;
    final ui = ref.read(uiStateProvider);
    _selectedSlugs
      ..clear()
      ..addAll(ui.dbFilterSlugsByWorld[worldKey] ?? const []);
    _selectedSources
      ..clear()
      ..addAll(ui.dbFilterSourcesByWorld[worldKey] ?? const []);
    _selectedShareModes
      ..clear()
      ..addAll((ui.dbFilterShareModesByWorld[worldKey] ?? const [])
          .map(_shareFilterFromName)
          .whereType<_ShareFilter>());
    _sortMode =
        _sortModeFromName(ui.dbSortModeByWorld[worldKey]) ?? _SortMode.name;
    _searchQuery = ui.dbSearchByWorld[worldKey] ?? '';
    _searchController.text = _searchQuery;
    _visibleLimit = _kPageSize;
  }

  static _ShareFilter? _shareFilterFromName(String n) =>
      _ShareFilter.values.where((e) => e.name == n).firstOrNull;

  static _SortMode? _sortModeFromName(String? n) =>
      n == null ? null : _SortMode.values.where((e) => e.name == n).firstOrNull;

  /// Map slug → tier number (0/1/2) using the canonical built-in slug lists.
  /// Custom (user-authored) categories not in any list fall through to tier 2,
  /// as do the DM-authored lookups (`condition`).
  int _tierFor(String slug) {
    // Free template: the category's own Tier (set in the editor).
    final schema = widget.schema;
    if (schema != null && isFreeTemplate(schema)) {
      final cat = schema.categories.where((c) => c.slug == slug).firstOrNull;
      return (cat?.tier ?? builtinTier(slug)).clamp(0, 2);
    }
    if (tier0Slugs.contains(slug) && !dmAuthoredLookupSlugs.contains(slug)) {
      return 0;
    }
    if (tier1Slugs.contains(slug)) return 1;
    return 2;
  }

  static const _tierLabels = {
    0: 'Tier 0 — Lookups',
    1: 'Tier 1 — Content',
    2: 'Tier 2 — DM',
  };
  static const _tierShort = {0: 'T0', 1: 'T1', 2: 'T2'};

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context)!;
    final palette = Theme.of(context).extension<DmToolColors>()!;
    // Memoized at provider boundary — same list reference until the
    // visible entity map identity changes. Avoids 7K-entity allocation
    // per keyboard viewInsets relayout.
    final summaries = _translated(ref.watch(entitySummaryListProvider),
        ref.watch(contentTranslatorProvider));
    final pinned =
        widget.pinning ? ref.watch(pinnedEntityIdsProvider) : const <String>{};

    // Sharing filter context. Player için chip render edilmez ve filter
    // aktif değilse pass-through.
    final role = ref.watch(currentWorldRoleProvider).valueOrNull;
    // Player rolü entity oluşturamaz — DM ve offline (none) oluşturabilir.
    final isPlayer = role == WorldRole.player;
    final worldIdForShares = ref.watch(activeCampaignIdProvider).valueOrNull;
    // Restore persisted per-world filters on first build / world switch.
    _loadFiltersForWorld(widget.filterScope ?? worldIdForShares ?? '');
    final builtinPackId = ref.watch(builtinPackageIdProvider).valueOrNull;
    // Paylaşım işareti dünyanın settings blob'unda — bulut satırı değil.
    // Dünya offline olsa da okunur; oyuncuda anlamsız (her gördüğü zaten
    // paylaşılmış).
    // `pinning` ile aynı kapı: bu sidebar bir paketin kartlarını listeliyorsa
    // işaret seti yanlış dünyanın (aktif world'ün) blob'undan gelirdi.
    final sharedEntityIds = (widget.pinning && !isPlayer)
        ? ref.watch(sharedEntityIdsProvider)
        : const <String>{};
    _ShareFilter classifyShareMode(
      String? pkgId,
      bool linked,
      String entityId,
    ) {
      if (builtinPackId != null && linked && pkgId == builtinPackId) {
        return _ShareFilter.builtin;
      }
      if (sharedEntityIds.contains(entityId)) return _ShareFilter.shared;
      return _ShareFilter.notShared;
    }

    // SRD içerik çevirisi: kategori adı yalnızca görüntüde değişir, slug aynı.
    final tx = ref.watch(contentTranslatorProvider);
    EntityCategorySchema shown(EntityCategorySchema c) {
      final n = tx.tr(ContentTranslator.schemaScope, c.name);
      return n == c.name ? c : c.copyWith(name: n);
    }

    final categories =
        widget.schema?.categories
            .where(
              (c) => !c.isArchived && !kPlayerCategorySlugs.contains(c.slug),
            )
            .map(shown)
            .toList() ??
        [];

    // Kategori slug → schema map (O(1) lookup)
    final catMap = <String, EntityCategorySchema>{};
    for (final c in categories) {
      catMap[c.slug] = c;
    }

    // Source set — collected from current entities for the source filter UI.
    final allSources = <String>{};
    for (final e in summaries) {
      if (e.source.isNotEmpty) allSources.add(e.source);
    }

    // Filter+sort signature. Same inputs → cached output. Keyboard
    // viewInsets relayouts re-enter build but skip the 7K iter.
    final sig = Object.hash(
      identityHashCode(summaries),
      Object.hashAll(_selectedSlugs),
      Object.hashAll(_selectedSources),
      Object.hashAll(_selectedShareModes),
      _searchQuery,
      _sortMode,
      builtinPackId,
      // Value-based: sharedEntityIds is a fresh Set every build. identity hash
      // would always mismatch → cache miss → 7K filter+sort re-runs on every
      // keyboard viewInsets relayout → jank.
      Object.hashAllUnordered(sharedEntityIds),
      Object.hashAllUnordered(pinned),
    );

    final List<_EntitySummary> matched;
    final List<_EntitySummary> others;
    if (_filterSig == sig &&
        _matchedCache != null &&
        _othersCache != null) {
      matched = _matchedCache!;
      others = _othersCache!;
    } else {
      int cmp(_EntitySummary a, _EntitySummary b) {
        // Pinned rows lead every sort mode.
        final ap = pinned.contains(a.id);
        if (ap != pinned.contains(b.id)) return ap ? -1 : 1;
        return switch (_sortMode) {
          _SortMode.name => a.name.compareTo(b.name),
          _SortMode.category =>
            a.categorySlug.compareTo(b.categorySlug) != 0
                ? a.categorySlug.compareTo(b.categorySlug)
                : a.name.compareTo(b.name),
          _SortMode.source =>
            a.source.compareTo(b.source) != 0
                ? a.source.compareTo(b.source)
                : a.name.compareTo(b.name),
        };
      }

      // Pass 1 — apply category + source + (DM) sharing filters.
      final filtered = summaries.where((e) {
        if (_selectedSlugs.isNotEmpty &&
            !_selectedSlugs.contains(e.categorySlug)) {
          return false;
        }
        if (_selectedSources.isNotEmpty &&
            !_selectedSources.contains(e.source)) {
          return false;
        }
        if (widget.pinning && !isPlayer && _selectedShareModes.isNotEmpty) {
          final mode = classifyShareMode(e.packageId, e.linked, e.id);
          if (!_selectedShareModes.contains(mode)) return false;
        }
        return true;
      }).toList();

      // Pass 2 — split by search query.
      //   query empty: matched = filtered, others empty.
      //   query non-empty:
      //     matched = entities in filter AND match query
      //     others  = entities matching query but OUTSIDE the filter.
      final query = searchFold(_searchQuery.trim());
      final m = <_EntitySummary>[];
      final o = <_EntitySummary>[];
      if (query.isEmpty) {
        m.addAll(filtered);
      } else {
        final hay = _haystack(summaries);
        bool isInFilter(_EntitySummary e) {
          if (_selectedSlugs.isNotEmpty &&
              !_selectedSlugs.contains(e.categorySlug)) {
            return false;
          }
          if (_selectedSources.isNotEmpty &&
              !_selectedSources.contains(e.source)) {
            return false;
          }
          if (widget.pinning && !isPlayer && _selectedShareModes.isNotEmpty) {
            final mode = classifyShareMode(e.packageId, e.linked, e.id);
            if (!_selectedShareModes.contains(mode)) return false;
          }
          return true;
        }

        for (var i = 0; i < summaries.length; i++) {
          if (!hay[i].contains(query)) continue;
          final e = summaries[i];
          (isInFilter(e) ? m : o).add(e);
        }
      }
      m.sort(cmp);
      o.sort(cmp);
      matched = m;
      others = o;
      _filterSig = sig;
      _matchedCache = matched;
      _othersCache = others;
    }

    if (palette.isStyled) {
      return _styledIndex(
        palette,
        l10n,
        categories: categories,
        catMap: catMap,
        summaries: summaries,
        matched: matched,
        others: others,
        pinned: pinned,
        shared: sharedEntityIds,
        sources: allSources,
        isPlayer: isPlayer,
      );
    }

    return Column(
      children: [
        // Arama
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
          child: TextField(
            controller: _searchController,
            decoration: InputDecoration(
              hintText: l10n.lblSearch,
              prefixIcon: const Icon(Icons.search, size: 20),
              suffixIcon: _searchQuery.isEmpty
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.close, size: 16),
                      visualDensity: VisualDensity.compact,
                      onPressed: () => _searchController.clear(),
                    ),
              border: const OutlineInputBorder(),
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 8,
              ),
            ),
          ),
        ),

        // Kategori + Source filtreleri — compact summary buttons. Tap → opens
        // a wide floating dialog with the Tier-grouped checkbox grid for
        // categories, or a checklist for sources.
        if (categories.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _openFilterDialog(categories),
                    icon: const Icon(Icons.filter_list, size: 16),
                    label: Builder(
                      builder: (_) {
                        final summary = _selectedSlugs.isEmpty
                            ? 'All Categories'
                            : '${_selectedSlugs.length}/${categories.length}';
                        return Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(
                              child: Text(
                                summary,
                                style: const TextStyle(fontSize: 12),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (_selectedSlugs.isNotEmpty) ...[
                              const SizedBox(width: 6),
                              InkWell(
                                onTap: () {
                                  setState(() {
                                    _selectedSlugs.clear();
                                    _visibleLimit = _kPageSize;
                                  });
                                  _persistFilter();
                                },
                                child: Icon(
                                  Icons.close,
                                  size: 14,
                                  color: palette.sidebarLabelSecondary,
                                ),
                              ),
                            ],
                          ],
                        );
                      },
                    ),
                    style: OutlinedButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      minimumSize: const Size(0, 32),
                      alignment: Alignment.centerLeft,
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: allSources.isEmpty
                        ? null
                        : () => _openSourceFilterDialog(allSources),
                    icon: const Icon(Icons.label_outline, size: 16),
                    label: Builder(
                      builder: (_) {
                        final summary = _selectedSources.isEmpty
                            ? 'All Sources'
                            : '${_selectedSources.length}/${allSources.length}';
                        return Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(
                              child: Text(
                                summary,
                                style: const TextStyle(fontSize: 12),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (_selectedSources.isNotEmpty) ...[
                              const SizedBox(width: 6),
                              InkWell(
                                onTap: () {
                                  setState(() {
                                    _selectedSources.clear();
                                    _visibleLimit = _kPageSize;
                                  });
                                  _persistFilter();
                                },
                                child: Icon(
                                  Icons.close,
                                  size: 14,
                                  color: palette.sidebarLabelSecondary,
                                ),
                              ),
                            ],
                          ],
                        );
                      },
                    ),
                    style: OutlinedButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      minimumSize: const Size(0, 32),
                      alignment: Alignment.centerLeft,
                    ),
                  ),
                ),
                if (widget.pinning && !isPlayer) ...[
                  const SizedBox(width: 4),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _openShareFilterDialog,
                      icon: const Icon(Icons.share_outlined, size: 16),
                      label: Builder(
                        builder: (_) {
                          final summary = _selectedShareModes.isEmpty
                              ? 'All Sharing'
                              : '${_selectedShareModes.length}/3';
                          return Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Flexible(
                                child: Text(
                                  summary,
                                  style: const TextStyle(fontSize: 12),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              if (_selectedShareModes.isNotEmpty) ...[
                                const SizedBox(width: 6),
                                InkWell(
                                  onTap: () {
                                    setState(() {
                                      _selectedShareModes.clear();
                                      _visibleLimit = _kPageSize;
                                    });
                                    _persistFilter();
                                  },
                                  child: Icon(
                                    Icons.close,
                                    size: 14,
                                    color: palette.sidebarLabelSecondary,
                                  ),
                                ),
                              ],
                            ],
                          );
                        },
                      ),
                      style: OutlinedButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        minimumSize: const Size(0, 32),
                        alignment: Alignment.centerLeft,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),

        // Sort toggle
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: [
              Text(
                _searchQuery.trim().isEmpty
                    ? '${matched.length} entities'
                    : '${matched.length} match · ${others.length} other',
                style: TextStyle(
                  fontSize: 10,
                  color: palette.sidebarLabelSecondary,
                ),
              ),
              const Spacer(),
              PopupMenuButton<_SortMode>(
                initialValue: _sortMode,
                onSelected: (v) {
                  setState(() => _sortMode = v);
                  _persistFilter();
                },
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: _SortMode.name,
                    child: Text(L10n.of(context)!.sortByName, style: const TextStyle(fontSize: 12)),
                  ),
                  PopupMenuItem(
                    value: _SortMode.category,
                    child: Text(
                      L10n.of(context)!.sortByCategory,
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                  PopupMenuItem(
                    value: _SortMode.source,
                    child: Text(
                      L10n.of(context)!.sortBySource,
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                ],
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.sort,
                      size: 14,
                      color: palette.sidebarLabelSecondary,
                    ),
                    const SizedBox(width: 2),
                    Text(
                      switch (_sortMode) {
                        _SortMode.name => L10n.of(context)!.sessionName,
                        _SortMode.category => 'Category',
                        _SortMode.source => 'Source',
                      },
                      style: TextStyle(
                        fontSize: 10,
                        color: palette.sidebarLabelSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 4),
        Divider(height: 1, color: palette.sidebarDivider),

        // Entity listesi — tek sütun. Search active iken matched ilk sırada,
        // ardından "Other entities" header + dimmed others bloğu.
        Expanded(
          child: (matched.isEmpty && others.isEmpty)
              ? Center(
                  child: Text(
                    summaries.isEmpty ? L10n.of(context)!.sidebarNoEntities : L10n.of(context)!.sidebarNoResults,
                    style: TextStyle(color: palette.sidebarLabelSecondary),
                  ),
                )
              : Builder(
                  builder: (_) {
                    // Flatten into a single index space:
                    //   [matched...] [optional header] [others...] [optional more-row]
                    // Cap rendered rows by _visibleLimit; bumped on scroll near
                    // the bottom by [_onScroll].
                    final fullTotal = matched.length + others.length;
                    final cap = _visibleLimit.clamp(0, fullTotal);
                    final visMatched = matched.length <= cap
                        ? matched.length
                        : cap;
                    final remaining = cap - visMatched;
                    final visOthers = remaining < 0
                        ? 0
                        : (others.length <= remaining
                              ? others.length
                              : remaining);
                    final hasOthers = visOthers > 0;
                    final headerIndex = hasOthers ? visMatched : -1;
                    final hasMore = fullTotal > cap;
                    final total =
                        visMatched +
                        (hasOthers ? 1 + visOthers : 0) +
                        (hasMore ? 1 : 0);
                    return ListView.builder(
                      controller: _scrollController,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 2,
                      ),
                      itemCount: total,
                      cacheExtent: 500,
                      itemBuilder: (context, index) {
                        if (hasMore && index == total - 1) {
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            child: Center(
                              child: Text(
                                L10n.of(context)!.sidebarLoadingMore('${fullTotal - cap}'),
                                style: TextStyle(
                                  fontSize: 10,
                                  color: palette.sidebarLabelSecondary,
                                ),
                              ),
                            ),
                          );
                        }
                        if (index == headerIndex) {
                          return _OtherEntitiesHeader(
                            count: others.length,
                            palette: palette,
                          );
                        }
                        final isOther = hasOthers && index > headerIndex;
                        final entity = isOther
                            ? others[index - headerIndex - 1]
                            : matched[index];
                        return _entityRow(
                          entity,
                          catMap,
                          palette,
                          dimmed: isOther,
                          pinned: pinned.contains(entity.id),
                          shared: sharedEntityIds.contains(entity.id),
                        );
                      },
                    );
                  },
                ),
        ),

        // Yeni entity ekleme — player rolüne kapalı.
        if (!isPlayer) ...[
          Divider(height: 1, color: palette.sidebarDivider),
          Padding(
            padding: const EdgeInsets.all(8),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: () =>
                            _showCreateDialog(context, categories),
                        icon: const Icon(Icons.add, size: 18),
                        label: Text(l10n.btnCreate),
                        style: FilledButton.styleFrom(
                          backgroundColor: palette.primaryBtnBg,
                          foregroundColor: palette.primaryBtnText,
                          minimumSize: const Size(0, 36),
                          shape: RoundedRectangleBorder(
                            borderRadius: palette.br,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  /// Categories worth a tap of their own: what the DM writes first, then the
  /// fullest ones. The rest stay in the category filter.
  List<EntityCategorySchema> _quickCategories(
    List<EntityCategorySchema> categories,
    List<_EntitySummary> summaries,
  ) {
    if (identical(summaries, _quickSrc) && identical(widget.schema, _quickSchema)) {
      return _quick;
    }
    _quickSrc = summaries;
    _quickSchema = widget.schema;
    final counts = <String, int>{};
    for (final e in summaries) {
      counts[e.categorySlug] = (counts[e.categorySlug] ?? 0) + 1;
    }
    final list = [
      for (final c in categories)
        if (_tierFor(c.slug) > 0 && (counts[c.slug] ?? 0) > 0) c,
    ];
    list.sort((a, b) {
      final t = _tierFor(b.slug).compareTo(_tierFor(a.slug));
      return t != 0 ? t : counts[b.slug]!.compareTo(counts[a.slug]!);
    });
    return _quick = list.take(14).toList();
  }

  List<_EntitySummary>? _quickSrc;
  WorldSchema? _quickSchema;
  List<EntityCategorySchema> _quick = const [];

  ArtSource _artOf(String id, EntityCategorySchema? cat) {
    final e = ref.read(visibleEntityProvider)[id];
    return ArtSource(
      path: e == null
          ? ''
          : e.imagePath.isNotEmpty
          ? e.imagePath
          : (e.images.firstOrNull ?? ''),
      icon: cat == null ? Icons.article_outlined : mapIconFromName(cat.icon),
    );
  }

  Widget _styledIndex(
    DmToolColors palette,
    L10n l10n, {
    required List<EntityCategorySchema> categories,
    required Map<String, EntityCategorySchema> catMap,
    required List<_EntitySummary> summaries,
    required List<_EntitySummary> matched,
    required List<_EntitySummary> others,
    required Set<String> pinned,
    required Set<String> shared,
    required Set<String> sources,
    required bool isPlayer,
  }) {
    void change(VoidCallback f) {
      setState(() {
        f();
        _visibleLimit = _kPageSize;
      });
      _persistFilter();
    }

    final quick = _quickCategories(categories, summaries);
    final single = _selectedSlugs.length == 1 ? _selectedSlugs.first : null;
    final tabs = <(String?, String)>[
      (null, l10n.filterAll),
      for (final c in quick) (c.slug, c.name),
      // Chosen in the filter but not among the quick ones: show it as well.
      if (single != null && quick.every((c) => c.slug != single))
        (single, catMap[single]?.name ?? single),
    ];

    final searching = _searchQuery.trim().isNotEmpty;
    final fullTotal = matched.length + others.length;
    final cap = _visibleLimit.clamp(0, fullTotal);
    final visMatched = matched.length <= cap ? matched.length : cap;
    final visOthers = (cap - visMatched).clamp(0, others.length);
    final headerIndex = visOthers > 0 ? visMatched : -1;
    final hasMore = fullTotal > cap;

    final recentIds = widget.pinning
        ? ref.watch(
            dbRecentEntitiesProvider(ref.watch(activeCampaignProvider) ?? ''),
          )
        : const <String>[];
    final tx = ref.watch(contentTranslatorProvider);
    final entities = ref.read(visibleEntityProvider);

    String letterOf(_EntitySummary e) => e.name.isEmpty
        ? ''
        : tx.isIdentity
        ? e.name.characters.first.toUpperCase()
        : e.name.characters.first
              .replaceAll('i', 'İ')
              .replaceAll('ı', 'I')
              .toUpperCase();

    return CodexIndex(
      page: widget.page,
      search: _searchController,
      searching: searching,
      count: l10n.codexCount('${matched.length}'),
      categories: tabs,
      category: _selectedSlugs.isEmpty ? null : (single ?? ' '),
      onCategory: (slug) => change(() {
        _selectedSlugs.clear();
        if (slug != null) _selectedSlugs.add(slug);
      }),
      filters: [
        if (categories.isNotEmpty)
          CodexFilter(
            Icons.filter_list,
            l10n.codexCategory,
            _selectedSlugs.length,
            () => _openFilterDialog(categories),
            () => change(_selectedSlugs.clear),
          ),
        CodexFilter(
          Icons.label_outline,
          l10n.codexSource,
          _selectedSources.length,
          sources.isEmpty ? null : () => _openSourceFilterDialog(sources),
          () => change(_selectedSources.clear),
        ),
        if (widget.pinning && !isPlayer)
          CodexFilter(
            Icons.public,
            l10n.codexSharing,
            _selectedShareModes.length,
            _openShareFilterDialog,
            () => change(_selectedShareModes.clear),
          ),
      ],
      sortLabel: switch (_sortMode) {
        _SortMode.name => l10n.codexSortName,
        _SortMode.category => l10n.codexSortCategory,
        _SortMode.source => l10n.codexSortSource,
      },
      sorts: [
        StyledAction(Icons.sort_by_alpha, l10n.codexSortName,
            () => change(() => _sortMode = _SortMode.name)),
        StyledAction(Icons.filter_list, l10n.codexSortCategory,
            () => change(() => _sortMode = _SortMode.category)),
        StyledAction(Icons.label_outline, l10n.codexSortSource,
            () => change(() => _sortMode = _SortMode.source)),
      ],
      onCreate: isPlayer ? null : () => _showCreateDialog(context, categories),
      recent: [
        for (final id in recentIds.take(12))
          if (entities[id] case final e?)
            CodexRecent(
              isSrdCard(e.source) ? tx.tr(e.categorySlug, e.name) : e.name,
              _artOf(id, catMap[e.categorySlug]),
              () => widget.onEntitySelected?.call(id),
            ),
      ],
      scroll: _scrollController,
      emptyText:
          summaries.isEmpty ? l10n.sidebarNoEntities : l10n.sidebarNoResults,
      itemCount: cap + (headerIndex >= 0 ? 1 : 0) + (hasMore ? 1 : 0),
      itemBuilder: (context, index) {
        if (hasMore && index == cap + (headerIndex >= 0 ? 1 : 0)) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: Center(
              child: StyledCaption(l10n.sidebarLoadingMore('${fullTotal - cap}')),
            ),
          );
        }
        if (index == headerIndex) {
          return _OtherEntitiesHeader(count: others.length, palette: palette);
        }
        final isOther = headerIndex >= 0 && index > headerIndex;
        final e = isOther ? others[index - headerIndex - 1] : matched[index];
        String? letter;
        if (palette.isBook &&
            _sortMode == _SortMode.name &&
            !searching &&
            !pinned.contains(e.id)) {
          final prev = index == 0 ? null : matched[index - 1];
          final l = letterOf(e);
          if (prev == null || pinned.contains(prev.id) || letterOf(prev) != l) {
            letter = l;
          }
        }
        return _entityRow(
          e,
          catMap,
          palette,
          dimmed: isOther,
          pinned: pinned.contains(e.id),
          shared: shared.contains(e.id),
          letter: letter,
        );
      },
    );
  }

  Future<void> _openSourceFilterDialog(Set<String> allSources) async {
    final palette = Theme.of(context).extension<DmToolColors>()!;
    final sorted = allSources.toList()..sort();
    final working = Set<String>.from(_selectedSources);

    await showDialog<void>(
      context: context,
      builder: (ctx) {
        final mq = MediaQuery.of(ctx);
        final width = mq.size.width.clamp(280.0, 420.0);
        final height = (mq.size.height * 0.7).clamp(320.0, 560.0);
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            return ReadingText(child: Dialog(
              insetPadding: const EdgeInsets.symmetric(
                horizontal: 24,
                vertical: 32,
              ),
              child: SizedBox(
                width: width,
                height: height,
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
                      child: Row(
                        children: [
                          Icon(
                            Icons.label_outline,
                            size: 18,
                            color: palette.tabActiveText,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            L10n.of(context)!.filterSourcesTitle,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: palette.tabActiveText,
                            ),
                          ),
                          const Spacer(),
                          TextButton(
                            onPressed: () => setDialogState(working.clear),
                            child: Text(
                              L10n.of(context)!.marketplaceFilterClear,
                              style: const TextStyle(fontSize: 12),
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.close, size: 18),
                            onPressed: () => Navigator.pop(ctx),
                          ),
                        ],
                      ),
                    ),
                    Divider(height: 1, color: palette.sidebarDivider),
                    Expanded(
                      child: ListView.builder(
                        itemCount: sorted.length,
                        itemBuilder: (_, i) {
                          final src = sorted[i];
                          final on = working.contains(src);
                          return InkWell(
                            onTap: () => setDialogState(() {
                              if (on) {
                                working.remove(src);
                              } else {
                                working.add(src);
                              }
                            }),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 4,
                              ),
                              child: Row(
                                children: [
                                  SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: Checkbox(
                                      value: on,
                                      visualDensity: const VisualDensity(
                                        horizontal: -4,
                                        vertical: -4,
                                      ),
                                      materialTapTargetSize:
                                          MaterialTapTargetSize.shrinkWrap,
                                      onChanged: (_) => setDialogState(() {
                                        if (on) {
                                          working.remove(src);
                                        } else {
                                          working.add(src);
                                        }
                                      }),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      src,
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: palette.tabActiveText,
                                      ),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                    Divider(height: 1, color: palette.sidebarDivider),
                    Padding(
                      padding: const EdgeInsets.all(8),
                      child: Row(
                        children: [
                          Text(
                            working.isEmpty
                                ? 'All sources shown'
                                : '${working.length} of ${sorted.length} selected',
                            style: TextStyle(
                              fontSize: 11,
                              color: palette.sidebarLabelSecondary,
                            ),
                          ),
                          const Spacer(),
                          TextButton(
                            onPressed: () => Navigator.pop(ctx),
                            child: Text(L10n.of(context)!.btnCancel),
                          ),
                          const SizedBox(width: 4),
                          FilledButton(
                            onPressed: () {
                              setState(() {
                                _selectedSources
                                  ..clear()
                                  ..addAll(working);
                                _visibleLimit = _kPageSize;
                              });
                              _persistFilter();
                              Navigator.pop(ctx);
                            },
                            child: Text(L10n.of(context)!.hubFilterApply),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ));
          },
        );
      },
    );
  }

  Future<void> _openShareFilterDialog() async {
    final palette = Theme.of(context).extension<DmToolColors>()!;
    final working = Set<_ShareFilter>.from(_selectedShareModes);

    final labels = <_ShareFilter, String>{
      _ShareFilter.builtin: L10n.of(context)!.shareFilterBuiltin,
      _ShareFilter.shared: L10n.of(context)!.shareFilterShared,
      _ShareFilter.notShared: L10n.of(context)!.shareFilterNotShared,
    };
    const order = <_ShareFilter>[
      _ShareFilter.builtin,
      _ShareFilter.shared,
      _ShareFilter.notShared,
    ];

    await showDialog<void>(
      context: context,
      builder: (ctx) {
        final mq = MediaQuery.of(ctx);
        final width = mq.size.width.clamp(280.0, 420.0);
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            return ReadingText(child: Dialog(
              insetPadding: const EdgeInsets.symmetric(
                horizontal: 24,
                vertical: 32,
              ),
              child: SizedBox(
                width: width,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
                      child: Row(
                        children: [
                          Icon(
                            Icons.share_outlined,
                            size: 18,
                            color: palette.tabActiveText,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            L10n.of(context)!.filterSharingTitle,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: palette.tabActiveText,
                            ),
                          ),
                          const Spacer(),
                          TextButton(
                            onPressed: () => setDialogState(working.clear),
                            child: Text(
                              L10n.of(context)!.marketplaceFilterClear,
                              style: const TextStyle(fontSize: 12),
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.close, size: 18),
                            onPressed: () => Navigator.pop(ctx),
                          ),
                        ],
                      ),
                    ),
                    Divider(height: 1, color: palette.sidebarDivider),
                    for (final mode in order)
                      InkWell(
                        onTap: () => setDialogState(() {
                          if (working.contains(mode)) {
                            working.remove(mode);
                          } else {
                            working.add(mode);
                          }
                        }),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          child: Row(
                            children: [
                              SizedBox(
                                width: 20,
                                height: 20,
                                child: Checkbox(
                                  value: working.contains(mode),
                                  visualDensity: const VisualDensity(
                                    horizontal: -4,
                                    vertical: -4,
                                  ),
                                  materialTapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                  onChanged: (_) => setDialogState(() {
                                    if (working.contains(mode)) {
                                      working.remove(mode);
                                    } else {
                                      working.add(mode);
                                    }
                                  }),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  labels[mode]!,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: palette.tabActiveText,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    Divider(height: 1, color: palette.sidebarDivider),
                    Padding(
                      padding: const EdgeInsets.all(8),
                      child: Row(
                        children: [
                          Text(
                            working.isEmpty
                                ? 'All entities shown'
                                : '${working.length} of 3 selected',
                            style: TextStyle(
                              fontSize: 11,
                              color: palette.sidebarLabelSecondary,
                            ),
                          ),
                          const Spacer(),
                          TextButton(
                            onPressed: () => Navigator.pop(ctx),
                            child: Text(L10n.of(context)!.btnCancel),
                          ),
                          const SizedBox(width: 4),
                          FilledButton(
                            onPressed: () {
                              setState(() {
                                _selectedShareModes
                                  ..clear()
                                  ..addAll(working);
                                _visibleLimit = _kPageSize;
                              });
                              _persistFilter();
                              Navigator.pop(ctx);
                            },
                            child: Text(L10n.of(context)!.hubFilterApply),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ));
          },
        );
      },
    );
  }

  Future<void> _openFilterDialog(List<EntityCategorySchema> categories) async {
    final palette = Theme.of(context).extension<DmToolColors>()!;
    // Local working set so the dialog can apply or cancel atomically.
    final working = Set<String>.from(_selectedSlugs);

    await showDialog<void>(
      context: context,
      // Barrier dismiss = cancel; "Apply" commits.
      barrierDismissible: true,
      builder: (ctx) {
        final mq = MediaQuery.of(ctx);
        // Wide dialog so 3 tier columns fit. Cap at 720; shrink on phones.
        final width = mq.size.width.clamp(320.0, 720.0);
        final height = (mq.size.height * 0.7).clamp(360.0, 600.0);

        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            return ReadingText(child: Dialog(
              insetPadding: const EdgeInsets.symmetric(
                horizontal: 24,
                vertical: 32,
              ),
              child: SizedBox(
                width: width,
                height: height,
                child: Column(
                  children: [
                    // Title + close
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
                      child: Row(
                        children: [
                          Icon(
                            Icons.filter_list,
                            size: 18,
                            color: palette.tabActiveText,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            L10n.of(context)!.filterCategoriesTitle,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: palette.tabActiveText,
                            ),
                          ),
                          const Spacer(),
                          IconButton(
                            icon: const Icon(Icons.close, size: 18),
                            onPressed: () => Navigator.pop(ctx),
                          ),
                        ],
                      ),
                    ),
                    Divider(height: 1, color: palette.sidebarDivider),
                    Expanded(
                      child: _CategoryFilterPanel(
                        categories: categories,
                        selected: working,
                        tierFor: _tierFor,
                        tierLabels: _tierLabels,
                        tierShort: _tierShort,
                        palette: palette,
                        onToggleSlug: (slug) {
                          setDialogState(() {
                            if (working.contains(slug)) {
                              working.remove(slug);
                            } else {
                              working.add(slug);
                            }
                          });
                        },
                        onToggleTier: (tier, allSelected) {
                          setDialogState(() {
                            final tierSlugs = categories
                                .where((c) => _tierFor(c.slug) == tier)
                                .map((c) => c.slug);
                            if (allSelected) {
                              working.removeAll(tierSlugs);
                            } else {
                              working.addAll(tierSlugs);
                            }
                          });
                        },
                        onClearAll: () => setDialogState(working.clear),
                      ),
                    ),
                    Divider(height: 1, color: palette.sidebarDivider),
                    Padding(
                      padding: const EdgeInsets.all(8),
                      child: Row(
                        children: [
                          Text(
                            working.isEmpty
                                ? 'All categories shown'
                                : '${working.length} of ${categories.length} selected',
                            style: TextStyle(
                              fontSize: 11,
                              color: palette.sidebarLabelSecondary,
                            ),
                          ),
                          const Spacer(),
                          TextButton(
                            onPressed: () => Navigator.pop(ctx),
                            child: Text(L10n.of(context)!.btnCancel),
                          ),
                          const SizedBox(width: 4),
                          FilledButton(
                            onPressed: () {
                              setState(() {
                                _selectedSlugs
                                  ..clear()
                                  ..addAll(working);
                                _visibleLimit = _kPageSize;
                              });
                              _persistFilter();
                              Navigator.pop(ctx);
                            },
                            child: Text(L10n.of(context)!.hubFilterApply),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ));
          },
        );
      },
    );
  }

  void _showCreateDialog(
    BuildContext context,
    List<EntityCategorySchema> categories,
  ) {
    final nameController = TextEditingController(text: 'New Record');
    String selectedSlug = categories.isNotEmpty ? categories.first.slug : 'npc';
    final palette = Theme.of(context).extension<DmToolColors>()!;
    final isPhone = getScreenType(context) == ScreenType.phone;

    // Yeni kart doğrudan paylaşıma işaretlenebilir — dünya offline olsa da.
    // Offline'da işaret sadece kaydedilir; dünya online'a alındığında publish
    // tohumu onu taşır. Varsayılan tier'a bağlı: Tier 0/1 (lookup + içerik)
    // açık, Tier 2 (DM/kampanya içeriği — NPC, sahne, quest) ve
    // seedExcludedSlugs (canavar, loot) kapalı. Kullanıcı kutuya dokunduysa
    // seçimi kategori değişse de korunur.
    final worldId = ref.read(activeCampaignIdProvider).valueOrNull;
    final canShare = widget.pinning &&
        ref.read(currentWorldRoleProvider).valueOrNull != WorldRole.player;
    bool? shareOverride;

    // Group by tier and sort alphabetically within each tier.
    final byTier = <int, List<EntityCategorySchema>>{0: [], 1: [], 2: []};
    for (final c in categories) {
      byTier[_tierFor(c.slug)]!.add(c);
    }
    // Free template: template order within a Tier.
    if (widget.schema == null || !isFreeTemplate(widget.schema!)) {
      for (final tierCats in byTier.values) {
        tierCats.sort((a, b) => a.name.compareTo(b.name));
      }
    }

    showDialog(
      context: context,
      builder: (ctx) {
        final mq = MediaQuery.of(ctx);
        final width = mq.size.width.clamp(320.0, 560.0);
        final height = (mq.size.height * 0.7).clamp(360.0, 600.0);

        return _DisposeWith(
          controller: nameController,
          child: StatefulBuilder(
          builder: (ctx, setDialogState) {
            // Varsayılan: Tier 0/1 açık, ama canavar ve loot asla
            // kendiliğinden işaretlenmez.
            bool shareChecked() =>
                shareOverride ??
                (_tierFor(selectedSlug) != 2 &&
                    !seedExcludedSlugs.contains(selectedSlug));

            void submit() {
              final name = nameController.text.trim();
              if (name.isEmpty) return;
              final id = ref
                  .read(entityProvider.notifier)
                  .create(selectedSlug, name: name);
              if (canShare && shareChecked()) {
                // ignore: discarded_futures
                ref.read(entitySharerProvider).setShared(
                      entityId: id,
                      shared: true,
                      worldId: worldId,
                    );
              }
              Navigator.pop(ctx);
              widget.onEntitySelected?.call(id);
            }

            Widget buildCategoryRow(EntityCategorySchema cat) {
              final isSelected = cat.slug == selectedSlug;
              return InkWell(
                onTap: () => setDialogState(() => selectedSlug = cat.slug),
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                  child: Row(
                    children: [
                      Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          color: _parseColor(cat.color),
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          cat.name,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: isSelected
                                ? FontWeight.w600
                                : FontWeight.normal,
                            color: palette.tabActiveText,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (isSelected)
                        Icon(Icons.check,
                            size: 14, color: palette.tabActiveText),
                    ],
                  ),
                ),
              );
            }

            Widget buildTierSection(int tier) {
              final tierCats = byTier[tier] ?? const [];
              if (tierCats.isEmpty) return const SizedBox.shrink();
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    color: palette.tabBg,
                    padding:
                        const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
                    child: Text(
                      _tierLabels[tier]!,
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: palette.tabActiveText,
                      ),
                    ),
                  ),
                  Divider(height: 1, color: palette.sidebarDivider),
                  for (final cat in tierCats) buildCategoryRow(cat),
                ],
              );
            }

            return ReadingText(child: Dialog(
              insetPadding:
                  const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
              child: SizedBox(
                width: width,
                height: height,
                child: Column(
                  children: [
                    // Title
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
                      child: Row(
                        children: [
                          Icon(
                            Icons.add_circle_outline,
                            size: 18,
                            color: palette.tabActiveText,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            L10n.of(ctx)!.btnCreate,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: palette.tabActiveText,
                            ),
                          ),
                          const Spacer(),
                          IconButton(
                            icon: const Icon(Icons.close, size: 18),
                            onPressed: () => Navigator.pop(ctx),
                          ),
                        ],
                      ),
                    ),
                    Divider(height: 1, color: palette.sidebarDivider),
                    // Name field
                    Padding(
                      padding:
                          const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      child: TextField(
                        controller: nameController,
                        decoration: InputDecoration(
                          labelText: L10n.of(context)!.sessionName,
                          border: const OutlineInputBorder(),
                          isDense: true,
                        ),
                        autofocus: true,
                        onSubmitted: (_) => submit(),
                      ),
                    ),
                    if (canShare)
                      CheckboxListTile(
                        dense: true,
                        controlAffinity: ListTileControlAffinity.leading,
                        contentPadding: const EdgeInsets.only(left: 12),
                        value: shareChecked(),
                        onChanged: (v) =>
                            setDialogState(() => shareOverride = v ?? false),
                        title: Text(
                          L10n.of(ctx)!.shareWithPlayers,
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                    Divider(height: 1, color: palette.sidebarDivider),
                    // Category label
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 6, 16, 2),
                      child: Text(
                        L10n.of(context)!.selectCategory,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: palette.sidebarLabelSecondary,
                        ),
                      ),
                    ),
                    // Tier-based category grid
                    Expanded(
                      child: isPhone
                          ? SingleChildScrollView(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 12),
                              child: Column(
                                crossAxisAlignment:
                                    CrossAxisAlignment.stretch,
                                children: [
                                  for (final tier in const [0, 1, 2])
                                    buildTierSection(tier),
                                ],
                              ),
                            )
                          : Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 12),
                              child: Row(
                                crossAxisAlignment:
                                    CrossAxisAlignment.stretch,
                                children: [
                                  for (final tier in const [0, 1, 2]) ...[
                                    Expanded(
                                      child: SingleChildScrollView(
                                        child:
                                            buildTierSection(tier),
                                      ),
                                    ),
                                    if (tier != 2)
                                      VerticalDivider(
                                        width: 1,
                                        thickness: 1,
                                        color: palette.sidebarDivider,
                                      ),
                                  ],
                                ],
                              ),
                            ),
                    ),
                    Divider(height: 1, color: palette.sidebarDivider),
                    // Actions
                    Padding(
                      padding: const EdgeInsets.all(8),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          TextButton(
                            onPressed: () => Navigator.pop(ctx),
                            child: Text(L10n.of(ctx)!.btnCancel),
                          ),
                          const SizedBox(width: 8),
                          FilledButton(
                            onPressed: submit,
                            child: Text(L10n.of(ctx)!.btnCreate),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ));
          },
        ),
        );
      },
    );
  }

  Color _parseColor(String hex) {
    try {
      final clean = hex.replaceFirst('#', '');
      return Color(int.parse('FF$clean', radix: 16));
    } catch (_) {
      return Colors.grey;
    }
  }

  /// Single entity row used by the sidebar list. [dimmed] = true for the
  /// "Other entities" section shown below the matches when a search query
  /// is active — opacity 0.5 so the matched block visually leads.
  Widget _entityRow(
    _EntitySummary entity,
    Map<String, EntityCategorySchema> catMap,
    DmToolColors palette, {
    required bool dimmed,
    required bool pinned,
    required bool shared,
    String? letter,
  }) {
    final cat = catMap[entity.categorySlug];
    final color = cat != null ? _parseColor(cat.color) : palette.tabText;
    // On touch the regular Draggable swallowed vertical drags so the
    // database list refused to scroll — fingers landing on an entity
    // row triggered a drag instead of a scroll. Switch to long-press
    // initiation on touch platforms (size-independent, so tablets in
    // desktop layout count too) so a plain swipe scrolls the list and
    // only a deliberate long-press picks up an entity. Mouse platforms
    // keep the immediate drag for the existing workflow.
    final touchDrag = isTouchPlatform ||
        getScreenType(context) == ScreenType.phone;
    final feedback = Material(
      elevation: 2,
      borderRadius: palette.cbr,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: palette.featureCardBg,
          borderRadius: palette.cbr,
        ),
        child: Text(
          entity.name,
          style: TextStyle(fontSize: 12, color: palette.tabActiveText),
        ),
      ),
    );
    final childWhenDragging = Opacity(
      opacity: 0.3,
      child: InkWell(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
          child: Text(
            entity.name,
            style: TextStyle(fontSize: 13, color: palette.tabText),
          ),
        ),
      ),
    );
    final inner = palette.isStyled
        ? CodexRow(
            page: widget.page,
            name: entity.name,
            category: cat?.name ?? entity.categorySlug,
            source: entity.source,
            art: _artOf(entity.id, cat),
            color: color,
            letter: letter,
            pinned: pinned,
            shared: shared,
            onTap: () => widget.onEntitySelected?.call(entity.id),
          )
        : _entityRowInner(
            entity,
            color,
            cat?.name ?? entity.categorySlug,
            palette,
            pinned,
            shared,
          );
    final row = Opacity(
      opacity: dimmed ? 0.5 : 1.0,
      child: touchDrag
          ? LongPressDraggable<String>(
              key: ValueKey(entity.id),
              data: entity.id,
              dragAnchorStrategy: pointerDragAnchorStrategy,
              feedback: feedback,
              childWhenDragging: childWhenDragging,
              child: inner,
            )
          : Draggable<String>(
              key: ValueKey(entity.id),
              data: entity.id,
              dragAnchorStrategy: pointerDragAnchorStrategy,
              feedback: feedback,
              childWhenDragging: childWhenDragging,
              child: inner,
            ),
    );
    return row;
  }

  Widget _entityRowInner(
    _EntitySummary entity,
    Color color,
    String categoryLabel,
    DmToolColors palette,
    bool pinned,
    bool shared,
  ) =>
      EntityRowTile(
        name: entity.name,
        source: entity.source,
        categoryLabel: categoryLabel,
        color: color,
        pinned: pinned,
        shared: shared,
        onTap: () => widget.onEntitySelected?.call(entity.id),
      );
}

/// Sidebar'daki entity satırı: renkli kategori noktası (pinliyse iğne,
/// paylaşıma işaretliyse dünya), ad + kaynak, sağda kategori etiketi. Kart
/// geçmişi sheet'i de bunu kullanıyor — iki liste görsel olarak aynı kalsın
/// diye.
class EntityRowTile extends StatelessWidget {
  final String name;
  final String source;
  final String categoryLabel;
  final Color color;
  final bool pinned;

  /// DM'in paylaşıma işaretlediği kart. Dünya offline'ken de doğru olabilir —
  /// işaret önden konulabiliyor.
  final bool shared;
  final VoidCallback? onTap;

  const EntityRowTile({
    required this.name,
    required this.source,
    required this.categoryLabel,
    required this.color,
    this.pinned = false,
    this.shared = false,
    this.onTap,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final palette = Theme.of(context).extension<DmToolColors>()!;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        child: Row(
          children: [
            // Category dot — swapped for a pin glyph while pinned, or a
            // globe while marked shared (same colour, same 11 px footprint).
            // Pin kazanır: iki işaret birden varsa iğne daha güçlü sinyal.
            SizedBox(
              width: 11,
              height: 11,
              child: pinned
                  ? Icon(Icons.push_pin, size: 11, color: color)
                  : shared
                  ? Icon(Icons.public, size: 11, color: color)
                  : Center(
                      child: Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: color,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    style: TextStyle(
                      fontSize: 13,
                      color: palette.tabActiveText,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (source.isNotEmpty)
                    Text(
                      source,
                      style: TextStyle(
                        fontSize: 10,
                        color: palette.sidebarLabelSecondary,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                ],
              ),
            ),
            Text(
              categoryLabel,
              style: TextStyle(
                fontSize: 10,
                color: palette.sidebarLabelSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Section divider rendered between the matched and the dimmed "other"
/// entities when a search query is active.
class _OtherEntitiesHeader extends StatelessWidget {
  final int count;
  final DmToolColors palette;
  const _OtherEntitiesHeader({required this.count, required this.palette});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 12, 8, 4),
      child: Row(
        children: [
          Expanded(child: Divider(color: palette.sidebarDivider)),
          const SizedBox(width: 8),
          Text(
            L10n.of(context)!.sidebarOtherEntities('$count'),
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w600,
              color: palette.sidebarLabelSecondary,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(child: Divider(color: palette.sidebarDivider)),
        ],
      ),
    );
  }
}

/// Tier-grouped category filter body — three side-by-side tier columns,
/// each with sticky header + 1-column scrollable list of checkboxes.
/// Hosted inside a `Dialog` (see `_openFilterDialog`); the dialog supplies
/// its own title bar and Apply/Cancel actions, so this widget renders only
/// the grid body.
///
/// Selected rows are rendered against a working copy that the host widget
/// applies on Apply.
class _CategoryFilterPanel extends StatelessWidget {
  final List<EntityCategorySchema> categories;
  final Set<String> selected;
  final int Function(String slug) tierFor;
  final Map<int, String> tierLabels;
  final Map<int, String> tierShort;
  final DmToolColors palette;
  final ValueChanged<String> onToggleSlug;
  final void Function(int tier, bool allSelected) onToggleTier;
  final VoidCallback onClearAll;

  const _CategoryFilterPanel({
    required this.categories,
    required this.selected,
    required this.tierFor,
    required this.tierLabels,
    required this.tierShort,
    required this.palette,
    required this.onToggleSlug,
    required this.onToggleTier,
    required this.onClearAll,
  });

  Color _parseColor(String hex) {
    try {
      final clean = hex.replaceFirst('#', '');
      return Color(int.parse('FF$clean', radix: 16));
    } catch (_) {
      return Colors.grey;
    }
  }

  @override
  Widget build(BuildContext context) {
    final byTier = <int, List<EntityCategorySchema>>{0: [], 1: [], 2: []};
    for (final c in categories) {
      byTier[tierFor(c.slug)]!.add(c);
    }

    return Padding(
      padding: const EdgeInsets.all(12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final tier in const [0, 1, 2]) ...[
            Expanded(child: _tierColumn(tier, byTier[tier] ?? const [])),
            if (tier != 2)
              VerticalDivider(
                width: 1,
                thickness: 1,
                color: palette.sidebarDivider,
              ),
          ],
        ],
      ),
    );
  }

  /// Single-tier column: sticky header on top, scrollable 1-column list of
  /// category checkboxes below. Three of these sit side-by-side in the
  /// expanded filter panel.
  Widget _tierColumn(int tier, List<EntityCategorySchema> tierCats) {
    final tierSlugs = tierCats.map((c) => c.slug).toSet();
    final selectedInTier = tierSlugs.where((s) => selected.contains(s)).length;
    final allSelected =
        selectedInTier == tierSlugs.length && tierSlugs.isNotEmpty;
    final partial = selectedInTier > 0 && !allSelected;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Tier header — bold label + bulk toggle + N/M counter.
        Container(
          color: palette.tabBg,
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
          child: Row(
            children: [
              _smallCheckbox(
                value: allSelected ? true : (partial ? null : false),
                tristate: true,
                onChanged: () => onToggleTier(tier, allSelected),
              ),
              const SizedBox(width: 3),
              Expanded(
                child: Text(
                  tierLabels[tier]!,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: palette.tabActiveText,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Text(
                '$selectedInTier/${tierSlugs.length}',
                style: TextStyle(
                  fontSize: 9,
                  color: palette.sidebarLabelSecondary,
                ),
              ),
            ],
          ),
        ),
        Divider(height: 1, color: palette.sidebarDivider),
        // Category list — own scroll axis so a long Tier-0 column doesn't
        // force the others to scroll in lockstep.
        Expanded(
          child: tierCats.isEmpty
              ? const SizedBox.shrink()
              : SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final cat in tierCats) _categoryRow(cat, tier),
                    ],
                  ),
                ),
        ),
      ],
    );
  }

  Widget _categoryRow(EntityCategorySchema cat, int tier) {
    // Tier badge dropped — outer column already encodes the tier.
    return InkWell(
      onTap: () => onToggleSlug(cat.slug),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
        child: Row(
          children: [
            _smallCheckbox(
              value: selected.contains(cat.slug),
              onChanged: () => onToggleSlug(cat.slug),
            ),
            const SizedBox(width: 3),
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                color: _parseColor(cat.color),
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 4),
            Expanded(
              child: Text(
                cat.name,
                style: TextStyle(fontSize: 11, color: palette.tabActiveText),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Compact checkbox — Material's min hit-target stays at 48dp; we shrink
  /// the painted box via Transform.scale and clamp the slot to 16x16.
  Widget _smallCheckbox({
    required bool? value,
    required VoidCallback onChanged,
    bool tristate = false,
  }) {
    return SizedBox(
      width: 16,
      height: 16,
      child: Transform.scale(
        scale: 0.75,
        child: Checkbox(
          value: value,
          tristate: tristate,
          visualDensity: const VisualDensity(horizontal: -4, vertical: -4),
          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          side: BorderSide(color: palette.sidebarDivider, width: 1),
          onChanged: (_) => onChanged(),
        ),
      ),
    );
  }
}

/// Disposes [controller] when the dialog leaves the tree. Disposing when
/// `showDialog` returns is too early: the text field still builds during the
/// closing animation.
class _DisposeWith extends StatefulWidget {
  final TextEditingController controller;
  final Widget child;

  const _DisposeWith({required this.controller, required this.child});

  @override
  State<_DisposeWith> createState() => _DisposeWithState();
}

class _DisposeWithState extends State<_DisposeWith> {
  @override
  void dispose() {
    widget.controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
