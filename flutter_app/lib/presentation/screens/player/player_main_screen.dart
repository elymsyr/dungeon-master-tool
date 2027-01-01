import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../application/providers/campaign_provider.dart';
import '../../../application/providers/edit_mode_provider.dart';
import '../../../application/providers/entity_provider.dart';
import '../../../application/providers/global_loading_provider.dart';
import '../../../application/providers/soundpad_provider.dart';
import '../../../application/providers/undo_redo_provider.dart';
import '../../../application/services/pdf_library_service.dart';
import '../../../application/services/pending_write_buffer.dart';
import '../../../core/utils/screen_type.dart';
import '../../dialogs/bug_report_dialog.dart';
import '../../dialogs/import_package_dialog.dart';
import '../../l10n/app_localizations.dart';
import '../../theme/dm_tool_colors.dart';
import '../../widgets/app_icon_image.dart';
import '../../widgets/dice/dice_fab.dart';
import '../../widgets/world_open_splash.dart';
import '../../widgets/entity_sidebar.dart';
import '../../widgets/lazy_indexed_stack.dart';
import '../../widgets/pdf_sidebar.dart';
import '../../widgets/save_sync_indicator.dart';
import '../../widgets/soundpad_player_sidebar.dart';
import '../../widgets/styled/kit.dart';
import '../../widgets/styled/nav.dart';
import '../../widgets/styled/world_frame.dart';
import '../database/database_screen.dart';
import '../hub/settings_tab.dart';
import '../hub/worlds_tab.dart';
import '../mind_map/mind_map_screen.dart';
import 'player_character_tab.dart';
import 'player_second_screen_tab.dart';
import '../../widgets/styled/reading_text.dart';

/// Player için MainScreen. DM görünümünü birebir takip eder (sol entity
/// sidebar, tab bar, sağ PDF/Soundpad overlay, AppBar action butonları),
/// fakat yetki kısıtlı: media gallery yok, package import yok (view-only),
/// projection icon yok, share/import butonları role-gated.
class PlayerMainScreen extends ConsumerStatefulWidget {
  const PlayerMainScreen({super.key});

  @override
  ConsumerState<PlayerMainScreen> createState() => _PlayerMainScreenState();
}

class _PlayerMainScreenState extends ConsumerState<PlayerMainScreen> {
  int _tabIndex = 0;
  final _databaseKey = GlobalKey<DatabaseScreenState>();

  /// Kitap ve Vitrin: telefonda açık kart sayısı.
  final _cardDepth = ValueNotifier(0);

  /// Kitap ve Vitrin: Kodeks dışındaki sekmelerde kart listesi açık mı.
  bool _indexElsewhere = false;
  String? _selected;
  int _selectionSeq = 0;

  /// Every selection counts, the same card again too (DatabaseScreen).
  String? get _selectedEntityId => _selected;
  set _selectedEntityId(String? id) {
    _selected = id;
    _selectionSeq++;
  }

  // Left sidebar state
  bool _sidebarOpen = true;
  double _sidebarWidth = 280;
  static const double _minSidebarWidth = 200;
  static const double _maxSidebarWidth = 450;
  late final ValueNotifier<double> _sidebarWidthNotifier;

  // Right sidebar state (PDF / Soundpad — mutually exclusive)
  _RightSidebar _rightSidebar = _RightSidebar.none;
  double _rightSidebarWidth = 450;
  static const double _minRightSidebarWidth = 360;
  static const double _maxRightSidebarWidth = 700;
  late final ValueNotifier<double> _rightSidebarWidthNotifier;
  static const double _minCenterWidth = 480;
  static const double _tabBarHeight = 38;

  // PDF tab state
  List<String> _pdfOpenPaths = [];
  int _pdfActiveIndex = -1;
  static const int _maxPdfTabs = 10;

  static const _tabIcons = [
    Icons.storage, // Database
    Icons.account_tree, // Mind Map
    Icons.person, // Character
    Icons.cast, // Second Screen
  ];

  /// Map player tab index → undoRedoDispatcher tab index.
  /// Database (0) → 0, Mind Map (1) → 2. Others → -1 (no undo/redo).
  int _undoTabIndex(int playerTab) => switch (playerTab) {
        0 => 0,
        1 => 2,
        _ => -1,
      };

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_handleGlobalKey);
    _sidebarWidthNotifier = ValueNotifier(_sidebarWidth);
    _rightSidebarWidthNotifier = ValueNotifier(_rightSidebarWidth);
  }

  @override
  void dispose() {
    _cardDepth.dispose();
    _sidebarWidthNotifier.dispose();
    _rightSidebarWidthNotifier.dispose();
    HardwareKeyboard.instance.removeHandler(_handleGlobalKey);
    super.dispose();
  }

  void _openWorldSettings() {
    final worldId = ref.read(activeCampaignProvider);
    if (worldId == null) return;
    showWorldSettingsDialog(context, ref, worldId,
        ref.read(activeWorldNameProvider).valueOrNull ?? worldId,
        readOnly: true);
  }

  Future<void> _exitToHub() async {
    final l10n = L10n.of(context)!;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => ReadingText(child: AlertDialog(
        title: Text(l10n.worldExitConfirmTitle),
        content: Text(l10n.worldExitConfirmBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(l10n.btnCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(l10n.mainBackToHub),
          ),
        ],
      )),
    );
    if (confirmed != true) return;
    if (!mounted) return;
    // Çıkışta pending row-level edit'leri flush + (online ise) outbox
    // forceTick — player'ın debounce'lu karakter düzenlemeleri kaybolmasın.
    await withLoading(
      ref.read(globalLoadingProvider.notifier),
      'exit-world',
      L10n.of(context)!.savingEllipsis,
      () async {
        await ref.read(pendingWriteBufferProvider).flush();
      },
    );
    ref.invalidate(campaignInfoListProvider);
    ref.read(soundpadStateProvider.notifier).stopAll();
    if (mounted) context.go('/hub');
  }

  @override
  Widget build(BuildContext context) {
    // Cross-device hydrate gate — see main_screen.dart for rationale.
    if (ref.watch(activeCampaignLoadingProvider)) {
      return const WorldOpenSplash();
    }
    final l10n = L10n.of(context)!;
    final palette = Theme.of(context).extension<DmToolColors>()!;
    final worldTitle = ref.watch(activeWorldNameProvider).valueOrNull ?? '';
    // Auto-sync: worldMirrorApplierProvider _MainScreenState'te (MainScreen
    // build) watch edilir — realtime subscribe + applyInitialState player
    // için de otomatik çalışır. Sync butonu yalnızca manuel "Retry".

    final editMode = ref.watch(editModeProvider);
    final schema = ref.read(worldSchemaProvider);
    final screen = getScreenType(context);
    final isLandscapePhone = screen == ScreenType.phone &&
        MediaQuery.orientationOf(context) == Orientation.landscape;

    final tabLabels = [
      l10n.tabDatabase,
      l10n.tabMindMap,
      l10n.playerTabCharacter,
      l10n.playerTabSecondScreen,
    ];

    final wide = styledWide(context);
    void openCard(String id) => setState(() {
      _selectedEntityId = id;
      _tabIndex = 0;
    });
    // Vitrin'de sayfa üst ve alt çubuğun altından geçer.
    Widget inset(Widget child) =>
        palette.isGallery && !wide ? SafeArea(child: child) : child;

    final tabStack = LazyIndexedStack(
      index: _tabIndex,
      // Pre-warm offstage tabs after first paint so tab switches are
      // cheap IndexedStack swaps instead of cold subtree mounts.
      prewarm: true,
      children: [
        DatabaseScreen(
          key: palette.isStyled ? _databaseKey : null,
          home: palette.isStyled && !wide
              ? EntitySidebar(
                  page: true,
                  schema: schema,
                  onEntitySelected: openCard,
                )
              : null,
          onDepthChanged: (n) => _cardDepth.value = n,
          editMode: editMode,
          selectedEntityId: _selectedEntityId,
          selectionSeq: _selectionSeq,
          selectedEntityPanel: null,
          onEntitySelected: (id) => setState(() => _selectedEntityId = id),
        ),
        inset(MindMapScreen(editMode: editMode, onOpenEntity: openCard)),
        inset(const PlayerCharacterTab()),
        inset(const PlayerSecondScreenTab()),
      ],
    );

    if (palette.isStyled) {
      return _styledShell(
        palette,
        l10n,
        wide: wide,
        landscapePhone: isLandscapePhone,
        title: worldTitle,
        tabLabels: tabLabels,
        editMode: editMode,
        tabStack: tabStack,
        index: EntitySidebar(schema: schema, onEntitySelected: openCard),
      );
    }

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _exitToHub();
      },
      child: Scaffold(
        appBar: AppBar(
          titleSpacing: isLandscapePhone ? 0 : 8,
          automaticallyImplyLeading: false,
          leading: IconButton(
            icon: Icon(
              isLandscapePhone ? Icons.menu : Icons.arrow_back,
              size: 22,
            ),
            tooltip: isLandscapePhone ? l10n.mainMenu : l10n.mainBackToHub,
            onPressed: isLandscapePhone
                ? () => _showLandscapeNavSheet(tabLabels, palette)
                : _exitToHub,
          ),
          title: Row(
            children: [
              const AppIconImage(size: 30),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  worldTitle,
                  style: const TextStyle(
                      fontWeight: FontWeight.bold, fontSize: 15),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          actions: [
            _UndoRedoButtons(undoTabIndex: _undoTabIndex(_tabIndex)),
            const SizedBox(width: 4),
            const SaveSyncIndicator(),
            const SizedBox(width: 4),
            // Edit Mode toggle
            IconButton(
              icon: Icon(
                editMode ? Icons.visibility : Icons.edit,
                color: editMode ? palette.tokenBorderActive : null,
              ),
              tooltip: editMode ? l10n.mainViewMode : l10n.mainEditMode,
              onPressed: () =>
                  ref.read(editModeProvider.notifier).update((s) => !s),
            ),
            if (screen == ScreenType.phone) ...[
              PopupMenuButton<String>(
                icon: const Icon(Icons.more_vert, size: 20),
                onSelected: (action) {
                  switch (action) {
                    case 'packages':
                      ImportPackageDialog.show(context, viewOnly: true);
                    case 'settings':
                      _openWorldSettings();
                    case 'app_settings':
                      SettingsTab.show(context);
                    case 'bug':
                      BugReportDialog.show(context);
                  }
                },
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: 'packages',
                    child: Row(children: [
                      const Icon(Icons.inventory_2, size: 18),
                      const SizedBox(width: 8),
                      Text(l10n.importPackage),
                    ]),
                  ),
                  const PopupMenuDivider(),
                  PopupMenuItem(
                    value: 'settings',
                    child: Row(children: [
                      const Icon(Icons.info_outline, size: 18),
                      const SizedBox(width: 8),
                      Text(l10n.tabSettings),
                    ]),
                  ),
                  PopupMenuItem(
                    value: 'app_settings',
                    child: Row(children: [
                      const Icon(Icons.settings_outlined, size: 18),
                      const SizedBox(width: 8),
                      Text(l10n.appSettings),
                    ]),
                  ),
                  const PopupMenuDivider(),
                  PopupMenuItem(
                    value: 'bug',
                    child: Row(children: [
                      const Icon(Icons.bug_report_outlined, size: 18),
                      const SizedBox(width: 8),
                      Text(l10n.menuReportBug),
                    ]),
                  ),
                ],
              ),
            ] else ...[
              // Packages — view-only (player can browse but cannot install)
              IconButton(
                icon: const Icon(Icons.inventory_2, size: 20),
                tooltip: l10n.mainPackages,
                onPressed: () =>
                    ImportPackageDialog.show(context, viewOnly: true),
              ),
              // Dünya ayarları — oyuncu için yalnız görüntüleme.
              IconButton(
                icon: const Icon(Icons.info_outline, size: 20),
                tooltip: l10n.tabSettings,
                onPressed: _openWorldSettings,
              ),
              // Uygulama ayarları — tema, zar teması, dil.
              IconButton(
                icon: const Icon(Icons.settings_outlined, size: 20),
                tooltip: l10n.appSettings,
                onPressed: () => SettingsTab.show(context),
              ),
              // Bug report
              IconButton(
                icon: const Icon(Icons.bug_report_outlined, size: 20),
                tooltip: l10n.menuReportBug,
                onPressed: () => BugReportDialog.show(context),
              ),
            ],
            const SizedBox(width: 4),
          ],
        ),
        body: RepaintBoundary(
          child: switch (screen) {
            ScreenType.desktop => _buildDesktopBody(
                palette: palette,
                schema: schema,
                tabStack: tabStack,
                tabLabels: tabLabels,
                l10n: l10n,
              ),
            ScreenType.tablet => Row(
                children: [
                  SingleChildScrollView(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: MediaQuery.sizeOf(context).height -
                            kToolbarHeight -
                            MediaQuery.paddingOf(context).top,
                      ),
                      child: IntrinsicHeight(
                        child: NavigationRail(
                          selectedIndex: _tabIndex,
                          onDestinationSelected: (i) =>
                              setState(() => _tabIndex = i),
                          labelType: NavigationRailLabelType.selected,
                          destinations: List.generate(
                            tabLabels.length,
                            (i) => NavigationRailDestination(
                              icon: Icon(_tabIcons[i]),
                              label: Text(tabLabels[i]),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const VerticalDivider(width: 1),
                  Expanded(child: tabStack),
                ],
              ),
            ScreenType.phone => tabStack,
          },
        ),
        // Mobile/tablet: entity sidebar on the database tab, dice on every
        // tab (desktop places dice in the Stack).
        floatingActionButton: screen != ScreenType.desktop
            ? Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_tabIndex == 0) ...[
                    StackFab(
                      heroTag: 'player_main_screen_entity_sidebar_fab',
                      onPressed: _showMobileSidebar,
                      child: const Icon(Icons.list),
                    ),
                    const SizedBox(height: kFabGap),
                  ],
                  // Telefon/tablette sağ panel yok; Soundpad alttan açılır.
                  StackFab(
                    heroTag: 'player_main_screen_soundpad_fab',
                    onPressed: () => _showMobileSoundpad(palette),
                    child: const Icon(Icons.music_note),
                  ),
                  const SizedBox(height: kFabGap),
                  const DiceFab(),
                ],
              )
            : null,
        bottomNavigationBar: (screen == ScreenType.phone && !isLandscapePhone)
            ? _PlayerBottomTabBar(
                tabIcons: _tabIcons,
                tabLabels: tabLabels,
                selectedIndex: _tabIndex,
                onSelect: (i) => setState(() => _tabIndex = i),
                palette: palette,
              )
            : null,
      ),
    );
  }

  /// Kural Kitabı ve Vitrin kabuğu (MainScreen'deki karşılığıyla aynı).
  Widget _styledShell(
    DmToolColors palette,
    L10n l10n, {
    required bool wide,
    required bool landscapePhone,
    required String title,
    required List<String> tabLabels,
    required bool editMode,
    required Widget tabStack,
    required Widget index,
  }) {
    FramePanel panel(_RightSidebar p, IconData icon, String label) =>
        FramePanel(
          icon,
          label,
          () => setState(
            () => _rightSidebar = _rightSidebar == p ? _RightSidebar.none : p,
          ),
          open: _rightSidebar == p,
        );

    return ListenableBuilder(
      listenable: _cardDepth,
      builder: (context, _) {
        final onCard = !wide && _tabIndex == 0 && _cardDepth.value > 0;
        void back() {
          if (onCard && (_databaseKey.currentState?.closeTop() ?? false)) {
            return;
          }
          _exitToHub();
        }

        return PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) back();
          },
          child: StyledWorldFrame(
            title: onCard ? l10n.tabDatabase : title,
            backTooltip: onCard ? l10n.tabDatabase : l10n.mainBackToHub,
            onBack: back,
            overArt: onCard,
            onMenu: landscapePhone
                ? () => _showLandscapeNavSheet(tabLabels, palette)
                : null,
            entries: [
              for (final (i, label) in tabLabels.indexed)
                NavEntry(_tabIcons[i], label),
            ],
            selected: _tabIndex,
            onSelect: (i) {
              // Kodeks'teyken Kodeks'e dokunmak listeye döner.
              if (i == 0 && _tabIndex == 0) {
                _databaseKey.currentState?.closeAll();
              }
              setState(() => _tabIndex = i);
            },
            tools: [
              _UndoRedoButtons(
                undoTabIndex: _undoTabIndex(_tabIndex),
                onlyUsable: !wide,
              ),
              const SaveSyncIndicator(),
              if (!wide)
                IconButton(
                  icon: const Icon(Icons.music_note_outlined),
                  tooltip: l10n.tabSoundpad,
                  onPressed: () => _showMobileSoundpad(palette),
                ),
              IconButton(
                icon: Icon(
                  editMode ? Icons.visibility_outlined : Icons.edit_outlined,
                  color: editMode ? palette.accentInk : null,
                ),
                tooltip: editMode ? l10n.mainViewMode : l10n.mainEditMode,
                onPressed: () =>
                    ref.read(editModeProvider.notifier).update((s) => !s),
              ),
            ],
            more: () => [
              StyledAction(
                Icons.inventory_2_outlined,
                l10n.mainPackages,
                () => ImportPackageDialog.show(context, viewOnly: true),
              ),
              StyledAction(
                Icons.info_outline,
                l10n.worldSettings,
                _openWorldSettings,
              ),
              StyledAction(
                Icons.settings_outlined,
                l10n.appSettings,
                () => SettingsTab.show(context),
              ),
              StyledAction(
                Icons.bug_report_outlined,
                l10n.menuReportBug,
                () => BugReportDialog.show(context),
              ),
            ],
            body: tabStack,
            index: wide
                ? _resizable(
                    palette,
                    _sidebarWidthNotifier,
                    index,
                    onDrag: (dx) => _sidebarWidthNotifier.value =
                        _sidebarWidth = (_sidebarWidth + dx).clamp(
                          _minSidebarWidth,
                          _maxSidebarWidth,
                        ),
                  )
                : null,
            indexOpen: _tabIndex == 0 ? _sidebarOpen : _indexElsewhere,
            onToggleIndex: wide
                ? () => setState(() {
                    if (_tabIndex == 0) {
                      _sidebarOpen = !_sidebarOpen;
                    } else {
                      _indexElsewhere = !_indexElsewhere;
                    }
                  })
                : null,
            panels: [
              if (wide) ...[
                panel(
                  _RightSidebar.soundpad,
                  Icons.music_note_outlined,
                  l10n.tabSoundpad,
                ),
                panel(
                  _RightSidebar.pdf,
                  Icons.picture_as_pdf_outlined,
                  l10n.tabPdf,
                ),
              ],
            ],
            panelOpen: wide && _rightSidebar != _RightSidebar.none,
            panel: wide
                ? _resizable(
                    palette,
                    _rightSidebarWidthNotifier,
                    switch (_rightSidebar) {
                      _RightSidebar.pdf => PdfSidebar(
                        openPaths: _pdfOpenPaths,
                        activeIndex: _pdfActiveIndex,
                        palette: palette,
                        worldId: ref.read(activeCampaignProvider) ?? '',
                        onTabSelect: (i) => setState(() => _pdfActiveIndex = i),
                        onTabClose: _closePdfTab,
                        onOpenFile: _openPdfTab,
                      ),
                      _RightSidebar.soundpad => SoundpadPlayerSidebar(
                        palette: palette,
                      ),
                      _RightSidebar.none => const SizedBox.shrink(),
                    },
                    handleFirst: true,
                    onDrag: (dx) => _rightSidebarWidthNotifier.value =
                        _rightSidebarWidth = (_rightSidebarWidth - dx).clamp(
                          _minRightSidebarWidth,
                          _maxRightSidebarWidth,
                        ),
                  )
                : null,
          ),
        );
      },
    );
  }

  Widget _resizable(
    DmToolColors palette,
    ValueNotifier<double> width,
    Widget child, {
    required ValueChanged<double> onDrag,
    bool handleFirst = false,
  }) {
    final handle = _DragHandle(
      palette: palette,
      line: false,
      onDragUpdate: onDrag,
      onDragEnd: () {},
    );
    return ValueListenableBuilder<double>(
      valueListenable: width,
      builder: (_, w, child) => SizedBox(width: w, child: child),
      child: Row(
        children: [
          if (handleFirst) handle,
          Expanded(child: child),
          if (!handleFirst) handle,
        ],
      ),
    );
  }

  Widget _buildDesktopBody({
    required DmToolColors palette,
    required dynamic schema,
    required Widget tabStack,
    required List<String> tabLabels,
    required L10n l10n,
  }) {
    return Stack(
          children: [
            Row(
              children: [
                  // Left sidebar — collapsible + resizable
                  if (_sidebarOpen)
                    ValueListenableBuilder<double>(
                      valueListenable: _sidebarWidthNotifier,
                      builder: (_, width, child) =>
                          SizedBox(width: width, child: child),
                      child: Row(
                        children: [
                          Expanded(
                            child: EntitySidebar(
                              schema: schema,
                              onEntitySelected: (id) {
                                setState(() {
                                  _selectedEntityId = id;
                                  _tabIndex = 0;
                                });
                              },
                            ),
                          ),
                          _DragHandle(
                            palette: palette,
                            onDragUpdate: (dx) {
                              _sidebarWidth = (_sidebarWidth + dx)
                                  .clamp(_minSidebarWidth, _maxSidebarWidth);
                              _sidebarWidthNotifier.value = _sidebarWidth;
                            },
                            onDragEnd: () {},
                          ),
                        ],
                      ),
                    ),
                  // Center: tab bar + tab content
                  Expanded(
                    child: RepaintBoundary(
                      child: Column(
                        children: [
                          SizedBox(
                            height: _tabBarHeight,
                            child: Container(
                              color: palette.tabBg,
                              child: Row(
                              children: [
                                Expanded(
                                  child: SingleChildScrollView(
                                    scrollDirection: Axis.horizontal,
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        // Sidebar toggle
                                        IconButton(
                                          icon: Icon(
                                            _sidebarOpen
                                                ? Icons.view_sidebar
                                                : Icons.view_sidebar_outlined,
                                            size: 18,
                                          ),
                                          tooltip: _sidebarOpen
                                              ? l10n.mainCloseSidebar
                                              : l10n.mainOpenSidebar,
                                          onPressed: () => setState(() {
                                            _sidebarOpen = !_sidebarOpen;
                                            if (_sidebarOpen) {
                                              _sidebarWidthNotifier.value =
                                                  _sidebarWidth;
                                            }
                                          }),
                                          color: palette.tabText,
                                          iconSize: 18,
                                          constraints: const BoxConstraints(
                                              minWidth: 36, minHeight: 36),
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 8),
                                        ),
                                        ...List.generate(tabLabels.length,
                                            (i) {
                                          final isActive = i == _tabIndex;
                                          return InkWell(
                                            onTap: () => setState(
                                                () => _tabIndex = i),
                                            child: Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                      vertical: 10,
                                                      horizontal: 16),
                                              decoration: BoxDecoration(
                                                color: isActive
                                                    ? palette.tabActiveBg
                                                    : palette.tabBg,
                                              ),
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Icon(
                                                    _tabIcons[i],
                                                    size: 18,
                                                    color: isActive
                                                        ? palette.tabActiveText
                                                        : palette.tabText,
                                                  ),
                                                  const SizedBox(width: 6),
                                                  Text(
                                                    tabLabels[i],
                                                    style: TextStyle(
                                                      color: isActive
                                                          ? palette
                                                              .tabActiveText
                                                          : palette.tabText,
                                                      fontWeight:
                                                          FontWeight.w500,
                                                      fontSize: 13,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          );
                                        }),
                                      ],
                                    ),
                                  ),
                                ),
                                // PDF toggle
                                IconButton(
                                  icon: Icon(
                                    _rightSidebar == _RightSidebar.pdf
                                        ? Icons.chrome_reader_mode
                                        : Icons.chrome_reader_mode_outlined,
                                    size: 18,
                                  ),
                                  tooltip: _rightSidebar == _RightSidebar.pdf
                                      ? l10n.mainClosePdf
                                      : l10n.mainOpenPdf,
                                  color: _rightSidebar == _RightSidebar.pdf
                                      ? palette.tabIndicator
                                      : palette.tabText,
                                  onPressed: () => setState(() =>
                                      _rightSidebar =
                                          _rightSidebar == _RightSidebar.pdf
                                              ? _RightSidebar.none
                                              : _RightSidebar.pdf),
                                  iconSize: 18,
                                  constraints: const BoxConstraints(
                                      minWidth: 36, minHeight: 36),
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8),
                                ),
                                // Soundpad toggle
                                IconButton(
                                  icon: Icon(
                                    _rightSidebar == _RightSidebar.soundpad
                                        ? Icons.music_note
                                        : Icons.music_note_outlined,
                                    size: 18,
                                  ),
                                  tooltip:
                                      _rightSidebar == _RightSidebar.soundpad
                                          ? l10n.mainCloseSoundpad
                                          : l10n.mainOpenSoundpad,
                                  color:
                                      _rightSidebar == _RightSidebar.soundpad
                                          ? palette.tabIndicator
                                          : palette.tabText,
                                  onPressed: () => setState(() =>
                                      _rightSidebar = _rightSidebar ==
                                              _RightSidebar.soundpad
                                          ? _RightSidebar.none
                                          : _RightSidebar.soundpad),
                                  iconSize: 18,
                                  constraints: const BoxConstraints(
                                      minWidth: 36, minHeight: 36),
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8),
                                ),
                              ],
                            ),
                            ),
                          ),
                          Expanded(child: RepaintBoundary(child: tabStack)),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              // Right sidebar — overlay (PDF / Soundpad)
              if (_rightSidebar != _RightSidebar.none)
                ValueListenableBuilder<double>(
                  valueListenable: _rightSidebarWidthNotifier,
                  builder: (_, width, child) => Positioned(
                    top: _tabBarHeight,
                    bottom: 0,
                    right: 0,
                    width: width,
                    child: child!,
                  ),
                  child: Row(
                    children: [
                      _DragHandle(
                        palette: palette,
                        dividerOnRight: true,
                        onDragUpdate: (dx) {
                          final totalW = MediaQuery.sizeOf(context).width;
                          final leftW = _sidebarOpen
                              ? _sidebarWidthNotifier.value
                              : 0.0;
                          final dynamicMax = (totalW - leftW - _minCenterWidth)
                              .clamp(0.0, _maxRightSidebarWidth);
                          _rightSidebarWidth = (_rightSidebarWidth - dx)
                              .clamp(_minRightSidebarWidth, dynamicMax);
                          _rightSidebarWidthNotifier.value =
                              _rightSidebarWidth;
                        },
                        onDragEnd: () {},
                      ),
                      Expanded(
                        child: Container(
                          decoration: BoxDecoration(
                            color: palette.canvasBg,
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.3),
                                blurRadius: 8,
                                offset: const Offset(-2, 0),
                              ),
                            ],
                          ),
                          child: switch (_rightSidebar) {
                            _RightSidebar.pdf => PdfSidebar(
                                openPaths: _pdfOpenPaths,
                                activeIndex: _pdfActiveIndex,
                                palette: palette,
                                worldId:
                                    ref.read(activeCampaignProvider) ?? '',
                                onTabSelect: (i) =>
                                    setState(() => _pdfActiveIndex = i),
                                onTabClose: _closePdfTab,
                                onOpenFile: _openPdfTab,
                              ),
                            _RightSidebar.soundpad =>
                              SoundpadPlayerSidebar(palette: palette),
                            _RightSidebar.none => const SizedBox.shrink(),
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              // Dice — bottom right of the content, left of an open right sidebar.
              ValueListenableBuilder<double>(
                valueListenable: _rightSidebarWidthNotifier,
                builder: (_, width, child) => Positioned(
                  right: (_rightSidebar == _RightSidebar.none ? 0 : width) + kFabMargin,
                  bottom: kFabMargin,
                  child: child!,
                ),
                child: const DiceFab(),
              ),
            ],
          );
  }

  void _showMobileSoundpad(DmToolColors palette) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
            top: Radius.circular(palette.cardBorderRadius)),
      ),
      builder: (_) => FractionallySizedBox(
        heightFactor: 0.6,
        child: SoundpadPlayerSidebar(palette: palette),
      ),
    );
  }

  void _showMobileSidebar() {
    final schema = ref.read(worldSchemaProvider);
    final palette = Theme.of(context).extension<DmToolColors>()!;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(palette.cardBorderRadius)),
      ),
      builder: (ctx) => DraggableScrollableSheet(
        initialChildSize: 0.6,
        maxChildSize: 0.9,
        minChildSize: 0.3,
        expand: false,
        builder: (_, scrollController) => EntitySidebar(
          schema: schema,
          onEntitySelected: (id) {
            Navigator.pop(ctx);
            setState(() {
              _selectedEntityId = id;
              _tabIndex = 0;
            });
          },
        ),
      ),
    );
  }

  void _showLandscapeNavSheet(List<String> tabLabels, DmToolColors palette) {
    showModalBottomSheet(
      context: context,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(palette.cardBorderRadius)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Wrap(
            alignment: WrapAlignment.center,
            children: List.generate(tabLabels.length, (i) {
              final isActive = i == _tabIndex;
              return InkWell(
                onTap: () {
                  Navigator.pop(ctx);
                  setState(() => _tabIndex = i);
                },
                child: SizedBox(
                  width: 90,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(_tabIcons[i],
                            size: 24,
                            color: isActive
                                ? palette.tabIndicator
                                : palette.tabText),
                        const SizedBox(height: 4),
                        Text(tabLabels[i],
                            style: TextStyle(
                              fontSize: 11,
                              color: isActive
                                  ? palette.tabIndicator
                                  : palette.tabText,
                              fontWeight: isActive
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                            ),
                            overflow: TextOverflow.ellipsis),
                      ],
                    ),
                  ),
                ),
              );
            }),
          ),
        ),
      ),
    );
  }

  /// Tab açar. Kaynak dünyanın PDF kütüphanesi dışındaysa önce oraya
  /// kopyalanır (bkz. MainScreen._openPdfTab). Oyuncu paylaşım yapmaz —
  /// kopya yalnızca kendi kütüphanesinde durur.
  Future<void> _openPdfTab(String sourcePath) async {
    final worldId = ref.read(activeCampaignProvider);
    final path = worldId == null
        ? sourcePath
        : (await ref
                .read(pdfLibraryServiceProvider)
                .import(worldId, sourcePath) ??
            sourcePath);
    if (!mounted) return;

    final existing = _pdfOpenPaths.indexOf(path);
    if (existing != -1) {
      setState(() {
        _pdfActiveIndex = existing;
        _rightSidebar = _RightSidebar.pdf;
      });
      return;
    }
    if (_pdfOpenPaths.length >= _maxPdfTabs) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(L10n.of(context)!.pdfLibraryMaxTabs(_maxPdfTabs)),
        ),
      );
      return;
    }
    setState(() {
      _pdfOpenPaths = [..._pdfOpenPaths, path]
          .where((p) => File(p).existsSync() || p == path)
          .toList();
      _pdfActiveIndex = _pdfOpenPaths.length - 1;
      _rightSidebar = _RightSidebar.pdf;
    });
  }

  void _closePdfTab(int index) {
    if (index < 0 || index >= _pdfOpenPaths.length) return;
    setState(() {
      _pdfOpenPaths = [..._pdfOpenPaths]..removeAt(index);
      if (_pdfOpenPaths.isEmpty) {
        _pdfActiveIndex = -1;
      } else if (_pdfActiveIndex >= _pdfOpenPaths.length) {
        _pdfActiveIndex = _pdfOpenPaths.length - 1;
      } else if (_pdfActiveIndex > index) {
        _pdfActiveIndex--;
      }
    });
  }

  bool _handleGlobalKey(KeyEvent event) {
    if (event is! KeyDownEvent) return false;
    final ctrl = HardwareKeyboard.instance.isControlPressed;
    if (!ctrl) return false;

    if (event.logicalKey == LogicalKeyboardKey.keyE) {
      ref.read(editModeProvider.notifier).update((s) => !s);
      return true;
    }
    if (event.logicalKey == LogicalKeyboardKey.keyP) {
      setState(() => _rightSidebar = _rightSidebar == _RightSidebar.pdf
          ? _RightSidebar.none
          : _RightSidebar.pdf);
      return true;
    }
    if (event.logicalKey == LogicalKeyboardKey.keyM) {
      setState(() => _rightSidebar = _rightSidebar == _RightSidebar.soundpad
          ? _RightSidebar.none
          : _RightSidebar.soundpad);
      return true;
    }

    final focus = FocusManager.instance.primaryFocus;
    final isTextEditing =
        focus?.context?.findAncestorStateOfType<EditableTextState>() != null;
    if (isTextEditing) return false;

    final shift = HardwareKeyboard.instance.isShiftPressed;
    final dispatcher = ref.read(undoRedoDispatcherProvider);
    final undoIdx = _undoTabIndex(_tabIndex);
    if (undoIdx < 0) return false;
    if (event.logicalKey == LogicalKeyboardKey.keyZ) {
      shift ? dispatcher.redo(undoIdx) : dispatcher.undo(undoIdx);
      return true;
    } else if (event.logicalKey == LogicalKeyboardKey.keyY) {
      dispatcher.redo(undoIdx);
      return true;
    }
    return false;
  }
}

enum _RightSidebar { none, pdf, soundpad }

class _UndoRedoButtons extends ConsumerWidget {
  /// Maps to UndoRedoDispatcher's internal tab indices.
  /// -1 disables both buttons (active tab has no undo target).
  final int undoTabIndex;

  /// Yer dar: yalnız yapılabilecek bir şey varken görünür.
  final bool onlyUsable;
  const _UndoRedoButtons({required this.undoTabIndex, this.onlyUsable = false});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = Theme.of(context).extension<DmToolColors>()!;
    final l10n = L10n.of(context)!;
    if (undoTabIndex < 0) {
      if (onlyUsable) return const SizedBox.shrink();
      // Render disabled placeholders for layout stability.
      return _disabledRow(palette, l10n);
    }
    final dispatcher = ref.read(undoRedoDispatcherProvider);
    final (canUndoVN, canRedoVN) = dispatcher.activeNotifiers(undoTabIndex);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ValueListenableBuilder<bool>(
          valueListenable: canUndoVN,
          builder: (_, canUndo, _) => onlyUsable && !canUndo
              ? const SizedBox.shrink()
              : IconButton(
            icon: const Icon(Icons.undo, size: 18),
            tooltip: l10n.mainUndoTooltip,
            onPressed: canUndo ? () => dispatcher.undo(undoTabIndex) : null,
            color: palette.tabActiveText,
            disabledColor: palette.tabText.withValues(alpha: 0.3),
            iconSize: 18,
            constraints:
                const BoxConstraints(minWidth: 32, minHeight: 32),
            padding: const EdgeInsets.all(4),
          ),
        ),
        ValueListenableBuilder<bool>(
          valueListenable: canRedoVN,
          builder: (_, canRedo, _) => onlyUsable && !canRedo
              ? const SizedBox.shrink()
              : IconButton(
            icon: const Icon(Icons.redo, size: 18),
            tooltip: l10n.mainRedoTooltip,
            onPressed: canRedo ? () => dispatcher.redo(undoTabIndex) : null,
            color: palette.tabActiveText,
            disabledColor: palette.tabText.withValues(alpha: 0.3),
            iconSize: 18,
            constraints:
                const BoxConstraints(minWidth: 32, minHeight: 32),
            padding: const EdgeInsets.all(4),
          ),
        ),
      ],
    );
  }

  Widget _disabledRow(DmToolColors palette, L10n l10n) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            icon: const Icon(Icons.undo, size: 18),
            tooltip: l10n.mainUndoShort,
            onPressed: null,
            disabledColor: palette.tabText.withValues(alpha: 0.3),
            iconSize: 18,
            constraints:
                const BoxConstraints(minWidth: 32, minHeight: 32),
            padding: const EdgeInsets.all(4),
          ),
          IconButton(
            icon: const Icon(Icons.redo, size: 18),
            tooltip: l10n.mainRedoShort,
            onPressed: null,
            disabledColor: palette.tabText.withValues(alpha: 0.3),
            iconSize: 18,
            constraints:
                const BoxConstraints(minWidth: 32, minHeight: 32),
            padding: const EdgeInsets.all(4),
          ),
        ],
      );
}

class _DragHandle extends StatelessWidget {
  final DmToolColors palette;
  final void Function(double dx) onDragUpdate;
  final VoidCallback onDragEnd;

  final bool dividerOnRight;
  final bool line;

  const _DragHandle({
    this.line = true,
    required this.palette,
    required this.onDragUpdate,
    required this.onDragEnd,
    this.dividerOnRight = false,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onHorizontalDragUpdate: (details) => onDragUpdate(details.delta.dx),
      onHorizontalDragEnd: (_) => onDragEnd(),
      child: MouseRegion(
        cursor: SystemMouseCursors.resizeColumn,
        child: Container(
          width: 6,
          color: Colors.transparent,
          alignment: dividerOnRight ? Alignment.centerRight : Alignment.centerLeft,
          child: Container(
            width: 1,
            height: double.infinity,
            color: line ? palette.sidebarDivider : Colors.transparent,
          ),
        ),
      ),
    );
  }
}

class _PlayerBottomTabBar extends StatelessWidget {
  final List<IconData> tabIcons;
  final List<String> tabLabels;
  final int selectedIndex;
  final ValueChanged<int> onSelect;
  final DmToolColors palette;

  const _PlayerBottomTabBar({
    required this.tabIcons,
    required this.tabLabels,
    required this.selectedIndex,
    required this.onSelect,
    required this.palette,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: palette.tabBg,
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 64,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final tabs = [
                for (var i = 0; i < tabLabels.length; i++)
                  _TabItem(
                    icon: tabIcons[i],
                    label: tabLabels[i],
                    active: i == selectedIndex,
                    onTap: () => onSelect(i),
                    palette: palette,
                  ),
              ];
              const tabWidth = 80.0;
              if (constraints.maxWidth >= tabLabels.length * tabWidth) {
                return Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: tabs,
                );
              }
              return SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: tabs,
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _TabItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;
  final DmToolColors palette;

  const _TabItem({
    required this.icon,
    required this.label,
    required this.active,
    required this.onTap,
    required this.palette,
  });

  @override
  Widget build(BuildContext context) {
    final color = active ? palette.tabIndicator : palette.tabText;
    return InkWell(
      onTap: onTap,
      child: Container(
        width: 80,
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 24, color: color),
            const SizedBox(height: 4),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                color: color,
                fontWeight: active ? FontWeight.w600 : FontWeight.w400,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
