import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../application/providers/account_gate.dart';
import '../../application/providers/campaign_provider.dart';
import '../../application/providers/cloud_push_provider.dart';
import '../../application/providers/entity_provider.dart';
import '../../application/providers/event_bus_provider.dart';
import '../../application/providers/global_loading_provider.dart';
import '../../application/providers/package_provider.dart';
import '../../application/providers/pinned_entity_provider.dart';
import '../../application/providers/shared_entity_provider.dart';
import '../../application/providers/role_provider.dart';
import '../../application/providers/save_state_provider.dart';
import '../../application/providers/ui_state_provider.dart';
import '../../application/providers/undo_redo_provider.dart';
import '../../application/providers/visible_entity_provider.dart';
import '../../application/providers/world_packages_provider.dart';
import '../../domain/entities/online/world_role.dart';
import '../../application/services/pending_write_buffer.dart';
import '../../application/services/srd_core_package_bootstrap.dart';
import '../../domain/entities/schema/world_schema.dart';
import '../../domain/repositories/campaign_repository.dart';
import '../../core/utils/screen_type.dart';
import '../dialogs/link_package_dialog.dart';
import '../dialogs/rule_config_dialog.dart';
import '../dialogs/template_update_dialog.dart';
import '../../domain/services/free_template.dart' show isFreeTemplate;
import 'hub/packages_tab.dart';
import 'hub/settings_tab.dart';
import '../l10n/app_localizations.dart';
import '../theme/dm_tool_colors.dart';
import '../widgets/save_sync_indicator.dart';
import '../widgets/entity_sidebar.dart';
import '../widgets/styled/kit.dart';
import '../widgets/styled/nav.dart';
import '../widgets/styled/world_frame.dart';
import 'database/database_screen.dart';

/// Paket düzenleme ekranı — sadeleştirilmiş MainScreen.
/// Yalnızca Database tab + entity sidebar.
/// ProviderScope override ile mevcut widget'ları paket verisine bağlar.
class PackageScreen extends ConsumerStatefulWidget {
  const PackageScreen({super.key});

  @override
  ConsumerState<PackageScreen> createState() => _PackageScreenState();
}

class _PackageScreenState extends ConsumerState<PackageScreen> {
  @override
  Widget build(BuildContext context) {
    final packageName = ref.watch(activePackageProvider) ?? '';
    // Rebuild when the package data is replaced in place (e.g. Rule Settings
    // saving through applyTemplateUpdate), so the worldSchemaProvider
    // override below is re-parsed from the freshly persisted world_schema
    // instead of staying stale until the screen remounts.
    ref.watch(campaignRevisionProvider);
    // Faz 4b — paket açıkken push pompası hayatta kalsın; yazma tamponunun
    // tick'ini dinleyen tek şey o.
    ref.watch(cloudPushPumpProvider);
    final packageNotifier = ref.read(activePackageProvider.notifier);
    final data = packageNotifier.data;

    if (data == null) {
      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) context.go('/hub');
        },
        child: Scaffold(
          appBar: AppBar(
            leading: IconButton(
              icon: const Icon(Icons.arrow_back),
              onPressed: () => context.go('/hub'),
            ),
            title: Text(L10n.of(context)!.itemTypePackage),
          ),
          body: Center(child: Text(L10n.of(context)!.packageNoneLoaded)),
        ),
      );
    }

    // Schema'yı paket verisinden oku
    WorldSchema? schema;
    if (data.containsKey('world_schema')) {
      try {
        schema = WorldSchema.fromJson(
          Map<String, dynamic>.from(data['world_schema'] as Map),
        );
      } catch (_) {}
    }

    if (schema == null) {
      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) context.go('/hub');
        },
        child: Scaffold(
          appBar: AppBar(
            leading: IconButton(
              icon: const Icon(Icons.arrow_back),
              onPressed: () => context.go('/hub'),
            ),
            title: Text(packageName),
          ),
          body: Center(child: Text(L10n.of(context)!.packageNoTemplate)),
        ),
      );
    }

    // ProviderScope override: mevcut widget'ları paket verisine bağla.
    // activeCampaignProvider override → EntityNotifier paket data'yı yazar.
    // worldSchemaProvider override → doğru schema'yı döner.
    // saveStateProvider override → paketi kaydeder.
    // Riverpod scoped override: bir provider override edildiğinde,
    // ona bağımlı tüm provider'lar da override edilmeli.
    // Zincir: activeCampaignProvider → saveStateProvider → entityProvider → undoRedoDispatcherProvider
    return ProviderScope(
      overrides: [
        activeCampaignProvider.overrideWith(
          (ref) {
            final repo = _PackageAsCampaignRepo(packageNotifier);
            final notifier = ActiveCampaignNotifier(repo, ref);
            notifier.preload(packageName, data);
            return notifier;
          },
        ),
        worldSchemaProvider.overrideWithValue(schema),
        insidePackageProvider.overrideWithValue(true),
        saveStateProvider.overrideWith(
          (ref) => SaveStateNotifier(ref),
        ),
        entityProvider.overrideWith(
          (ref) {
            final campaignNotifier =
                ref.read(activeCampaignProvider.notifier);
            return EntityNotifier(
              campaignNotifier,
              ref,
              () => ref.read(saveStateProvider.notifier).markDirty(),
              ref.read(eventBusProvider),
              ref.read(pendingWriteBufferProvider),
              // Overlay the built-in SRD pack plus every linked package as
              // read-only reference rows, so empty category lists (conditions,
              // damage types, ...) and linked content render in every package.
              // The SRD package itself already owns the SRD rows.
              referenceOverlayFor:
                  isBuiltinPackageName(packageName) ? null : packageName,
            );
          },
        ),
        undoRedoDispatcherProvider.overrideWith(
          (ref) => UndoRedoDispatcher(ref),
        ),
        // Zincirin son halkası: entity_card'ın pin butonu bunu watch eder ve
        // build()'i activeCampaignProvider'ı okur.
        pinnedEntityIdsProvider.overrideWith(PinnedEntityNotifier.new),
        sharedEntityIdsProvider.overrideWith(SharedEntityNotifier.new),
      ],
      child: _PackageScreenContent(
        packageName: packageName,
        schema: schema,
      ),
    );
  }
}

/// ActivePackageNotifier'ın verisini CampaignRepository arayüzüne saran adapter.
/// EntityNotifier, bu adapter üzerinden entity'leri okur/yazar.
class _PackageAsCampaignRepo implements CampaignRepository {
  final ActivePackageNotifier _packageNotifier;

  _PackageAsCampaignRepo(this._packageNotifier);

  @override
  Future<List<({String id, String name})>> listWorlds() async => const [];

  @override
  Future<Map<String, dynamic>> load(String name) async =>
      _packageNotifier.data ?? {};

  @override
  Future<Map<String, dynamic>> loadMetadata(String name) async {
    final meta = _packageNotifier.data?['metadata'];
    return meta is Map ? Map<String, dynamic>.from(meta) : <String, dynamic>{};
  }

  @override
  Future<Map<String, dynamic>?> loadSchema(String name) async {
    final schema = _packageNotifier.data?['world_schema'];
    return schema is Map ? Map<String, dynamic>.from(schema) : null;
  }

  @override
  Future<List<Map<String, String>>> installedPackages(String name) async =>
      const [];

  @override
  Future<void> save(String name, Map<String, dynamic> data) =>
      _packageNotifier.save();

  @override
  Future<void> saveEntity(
    String name,
    String entityId,
    Map<String, dynamic> row,
  ) =>
      _packageNotifier.saveEntity(entityId, row);

  @override
  Future<void> deleteEntity(String name, String entityId) =>
      _packageNotifier.deleteEntity(entityId);

  // F5: settings live in `package_state.state_json` (not entities). Delegate
  // to `saveStatePatch` so a metadata edit only touches that one row.
  @override
  Future<void> saveSettingsPatch(
    String name,
    Map<String, dynamic> patch, {
    bool touchWorld = true,
  }) =>
      // Paketin `worlds` satırı yok — `touchWorld` burada anlamsız.
      _packageNotifier.saveStatePatch(patch);

  @override
  Future<void> saveMapData(String name, Map<String, dynamic> mapData) async {}

  @override
  Future<void> saveSessions(
    String name,
    List<Map<String, dynamic>> sessions,
  ) async {}

  @override
  Future<void> saveSession(String name, Map<String, dynamic> session) async {}

  @override
  Future<void> deleteSession(String name, String sessionId) async {}

  @override
  Future<void> delete(String name) async {}

  @override
  Future<void> purge(String name) async {}

  @override
  Future<String> create(String name,
          {WorldSchema? template, bool includeSrd = true}) async =>
      name;

  @override
  Future<bool> restoreFromTrash(String trashId) async => false;

  @override
  Future<void> permanentlyDelete(String trashId) async {}

  @override
  Future<String> copy({
    required String sourceId,
    required String destinationName,
  }) async =>
      destinationName;

  @override
  Future<({Map<String, dynamic> data, Map<String, String> ids})> claimIds(
    String worldId,
    Map<String, dynamic> data,
  ) async =>
      (data: data, ids: const <String, String>{});

  @override
  Future<void> renameWorld(String worldId, String newName) async {}
}

/// Paket düzenleme ekranının asıl içeriği — ProviderScope içinde çalışır.
class _PackageScreenContent extends ConsumerStatefulWidget {
  final String packageName;
  final WorldSchema schema;

  const _PackageScreenContent({
    required this.packageName,
    required this.schema,
  });

  @override
  ConsumerState<_PackageScreenContent> createState() =>
      _PackageScreenContentState();
}

class _PackageScreenContentState
    extends ConsumerState<_PackageScreenContent> {
  bool _editMode = false;

  /// Kitap ve Vitrin: açık kart sayısı ve (geniş ekranda) kart listesi.
  final _databaseKey = GlobalKey<DatabaseScreenState>();
  final _cardDepth = ValueNotifier(0);
  bool _indexOpen = true;
  String? _selected;
  int _selectionSeq = 0;

  /// Every selection counts, the same card again too (DatabaseScreen).
  String? get _selectedEntityId => _selected;
  set _selectedEntityId(String? id) {
    _selected = id;
    _selectionSeq++;
  }

  // Sidebar state
  double _sidebarWidth = 280;
  static const double _minSidebarWidth = 200;
  static const double _maxSidebarWidth = 450;
  late final ValueNotifier<double> _sidebarWidthNotifier;

  @override
  void initState() {
    super.initState();
    _sidebarWidthNotifier = ValueNotifier(_sidebarWidth);
    HardwareKeyboard.instance.addHandler(_handleGlobalKey);
    // Free template update check (ROADMAP Faz 5), same as a world's.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) offerTemplateUpdate(context, ref);
    });
  }

  @override
  void dispose() {
    _cardDepth.dispose();
    _sidebarWidthNotifier.dispose();
    HardwareKeyboard.instance.removeHandler(_handleGlobalKey);
    super.dispose();
  }

  /// Pending row-level edit'leri flush + (online ise) outbox forceTick.
  /// "Saving..." overlay sırasında bekletilir. Sonra liste invalidate + /hub.
  Future<void> _exitToHub() async {
    await withLoading(
      ref.read(globalLoadingProvider.notifier),
      'exit-package',
      L10n.of(context)!.savingEllipsis,
      () async {
        await ref.read(pendingWriteBufferProvider).flush();
      },
    );
    ref.invalidate(packageListProvider);
    if (mounted) context.go('/hub');
  }

  bool _handleGlobalKey(KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) return false;
    final ctrl = HardwareKeyboard.instance.isControlPressed ||
        HardwareKeyboard.instance.isMetaPressed;
    final shift = HardwareKeyboard.instance.isShiftPressed;

    // Text field'da ise pass
    if (FocusManager.instance.primaryFocus?.context?.widget is EditableText) {
      return false;
    }

    if (ctrl && !shift && event.logicalKey == LogicalKeyboardKey.keyZ) {
      ref.read(undoRedoDispatcherProvider).undo(0);
      return true;
    }
    if (ctrl &&
        shift &&
        (event.logicalKey == LogicalKeyboardKey.keyZ ||
            event.logicalKey == LogicalKeyboardKey.keyY)) {
      ref.read(undoRedoDispatcherProvider).redo(0);
      return true;
    }
    if (ctrl && event.logicalKey == LogicalKeyboardKey.keyY) {
      ref.read(undoRedoDispatcherProvider).redo(0);
      return true;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    // Audit **U3** — a ref tapped on a card inside a package has to open its
    // target here too. `main_screen` already listened to this provider; the
    // package screen did not, so every link in it was a dead tap. Same
    // provider, no second copy of the selection state — the panel hint is
    // `main_screen`'s two-panel concern and is simply cleared here.
    ref.listen<String?>(entityNavigationProvider, (_, entityId) {
      if (entityId == null) return;
      setState(() => _selectedEntityId = entityId);
      ref.read(entityNavigationProvider.notifier).state = null;
      ref.read(entityNavigationTargetPanelProvider.notifier).state = null;
    });

    final palette = Theme.of(context).extension<DmToolColors>()!;
    final dispatcher = ref.read(undoRedoDispatcherProvider);
    final (canUndoVN, canRedoVN) = dispatcher.activeNotifiers(0);
    if (palette.isStyled) return _styledShell(palette, canUndoVN, canRedoVN);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _exitToHub();
      },
      child: Scaffold(
      appBar: AppBar(
        titleSpacing: 8,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: _exitToHub,
        ),
        // Narrow windows leave the title a few pixels next to the actions:
        // the icon goes first, the name fades.
        title: LayoutBuilder(
          builder: (context, box) => Row(
          children: [
            if (box.maxWidth > 60) ...[
              Icon(Icons.inventory_2, size: 20, color: palette.tabIndicator),
              const SizedBox(width: 8),
            ],
            Expanded(
              child: Text(
                widget.packageName,
                style:
                    const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                softWrap: false,
                overflow: TextOverflow.fade,
              ),
            ),
          ],
          ),
        ),
        actions: [
          // Undo / Redo
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              ValueListenableBuilder<bool>(
                valueListenable: canUndoVN,
                builder: (_, canUndo, _) => IconButton(
                  icon: const Icon(Icons.undo, size: 18),
                  tooltip: L10n.of(context)!.mainUndoTooltip,
                  onPressed: canUndo ? () => dispatcher.undo(0) : null,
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
                builder: (_, canRedo, _) => IconButton(
                  icon: const Icon(Icons.redo, size: 18),
                  tooltip: L10n.of(context)!.mainRedoTooltip,
                  onPressed: canRedo ? () => dispatcher.redo(0) : null,
                  color: palette.tabActiveText,
                  disabledColor: palette.tabText.withValues(alpha: 0.3),
                  iconSize: 18,
                  constraints:
                      const BoxConstraints(minWidth: 32, minHeight: 32),
                  padding: const EdgeInsets.all(4),
                ),
              ),
            ],
          ),
          const SizedBox(width: 4),
          // Save indicator — same dialog as worlds, package-scoped.
          const SaveSyncIndicator(isPackage: true),
          const SizedBox(width: 4),
          // PR-SYNC-5: DM-only — share this package into the active world.
          if (ref.watch(hasAccountProvider) &&
              !isBuiltinPackageName(widget.packageName))
            _ShareToWorldButton(packageName: widget.packageName),
          // Linked Packages — borrow another package's content instead of
          // duplicating it. Edit mode only; the built-in pack is regenerated
          // from code every boot so it can never hold links.
          if (_editMode && !isBuiltinPackageName(widget.packageName))
            IconButton(
              icon: const Icon(Icons.link, size: 20),
              tooltip: L10n.of(context)!.packageLinksTooltip,
              onPressed: () =>
                  LinkPackageDialog.show(context, widget.packageName),
            ),
          // Rule Settings — template-level numeric rules. Edit mode only;
          // built-in packages are read-only so they never see the button.
          // A free template has no rules engine.
          if (_editMode &&
              !isBuiltinPackageName(widget.packageName) &&
              !isFreeTemplate(widget.schema))
            IconButton(
              icon: const Icon(Icons.tune, size: 20),
              tooltip: L10n.of(context)!.ruleSettingsTitle,
              onPressed: () => RuleConfigDialog.show(
                context,
                schema: widget.schema,
                onSave: (updated) => ref
                    .read(activePackageProvider.notifier)
                    .applyTemplateUpdate(updated),
              ),
            ),
          // Edit Mode toggle — disabled for built-in (read-only) packages.
          Builder(builder: (_) {
            final isBuiltin = isBuiltinPackageName(widget.packageName);
            return IconButton(
              icon: Icon(
                isBuiltin
                    ? Icons.visibility_off_outlined
                    : (_editMode ? Icons.visibility : Icons.edit),
                color: _editMode && !isBuiltin
                    ? palette.tokenBorderActive
                    : null,
              ),
              tooltip: isBuiltin
                  ? L10n.of(context)!.packageBuiltinReadOnly
                  : (_editMode ? L10n.of(context)!.mainViewMode : L10n.of(context)!.mainEditMode),
              onPressed: isBuiltin
                  ? null
                  : () => setState(() => _editMode = !_editMode),
            );
          }),
          // Paket ayarları — hub kartındaki ayarlar penceresiyle aynı.
          IconButton(
            icon: const Icon(Icons.info_outline, size: 20),
            tooltip: L10n.of(context)!.tabSettings,
            onPressed: () =>
                showPackageSettingsDialog(context, ref, widget.packageName),
          ),
          // Uygulama ayarları — tema, zar teması, dil.
          IconButton(
            icon: const Icon(Icons.settings_outlined, size: 20),
            tooltip: L10n.of(context)!.appSettings,
            onPressed: () => SettingsTab.show(context),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: Builder(builder: (context) {
        final screen = getScreenType(context);
        final showSidebar = screen != ScreenType.phone;
        return Row(
          children: [
            // Sol sidebar — desktop/tablet only
            if (showSidebar)
              ValueListenableBuilder<double>(
                valueListenable: _sidebarWidthNotifier,
                builder: (_, width, child) =>
                    SizedBox(width: width, child: child),
                child: Row(
                  children: [
                    Expanded(
                      child: EntitySidebar(
                        pinning: false,
                        filterScope: 'pkg:${widget.packageName}',
                        schema: widget.schema,
                        onEntitySelected: (id) {
                          setState(() {
                            _selectedEntityId = id;
                          });
                        },
                      ),
                    ),
                    // Drag handle
                    GestureDetector(
                      onHorizontalDragUpdate: (details) {
                        _sidebarWidth = (_sidebarWidth + details.delta.dx)
                            .clamp(_minSidebarWidth, _maxSidebarWidth);
                        _sidebarWidthNotifier.value = _sidebarWidth;
                      },
                      child: MouseRegion(
                        cursor: SystemMouseCursors.resizeColumn,
                        child: Container(
                          width: 6,
                          color: Colors.transparent,
                          child: Center(
                            child: Container(
                              width: 1,
                              height: double.infinity,
                              color: palette.sidebarDivider,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            // Database screen
            Expanded(
              child: DatabaseScreen(
                editMode: _editMode,
                selectedEntityId: _selectedEntityId,
                selectionSeq: _selectionSeq,
                onEntitySelected: (id) =>
                    setState(() => _selectedEntityId = id),
              ),
            ),
          ],
        );
      }),
      // FAB for mobile entity sidebar
      floatingActionButton: Builder(builder: (context) {
        final screen = getScreenType(context);
        if (screen != ScreenType.phone) return const SizedBox.shrink();
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            FloatingActionButton.small(
              heroTag: 'package_screen_card_history_fab',
              shape: RoundedRectangleBorder(borderRadius: palette.cbr),
              onPressed: _showCardHistory,
              child: const Icon(Icons.history),
            ),
            const SizedBox(height: 10),
            FloatingActionButton.small(
              heroTag: 'package_screen_entity_sidebar_fab',
              shape: RoundedRectangleBorder(borderRadius: palette.cbr),
              onPressed: _showMobileSidebar,
              child: const Icon(Icons.list),
            ),
          ],
        );
      }),
    ),
    );
  }

  /// Kural Kitabı ve Vitrin: dünyadaki Kodeks'in aynısı, sekmesiz.
  Widget _styledShell(
    DmToolColors palette,
    ValueListenable<bool> canUndo,
    ValueListenable<bool> canRedo,
  ) {
    final l10n = L10n.of(context)!;
    final wide = styledWide(context);
    final name = widget.packageName;
    final builtin = isBuiltinPackageName(name);
    void openCard(String id) => setState(() => _selectedEntityId = id);

    Widget step(
      ValueListenable<bool> can,
      IconData icon,
      String tip,
      VoidCallback act,
    ) => ValueListenableBuilder<bool>(
      valueListenable: can,
      builder: (_, on, _) => !wide && !on
          ? const SizedBox.shrink()
          : IconButton(
              icon: Icon(icon, size: 20),
              tooltip: tip,
              onPressed: on ? act : null,
            ),
    );

    Widget sidebar({bool page = false}) => EntitySidebar(
      page: page,
      pinning: false,
      filterScope: 'pkg:$name',
      schema: widget.schema,
      onEntitySelected: openCard,
    );

    return ValueListenableBuilder<int>(
      valueListenable: _cardDepth,
      builder: (context, depth, _) {
        final onCard = !wide && depth > 0;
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
            title: name,
            backTooltip: onCard ? name : l10n.mainBackToHub,
            onBack: back,
            overArt: onCard,
            dice: false,
            entries: [NavEntry(Icons.storage, l10n.tabDatabase)],
            selected: 0,
            onSelect: (_) => _databaseKey.currentState?.closeAll(),
            tools: [
              step(
                canUndo,
                Icons.undo,
                l10n.mainUndoTooltip,
                () => ref.read(undoRedoDispatcherProvider).undo(0),
              ),
              step(
                canRedo,
                Icons.redo,
                l10n.mainRedoTooltip,
                () => ref.read(undoRedoDispatcherProvider).redo(0),
              ),
              const SaveSyncIndicator(isPackage: true),
              if (ref.watch(hasAccountProvider) && !builtin)
                _ShareToWorldButton(packageName: name),
              IconButton(
                icon: Icon(
                  builtin
                      ? Icons.edit_off_outlined
                      : _editMode
                      ? Icons.visibility_outlined
                      : Icons.edit_outlined,
                  color: _editMode && !builtin ? palette.accentInk : null,
                ),
                tooltip: builtin
                    ? l10n.packageBuiltinReadOnly
                    : _editMode
                    ? l10n.mainViewMode
                    : l10n.mainEditMode,
                onPressed: builtin
                    ? null
                    : () => setState(() => _editMode = !_editMode),
              ),
            ],
            more: () => [
              if (_editMode && !builtin)
                StyledAction(
                  Icons.link,
                  l10n.packageLinksTooltip,
                  () => LinkPackageDialog.show(context, name),
                ),
              if (_editMode && !builtin && !isFreeTemplate(widget.schema))
                StyledAction(
                  Icons.tune,
                  l10n.ruleSettingsTitle,
                  () => RuleConfigDialog.show(
                    context,
                    schema: widget.schema,
                    onSave: (updated) => ref
                        .read(activePackageProvider.notifier)
                        .applyTemplateUpdate(updated),
                  ),
                ),
              StyledAction(
                Icons.info_outline,
                l10n.packageSettings,
                () => showPackageSettingsDialog(context, ref, name),
              ),
              StyledAction(
                Icons.settings_outlined,
                l10n.appSettings,
                () => SettingsTab.show(context),
              ),
            ],
            body: DatabaseScreen(
              key: _databaseKey,
              home: wide ? null : sidebar(page: true),
              onDepthChanged: (n) => _cardDepth.value = n,
              editMode: _editMode,
              selectedEntityId: _selectedEntityId,
              selectionSeq: _selectionSeq,
              onEntitySelected: openCard,
            ),
            index: wide
                ? ValueListenableBuilder<double>(
                    valueListenable: _sidebarWidthNotifier,
                    builder: (_, width, child) =>
                        SizedBox(width: width, child: child),
                    child: Row(
                      children: [
                        Expanded(child: sidebar()),
                        GestureDetector(
                          onHorizontalDragUpdate: (d) =>
                              _sidebarWidthNotifier.value = _sidebarWidth =
                                  (_sidebarWidth + d.delta.dx).clamp(
                                    _minSidebarWidth,
                                    _maxSidebarWidth,
                                  ),
                          child: const MouseRegion(
                            cursor: SystemMouseCursors.resizeColumn,
                            child: SizedBox(width: 6, height: double.infinity),
                          ),
                        ),
                      ],
                    ),
                  )
                : null,
            indexOpen: _indexOpen,
            onToggleIndex: wide
                ? () => setState(() => _indexOpen = !_indexOpen)
                : null,
          ),
        );
      },
    );
  }

  /// Son 50 kartın listesi — MainScreen'deki geçmiş FAB'inin paket
  /// karşılığı. Satırlar sidebar ile aynı [EntityRowTile]. Sağlayıcılar
  /// sheet açılmadan okunuyor, o yüzden paket scope'una gerek yok.
  void _showCardHistory() {
    final palette = Theme.of(context).extension<DmToolColors>()!;
    final recent = ref.read(
      dbRecentEntitiesProvider(ref.read(activeCampaignProvider) ?? ''),
    );
    final entities = ref.read(visibleEntityProvider);
    final cats = {for (final c in widget.schema.categories) c.slug: c};
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: palette.cbr.topLeft),
      ),
      builder: (ctx) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(ctx).height * 0.7,
          ),
          child: ListView(
            shrinkWrap: true,
            children: [
              for (final id in recent)
                if (entities[id] != null)
                  Builder(builder: (_) {
                    final e = entities[id]!;
                    final cat = cats[e.categorySlug];
                    return EntityRowTile(
                      name: e.name,
                      source: e.source,
                      categoryLabel: cat?.name ?? e.categorySlug,
                      color: cat != null
                          ? parseHexColor(cat.color)
                          : palette.tabText,
                      onTap: () {
                        Navigator.pop(ctx);
                        setState(() => _selectedEntityId = id);
                      },
                    );
                  }),
            ],
          ),
        ),
      ),
    );
  }

  void _showMobileSidebar() {
    // Root Navigator overlay'de açılan modal, PackageScreen'in
    // ProviderScope override'ını miras almaz. EntitySidebar paket-scoped
    // entityProvider'a erişebilsin diye container'ı yakalayıp
    // UncontrolledProviderScope ile yeniden bağlıyoruz.
    final container = ProviderScope.containerOf(context);
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Theme.of(context).extension<DmToolColors>()!.cbr.topLeft,
        ),
      ),
      builder: (ctx) => UncontrolledProviderScope(
        container: container,
        child: DraggableScrollableSheet(
          initialChildSize: 0.6,
          maxChildSize: 0.9,
          minChildSize: 0.3,
          expand: false,
          builder: (_, scrollController) => EntitySidebar(
            pinning: false,
            filterScope: 'pkg:${widget.packageName}',
            schema: widget.schema,
            onEntitySelected: (id) {
              Navigator.pop(ctx);
              setState(() {
                _selectedEntityId = id;
              });
            },
          ),
        ),
      ),
    );
  }
}

/// PR-SYNC-5: AppBar action — DM of the active world shares the currently
/// open package into that world. Hidden when there's no active world or
/// the user isn't its DM. One-tap re-share refreshes the cloud state.
class _ShareToWorldButton extends ConsumerWidget {
  final String packageName;
  const _ShareToWorldButton({required this.packageName});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final worldId = ref.watch(activeCampaignProvider);
    if (worldId == null) return const SizedBox.shrink();
    final roleAsync = ref.watch(currentWorldRoleProvider);
    final role = roleAsync.valueOrNull;
    if (role != WorldRole.dm) return const SizedBox.shrink();
    final shared =
        ref.watch(worldPackagesProvider(worldId)).valueOrNull ?? const [];
    final existing =
        shared.where((r) => r.packageName == packageName).firstOrNull;
    return IconButton(
      tooltip: existing != null
          ? L10n.of(context)!.packageReshare
          : L10n.of(context)!.packageShareWithWorld,
      icon: Icon(
        existing != null ? Icons.cloud_sync : Icons.public,
        size: 18,
      ),
      onPressed: () async {
        try {
          await shareLocalPackageToWorld(
            ref: ref,
            worldId: worldId,
            packageName: packageName,
          );
          if (!context.mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(L10n.of(context)!.packageSharedWithWorld(packageName))),
          );
        } catch (e) {
          if (!context.mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(L10n.of(context)!.shareFailed('$e'))),
          );
        }
      },
    );
  }
}
