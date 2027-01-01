import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../application/providers/campaign_provider.dart';
import '../../../application/providers/entity_provider.dart';
import '../../../application/providers/role_provider.dart';
import '../../../application/providers/ui_state_provider.dart';
import '../../../application/providers/visible_entity_provider.dart';
import '../../../core/utils/screen_type.dart';
import '../../../domain/entities/online/world_role.dart';
import '../../theme/dm_tool_colors.dart';
import '../../widgets/styled/kit.dart';
import '../../widgets/resizable_split.dart';
import 'entity_card.dart';
import '../../l10n/app_localizations.dart';
import '../../widgets/srd_text.dart';
import '../../../application/providers/content_translator_provider.dart';

/// Son açılan kartların id'leri, en yeni başta, en fazla 50 tane. Kart
/// kapansa da listede kalır — mobil geçmiş FAB'i bunu gösterir. Oturumluk;
/// diske yazılmıyor. Family anahtarı [DatabaseScreen] ile aynı kapsam:
/// dünya adı, paket ekranında ise paket adı (activeCampaignProvider
/// override'ı yüzünden ikisi de aynı yerden gelir).
final dbRecentEntitiesProvider =
    StateProvider.family<List<String>, String>((_, _) => const []);

/// Panel başına aynı anda açık tutulan kart sayısı; aşılınca en eski kapanır.
const _phoneMaxOpenTabs = 5;
const _desktopMaxOpenTabs = 15;

/// Database tab — Dual-panel tabbed card workspace.
/// Python ui/tabs/database_tab.py birebir karşılığı:
/// Sol panel (EntityTabWidget) + Sağ panel (EntityTabWidget), splitter ile.
class DatabaseScreen extends ConsumerStatefulWidget {
  final bool editMode;
  final String? selectedEntityId;
  final ValueChanged<String>? onEntitySelected;
  /// Optional panel hint paired with [selectedEntityId]. 'left' or
  /// 'right' opens the target in that panel (if both panels are visible).
  /// 'opposite' isn't passed in directly — relation taps resolve it to a
  /// concrete 'left'/'right' before propagating.
  final String? selectedEntityPanel;

  /// Bumped by the host on every selection, so choosing the card again
  /// (after its tab closed) opens it, and any other rebuild (edit mode)
  /// does not.
  final int selectionSeq;

  /// Rulebook and Gallery: what a one-column Codex shows when no card is
  /// open (the index). With it the cards are a stack above that page.
  final Widget? home;

  /// How many cards lie on that stack, for the host's back button.
  final ValueChanged<int>? onDepthChanged;

  const DatabaseScreen({
    this.home,
    this.onDepthChanged,
    this.editMode = false,
    this.selectedEntityId,
    this.onEntitySelected,
    this.selectedEntityPanel,
    this.selectionSeq = 0,
    super.key,
  });

  @override
  ConsumerState<DatabaseScreen> createState() => DatabaseScreenState();
}

class DatabaseScreenState extends ConsumerState<DatabaseScreen> {
  final List<_TabEntry> _leftTabs = [];
  final List<_TabEntry> _rightTabs = [];
  int _leftActiveIndex = -1;
  int _rightActiveIndex = -1;
  String? _currentWorldKey;

  @override
  void didUpdateWidget(DatabaseScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Yalnız yeni bir seçim sekme açar. Eskiden "son açılan" id tutuluyor ve
    // sekme kapanınca sıfırlanıyordu; edit modu gibi ilgisiz bir rebuild
    // kapatılan kartı geri açıyordu.
    if (widget.selectedEntityId != null &&
        (widget.selectedEntityId != oldWidget.selectedEntityId ||
            widget.selectedEntityPanel != oldWidget.selectedEntityPanel ||
            widget.selectionSeq != oldWidget.selectionSeq)) {
      // Build sırasında provider değiştirilemez — frame sonrasına ertele
      final eid = widget.selectedEntityId!;
      final targetPanel = switch (widget.selectedEntityPanel) {
        'right' => _Panel.right,
        _ => _Panel.left,
      };
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _openTab(eid, panel: targetPanel);
      });
    }
  }

  void _openTab(String entityId, {_Panel panel = _Panel.left}) {
    final tabs = panel == _Panel.left ? _leftTabs : _rightTabs;
    _pushRecent(entityId);

    // Aynı tab zaten açıksa aktif yap
    final existing = tabs.indexWhere((t) => t.entityId == entityId);
    if (existing >= 0) {
      // Telefonda liste bir geçmiş yığını — zaten açık kart tepeye taşınır,
      // böylece geri tuşu her zaman en son açılanı kapatır.
      final phone =
          widget.home != null || getScreenType(context) == ScreenType.phone;
      setState(() {
        var idx = existing;
        if (phone && panel == _Panel.left && existing != tabs.length - 1) {
          tabs.add(tabs.removeAt(existing));
          idx = tabs.length - 1;
        }
        if (panel == _Panel.left) {
          _leftActiveIndex = idx;
        } else {
          _rightActiveIndex = idx;
        }
      });
      _persistOpenTabs();
      return;
    }

    // Diğer panelde de var mı kontrol et (varsa oraya focus)
    final otherTabs = panel == _Panel.left ? _rightTabs : _leftTabs;
    final otherExisting = otherTabs.indexWhere((t) => t.entityId == entityId);
    if (otherExisting >= 0) {
      setState(() {
        if (panel == _Panel.left) {
          _rightActiveIndex = otherExisting;
        } else {
          _leftActiveIndex = otherExisting;
        }
      });
      _persistOpenTabs();
      return;
    }

    final entities = ref.read(visibleEntityProvider);
    final entity = entities[entityId];
    final schema = ref.read(worldSchemaProvider);

    Color catColor = const Color(0xFF808080);
    if (entity != null) {
      final cat = _firstWhereOrNull(schema.categories, (c) => c.slug == entity.categorySlug);
      if (cat != null) catColor = parseHexColor(cat.color);
    }

    final entry = _TabEntry(
      entityId: entityId,
      title: entity?.name ?? L10n.of(context)!.lblUnknown,
      categorySlug: entity?.categorySlug ?? '',
      categoryColor: catColor,
    );

    setState(() {
      tabs.add(entry);
      // Yeni kart açıldıkça en eskiler kapanır; geçmiş FAB'i / sidebar
      // onları yine gösterir.
      final limit =
          widget.home != null || getScreenType(context) == ScreenType.phone
          ? _phoneMaxOpenTabs
          : _desktopMaxOpenTabs;
      while (tabs.length > limit) {
        tabs.removeAt(0);
      }
      if (panel == _Panel.left) {
        _leftActiveIndex = _leftTabs.length - 1;
      } else {
        _rightActiveIndex = _rightTabs.length - 1;
      }
    });
    _persistOpenTabs();
  }

  void _pushRecent(String entityId) {
    final scope = _worldKey();
    final cur = ref.read(dbRecentEntitiesProvider(scope));
    if (cur.firstOrNull == entityId) return;
    ref.read(dbRecentEntitiesProvider(scope).notifier).state = [
      entityId,
      ...cur.where((e) => e != entityId),
    ].take(50).toList();
  }

  void _closeTab(int index, _Panel panel) {
    setState(() {
      if (panel == _Panel.left) {
        _leftTabs.removeAt(index);
        if (_leftActiveIndex >= _leftTabs.length) _leftActiveIndex = _leftTabs.length - 1;
      } else {
        _rightTabs.removeAt(index);
        if (_rightActiveIndex >= _rightTabs.length) _rightActiveIndex = _rightTabs.length - 1;
      }
    });
    _persistOpenTabs();
  }

  /// Closes every tab showing [entityId] — fired when the entity is deleted
  /// from within a card so the tab doesn't linger as a blank page.
  void _closeTabForEntity(String entityId) {
    setState(() {
      _leftTabs.removeWhere((t) => t.entityId == entityId);
      _rightTabs.removeWhere((t) => t.entityId == entityId);
      if (_leftActiveIndex >= _leftTabs.length) _leftActiveIndex = _leftTabs.length - 1;
      if (_rightActiveIndex >= _rightTabs.length) _rightActiveIndex = _rightTabs.length - 1;
    });
    _persistOpenTabs();
  }

  /// Built-in bir entity edit'lenip homebrew kopya forklandığında, eski
  /// id'yi gösteren sekme(ler)i kopyaya geçirir. Orijinal built-in DB
  /// listesinde kalır (reload'da yeniden synth edilir) — yalnızca sekme
  /// kopyaya döner. [EntityNotifier.update] forku [entityForkRedirectProvider]
  /// üzerinden sinyaller.
  void _swapTab(String oldId, String newId) {
    final entity = ref.read(visibleEntityProvider)[newId];
    if (entity == null) return;
    final schema = ref.read(worldSchemaProvider);
    var catColor = const Color(0xFF808080);
    final cat = _firstWhereOrNull(
        schema.categories, (c) => c.slug == entity.categorySlug);
    if (cat != null) catColor = parseHexColor(cat.color);
    final replacement = _TabEntry(
      entityId: newId,
      title: entity.name,
      categorySlug: entity.categorySlug,
      categoryColor: catColor,
    );
    var swapped = false;
    setState(() {
      for (final tabs in [_leftTabs, _rightTabs]) {
        final idx = tabs.indexWhere((t) => t.entityId == oldId);
        if (idx >= 0) {
          tabs[idx] = replacement;
          swapped = true;
        }
      }
    });
    if (swapped) _persistOpenTabs();
  }

  /// Takes the top card off the stack; false when the index is showing.
  bool closeTop() {
    if (_leftTabs.isEmpty) return false;
    _closeTab(_leftActiveIndex.clamp(0, _leftTabs.length - 1), _Panel.left);
    return true;
  }

  /// Back to the index in one step.
  void closeAll() {
    if (_leftTabs.isEmpty) return;
    setState(() {
      _leftTabs.clear();
      _leftActiveIndex = -1;
    });
    _persistOpenTabs();
  }

  int _reportedDepth = -1;

  void _reportDepth(int depth) {
    if (widget.onDepthChanged == null || depth == _reportedDepth) return;
    _reportedDepth = depth;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onDepthChanged!(depth);
    });
  }

  String _worldKey() => ref.read(activeCampaignProvider) ?? '';

  void _persistOpenTabs() {
    Future(() {
      if (!mounted) return;
      final key = _worldKey();
      ref.read(uiStateProvider.notifier).update((s) {
        final left = Map<String, List<String>>.from(s.dbOpenLeftByWorld);
        final right = Map<String, List<String>>.from(s.dbOpenRightByWorld);
        final activeL = Map<String, int>.from(s.dbActiveLeftByWorld);
        final activeR = Map<String, int>.from(s.dbActiveRightByWorld);
        left[key] = _leftTabs.map((t) => t.entityId).toList();
        right[key] = _rightTabs.map((t) => t.entityId).toList();
        activeL[key] = _leftActiveIndex;
        activeR[key] = _rightActiveIndex;
        return s.copyWith(
          dbOpenLeftByWorld: left,
          dbOpenRightByWorld: right,
          dbActiveLeftByWorld: activeL,
          dbActiveRightByWorld: activeR,
        );
      });
    });
  }

  /// Restore open tabs for the given world key. Ghost ids (entity missing
  /// in current world) are dropped silently — protects against stale state
  /// when a world is renamed/reset or persistence predates a wipe.
  void restoreOpenTabsForWorld(String worldKey) {
    final uiState = ref.read(uiStateProvider);
    final entities = ref.read(visibleEntityProvider);
    final leftIds = uiState.dbOpenLeftByWorld[worldKey] ?? const <String>[];
    final rightIds = uiState.dbOpenRightByWorld[worldKey] ?? const <String>[];
    for (final eid in leftIds) {
      if (entities.containsKey(eid)) _openTab(eid, panel: _Panel.left);
    }
    for (final eid in rightIds) {
      if (entities.containsKey(eid)) _openTab(eid, panel: _Panel.right);
    }
    final activeL = uiState.dbActiveLeftByWorld[worldKey] ?? -1;
    final activeR = uiState.dbActiveRightByWorld[worldKey] ?? -1;
    setState(() {
      if (activeL >= 0 && activeL < _leftTabs.length) {
        _leftActiveIndex = activeL;
      }
      if (activeR >= 0 && activeR < _rightTabs.length) {
        _rightActiveIndex = activeR;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    // Built-in entity fork edildiğinde açık sekmeyi kopyaya geçir. Sinyal
    // bir Timer (debounced edit) içinden gelir → build dışı; yine de
    // provider mutasyonunu frame sonrasına erteleyip güvende kal.
    ref.listen(entityForkRedirectProvider, (_, next) {
      if (next == null) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _swapTab(next.oldId, next.newId);
        ref.read(entityForkRedirectProvider.notifier).state = null;
      });
    });

    final palette = Theme.of(context).extension<DmToolColors>()!;
    final screen = getScreenType(context);
    final schema = ref.watch(worldSchemaProvider);
    final worldKey = ref.watch(activeCampaignProvider) ?? '';

    // Player rolü DB tab'inde salt-okunur — edit mode zorla kapatılır.
    // DM ve offline (none) için davranış değişmez.
    final isPlayer =
        ref.watch(currentWorldRoleProvider).valueOrNull == WorldRole.player;
    final editMode = widget.editMode && !isPlayer;

    // World id değiştiğinde mevcut tablar temizlenir, yeni dünyaya ait
    // persisted tablar restore edilir. Aksi halde eski dünyadan kalan id'ler
    // "Unknown" başlıklı boş tab olarak görünüyordu.
    if (worldKey != _currentWorldKey) {
      _currentWorldKey = worldKey;
      _leftTabs.clear();
      _rightTabs.clear();
      _leftActiveIndex = -1;
      _rightActiveIndex = -1;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _currentWorldKey == worldKey) {
          restoreOpenTabsForWorld(worldKey);
        }
      });
    }

    // Mobile: tek panel
    final home = widget.home;
    _reportDepth(home == null ? 0 : _leftTabs.length);
    if (screen == ScreenType.phone || home != null) {
      if (_leftTabs.isEmpty && home == null) {
        return _EmptyPanel(palette: palette);
      }
      final active = _leftTabs.isEmpty
          ? 0
          : _leftActiveIndex.clamp(0, _leftTabs.length - 1) +
                (home == null ? 0 : 1);
      // Sekme çubuğu yok: açık kartlar bir geçmiş yığını, geri tuşu üsttekini
      // kapatır (_handleBack). IndexedStack alttakileri mount tutuyor →
      // geri dönünce kart scroll/state'i yerinde.
      return IndexedStack(
        index: active,
        sizing: StackFit.expand,
        children: [
          ?home,
          for (final t in _leftTabs)
            EntityCard(
              key: ValueKey(t.entityId),
              entityId: t.entityId,
              categorySchema: _firstWhereOrNull(
                  schema.categories, (c) => c.slug == t.categorySlug),
              readOnly: !editMode,
              panelId: 'left',
              onDeleted: () => _closeTabForEntity(t.entityId),
            ),
        ],
      );
    }

    // Rulebook and Gallery: one page until a card is opened beside it. The
    // right edge takes a dragged card.
    if (palette.isStyled && _rightTabs.isEmpty) {
      return Stack(
        children: [
          _panelOf(_Panel.left, palette, editMode, schema),
          Positioned(
            top: 0,
            bottom: 0,
            right: 0,
            width: 220,
            child: _DragDropZone(
              highlightColor: palette.tabIndicator,
              onAccept: (id) => _openTab(id, panel: _Panel.right),
              child: const SizedBox.expand(),
            ),
          ),
        ],
      );
    }

    // Desktop/Tablet: Dual-panel with resizable splitter
    final uiState = ref.read(uiStateProvider);

    return ResizableSplit(
      axis: Axis.horizontal,
      initialRatio: uiState.dbSplitterRatio,
      minFirstSize: 200,
      minSecondSize: 200,
      palette: palette,
      onRatioChanged: (r) {
        ref.read(uiStateProvider.notifier).update((s) => s.copyWith(dbSplitterRatio: r));
      },
      first: _panelOf(_Panel.left, palette, editMode, schema),
      second: _panelOf(_Panel.right, palette, editMode, schema),
    );
  }

  Widget _panelOf(
    _Panel panel,
    DmToolColors palette,
    bool editMode,
    dynamic schema,
  ) {
    final left = panel == _Panel.left;
    return _DragDropZone(
      highlightColor: palette.tabIndicator,
      onAccept: (id) => _openTab(id, panel: panel),
      child: _TabPanel(
        tabs: left ? _leftTabs : _rightTabs,
        activeIndex: left ? _leftActiveIndex : _rightActiveIndex,
        palette: palette,
        editMode: editMode,
        schema: schema,
        panelId: left ? 'left' : 'right',
        onSelect: (i) {
          setState(() {
            if (left) {
              _leftActiveIndex = i;
            } else {
              _rightActiveIndex = i;
            }
          });
          _persistOpenTabs();
        },
        onClose: (i) => _closeTab(i, panel),
        onEntityDeleted: _closeTabForEntity,
      ),
    );
  }
}

enum _Panel { left, right }

T? _firstWhereOrNull<T>(Iterable<T> items, bool Function(T) test) {
  for (final item in items) {
    if (test(item)) return item;
  }
  return null;
}

class _TabEntry {
  final String entityId;
  final String title;
  final String categorySlug;
  final Color categoryColor;

  _TabEntry({required this.entityId, required this.title, required this.categorySlug, required this.categoryColor});
}

/// Tek bir panel: üstte tab bar, altta entity card.
class _TabPanel extends ConsumerWidget {
  final List<_TabEntry> tabs;
  final int activeIndex;
  final DmToolColors palette;
  final bool editMode;
  final dynamic schema;
  final String? panelId;
  final ValueChanged<int> onSelect;
  final ValueChanged<int> onClose;
  final ValueChanged<String>? onEntityDeleted;

  const _TabPanel({
    required this.tabs,
    required this.activeIndex,
    required this.palette,
    required this.editMode,
    this.schema,
    this.panelId,
    required this.onSelect,
    required this.onClose,
    this.onEntityDeleted,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (tabs.isEmpty) {
      return _EmptyPanel(palette: palette);
    }

    final active = activeIndex.clamp(0, tabs.length - 1);

    // IndexedStack keeps non-active tabs mounted (Offstage). Switching tabs
    // skips re-running EntityCard initState + first computedFields evaluate.
    // Memory cost: O(open tabs) — open tabs are user-controlled, low.
    return Column(
      children: [
        _TabBar(
          tabs: tabs,
          activeIndex: active,
          palette: palette,
          onSelect: onSelect,
          onClose: onClose,
        ),
        Expanded(
          child: IndexedStack(
            index: active,
            sizing: StackFit.expand,
            children: [
              for (final t in tabs)
                EntityCard(
                  key: ValueKey(t.entityId),
                  entityId: t.entityId,
                  categorySchema: schema == null
                      ? null
                      : _firstWhereOrNull(
                          schema.categories, (c) => c.slug == t.categorySlug),
                  readOnly: !editMode,
                  panelId: panelId,
                  onDeleted: () => onEntityDeleted?.call(t.entityId),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Tab bar — Python EntityTabWidget karşılığı.
class _TabBar extends ConsumerWidget {
  final List<_TabEntry> tabs;
  final int activeIndex;
  final DmToolColors palette;
  final ValueChanged<int> onSelect;
  final ValueChanged<int> onClose;

  const _TabBar({
    required this.tabs,
    required this.activeIndex,
    required this.palette,
    required this.onSelect,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Live entity map — keeps tab titles fresh when entities arrive async
    // (mobile race) or get renamed without forcing a tab list rebuild.
    final entities = ref.watch(visibleEntityProvider);
    // Sekme adları SRD çevirisiyle gösterilir; tablo yüklenince yeniden çiz.
    ref.watch(contentTranslatorProvider);
    return Container(
      height: palette.isStyled ? 44 : 36,
      padding: palette.isStyled
          ? EdgeInsets.symmetric(horizontal: palette.isBook ? 28 : 4)
          : null,
      decoration: palette.isGallery
          ? null
          : BoxDecoration(
              color: palette.isBook ? palette.canvasBg : palette.tabBg,
              border: Border(bottom: BorderSide(color: palette.sidebarDivider)),
            ),
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        itemCount: tabs.length,
        itemBuilder: (context, i) {
          final tab = tabs[i];
          final isActive = i == activeIndex;
          final catColor = tab.categoryColor;
          final liveEntity = entities[tab.entityId];
          final title =
              liveEntity != null ? srdName(context, liveEntity) : tab.title;

          return GestureDetector(
            key: ValueKey(tab.entityId),
            onTap: () => onSelect(i),
            onTertiaryTapUp: (_) => onClose(i),
            child: Container(
              padding: EdgeInsets.symmetric(
                horizontal: palette.isBook ? 10 : 12,
              ),
              margin: palette.isGallery
                  ? const EdgeInsets.fromLTRB(0, 4, 6, 4)
                  : const EdgeInsets.only(right: 1),
              decoration: switch (palette.layout) {
                LayoutStyle.klasik => BoxDecoration(
                    color: isActive ? palette.tabActiveBg : palette.tabBg,
                  ),
                LayoutStyle.kitap => BoxDecoration(
                    border: Border(
                      bottom: BorderSide(
                        width: 3,
                        color: isActive ? palette.headInk : Colors.transparent,
                      ),
                    ),
                  ),
                LayoutStyle.vitrin => BoxDecoration(
                    color: isActive ? palette.featureCardBg : null,
                    borderRadius: palette.buttonRadius,
                  ),
              },
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(color: catColor, shape: BoxShape.circle),
                  ),
                  const SizedBox(width: 6),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 140),
                    child: Text(
                      title,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: palette.isStyled ? palette.headingFont : null,
                        fontSize: palette.isBook
                            ? 16
                            : palette.isGallery
                            ? 13
                            : 12,
                        color: isActive ? palette.tabActiveText : palette.tabText,
                        fontWeight: isActive ? FontWeight.w600 : FontWeight.normal,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  InkWell(
                    borderRadius: context.dmRadius(8),
                    onTap: () => onClose(i),
                    child: Padding(
                      padding: const EdgeInsets.all(2),
                      child: Icon(
                        Icons.close,
                        size: 14,
                        color: isActive ? palette.tabText : palette.sidebarLabelSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// DragTarget wrapper — child'ı drag sırasında rebuild etmez, sadece border gösterir.
class _DragDropZone extends StatelessWidget {
  final Color highlightColor;
  final ValueChanged<String> onAccept;
  final Widget child;

  const _DragDropZone({
    required this.highlightColor,
    required this.onAccept,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return DragTarget<String>(
      onAcceptWithDetails: (details) => onAccept(details.data),
      builder: (context, candidateData, rejectedData) {
        return Stack(
          fit: StackFit.expand,
          children: [
            child,
            if (candidateData.isNotEmpty)
              IgnorePointer(
                child: Container(
                  decoration: BoxDecoration(
                    border: Border.all(color: highlightColor, width: 2),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// `#RRGGBB` → Color. Kart geçmişi sheet'i de kullanıyor.
Color parseHexColor(String hex) {
  try {
    final clean = hex.replaceFirst('#', '');
    return Color(int.parse('FF$clean', radix: 16));
  } catch (_) {
    return const Color(0xFF808080);
  }
}

/// Boş panel placeholder.
class _EmptyPanel extends StatelessWidget {
  final DmToolColors palette;

  const _EmptyPanel({required this.palette});

  @override
  Widget build(BuildContext context) {
    if (palette.isStyled) {
      return Center(
        child: SingleChildScrollView(
          child: StyledEmpty(
            icon: Icons.auto_stories_outlined,
            text: L10n.of(context)!.dbSelectEntityHint,
          ),
        ),
      );
    }
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.description_outlined, size: 40, color: palette.sidebarLabelSecondary.withValues(alpha: 0.4)),
          const SizedBox(height: 8),
          Text(
            L10n.of(context)!.dbSelectEntityHint,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: palette.sidebarLabelSecondary,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }
}
