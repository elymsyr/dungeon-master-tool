import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../application/providers/campaign_provider.dart';
import '../../application/providers/cloud_push_provider.dart';
import '../../application/providers/global_loading_provider.dart';
import '../../application/providers/edit_mode_provider.dart';
import '../../application/providers/entity_provider.dart';
import '../../application/providers/package_provider.dart';
import '../../application/providers/projection_output_provider.dart';
import '../../application/providers/projection_provider.dart';
import '../../application/providers/turn_control_provider.dart';
import '../../domain/entities/projection/projection_output_mode.dart';
import '../dialogs/screencast_display_picker.dart';
import '../../application/providers/ui_state_provider.dart';
import '../../application/providers/soundpad_provider.dart';
import '../../application/providers/world_soundpad_provider.dart';
import '../../application/providers/undo_redo_provider.dart';
import '../../application/providers/role_provider.dart';
import '../../application/providers/world_mirror_provider.dart';
import '../../application/providers/world_sync_provider.dart';
import '../../application/services/pdf_library_service.dart';
import '../../application/services/pending_write_buffer.dart';
import '../../domain/entities/online/world_role.dart';
import '../../core/utils/screen_type.dart';
import '../dialogs/bug_report_dialog.dart';
import '../dialogs/import_package_dialog.dart';
import '../dialogs/rule_config_dialog.dart';
import '../dialogs/template_update_dialog.dart';
import '../../domain/services/free_template.dart' show isFreeTemplate;
import 'hub/settings_tab.dart';
import 'hub/worlds_tab.dart';
import '../l10n/app_localizations.dart';
import '../../application/providers/visible_entity_provider.dart';
import '../theme/dm_tool_colors.dart';
import '../widgets/style_nav.dart';
import '../widgets/battle_map/battle_map_controls.dart';
import '../widgets/app_icon_image.dart';
import '../widgets/help_icon_button.dart';
import '../widgets/world_open_splash.dart';
import '../widgets/characters_sidebar.dart';
import '../widgets/dice/dice_fab.dart';
import '../widgets/dice/dice_log.dart';
import '../widgets/entity_sidebar.dart';
import '../widgets/lazy_indexed_stack.dart';
import '../widgets/pdf_sidebar.dart';
import '../widgets/projection/projection_panel.dart';
import '../widgets/projection/projection_status_icon.dart';
import '../widgets/save_sync_indicator.dart';
import '../widgets/soundpad_sidebar.dart';
import '../widgets/styled/kit.dart';
import '../widgets/styled/nav.dart';
import '../widgets/styled/world_frame.dart';
import '../dialogs/help_wiki_dialog.dart';
import 'database/database_screen.dart';
import 'map/world_map_screen.dart';
import 'mind_map/mind_map_screen.dart';
import 'player/player_main_screen.dart';
import 'session/session_screen.dart';
import '../widgets/styled/reading_text.dart';

/// Ana ekran — Python ui/main_root.py karşılığı.
/// 4 tab (Database, Session, Mind Map, Map) + sidebar + toolbar.
/// Responsive: Desktop=sidebar+tabs, Tablet=rail+tabs, Mobile=bottomNav.
class MainScreen extends ConsumerStatefulWidget {
  const MainScreen({super.key});

  @override
  ConsumerState<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends ConsumerState<MainScreen>
    with WidgetsBindingObserver {
  int _tabIndex = 0;
  /// Seçili kart + hedef panel. `setState` yerine ValueNotifier: `LazyIndexedStack`
  /// altındaki sekmeler `prewarm` ile mount edildiği ve `IndexedStack` mount
  /// olan HER child'ı build ettiği için, bir kart seçimi için atılan setState
  /// yedi ağır alt ağacı birden yeniden inşa ediyordu. Artık yalnız
  /// `DatabaseScreen`'i saran ValueListenableBuilder tetikleniyor.
  final ValueNotifier<({String? id, String? panel, int seq})> _selectedEntity =
      ValueNotifier((id: null, panel: null, seq: 0));

  void _selectEntity(String? id, {String? panel}) {
    _selectedEntity.value = (
      id: id,
      panel: panel,
      seq: _selectedEntity.value.seq + 1,
    );
  }

  /// Kural Kitabı / Vitrin telefon düzeni: Kodeks'te üst üste açık kart
  /// sayısı. Geri tuşu önce kartları kapatır.
  final ValueNotifier<int> _cardDepth = ValueNotifier(0);
  final _databaseKey = GlobalKey<DatabaseScreenState>();

  // Left sidebar state
  bool _sidebarOpen = true;
  /// Kural Kitabı / Vitrin: Kodeks dışındaki sekmelerde dizin kapalı başlar,
  /// sayfa haritaya kalır; sürükleyip bırakmak için açılabilir.
  bool _indexElsewhere = false;
  double _sidebarWidth = 280;
  static const double _minSidebarWidth = 200;
  static const double _maxSidebarWidth = 450;
  // ValueNotifier for drag-time rendering without full rebuild
  late final ValueNotifier<double> _sidebarWidthNotifier;

  // Right sidebar state (PDF / Soundpad — mutually exclusive, ortak genislik)
  // Hosted in a ValueNotifier so toggles + sub-tab switches don't trigger a
  // top-level MainScreen rebuild. Only the small VLBs wrapping the toggle
  // buttons + the sidebar overlay rebuild.
  late final ValueNotifier<RightSidebar> _rightSidebarCtrl;
  RightSidebar get _rightSidebar => _rightSidebarCtrl.value;
  double _rightSidebarWidth = 450;
  static const double _minRightSidebarWidth = 360;
  static const double _maxRightSidebarWidth = 700;
  late final ValueNotifier<double> _rightSidebarWidthNotifier;
  // PDF tab state
  List<String> _pdfOpenPaths = [];
  late final ValueNotifier<int> _pdfActiveIndexNotifier;
  int get _pdfActiveIndex => _pdfActiveIndexNotifier.value;
  static const int _maxPdfTabs = 10;
  // Tab bar'daki butonlarin sigmasi icin gereken minimum merkez genislik
  static const double _minCenterWidth = 480;
  static const double _tabBarHeight = 38;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    HardwareKeyboard.instance.addHandler(_handleGlobalKey);
    // UiState'den restore et
    final uiState = ref.read(uiStateProvider);
    // "Ne açıktı" bilgisi dünya başına saklanıyor (`.dmtz` de bunu
    // taşıyor). Bu dünyanın kaydı varsa global alanlar da ona çevrilir —
    // session/karakter panelleri global alanları okuyor.
    final worldKey = ref.read(activeCampaignProvider) ?? '';
    final storedView = WorldViewState.stored(uiState, worldKey);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // Kaydı olmayan dünya önceki dünyanın açık karakterini miras almasın.
      ref.read(uiStateProvider.notifier).update(storedView?.applyTo ??
          (s) => s.copyWith(charactersSidebarInlineId: null));
    });
    final view = storedView ?? WorldViewState.of(uiState);
    _tabIndex = view.mainTabIndex;
    _sidebarOpen = uiState.sidebarOpen;
    _sidebarWidth = uiState.sidebarWidth.clamp(_minSidebarWidth, _maxSidebarWidth);
    _sidebarWidthNotifier = ValueNotifier(_sidebarWidth);
    // Right sidebar restore — silinen dosyaları temizle
    _rightSidebarCtrl = ValueNotifier(view.rightSidebar);
    _rightSidebarWidth = uiState.pdfSidebarWidth.clamp(_minRightSidebarWidth, _maxRightSidebarWidth);
    _rightSidebarWidthNotifier = ValueNotifier(_rightSidebarWidth);
    // Kayıtlı PDF yolları DOĞRULANMADAN render edilmez. Eskiden iyimser
    // yüklenip varlık kontrolü arkadan geliyordu; o arada pdfrx (native
    // pdfium) artık var olmayan bir dosyayla kuruluyordu. Dünya silinip aynı
    // adla yeniden indirildiğinde yollar tam olarak öyle oluyor — görünüm
    // state'i dünya *adıyla* anahtarlı olduğu için silinen dünyanın PDF
    // sekmeleri yeni dünyaya miras kalıyordu. Bedeli: sidebar bir frame geç.
    _pdfOpenPaths = const [];
    _pdfActiveIndexNotifier = ValueNotifier(-1);
    unawaited(_restoreExistingPdfPaths(view));
  }

  /// PDF sekmeleri diskte doğrulanana kadar true. Bu sırada [_persistUiState]
  /// pdf alanlarına dokunmaz: henüz boş olan listeyi yazmak, kullanıcının
  /// kayıtlı açık sekmelerini silerdi.
  bool _pdfRestorePending = true;

  /// Kayıtlı PDF sekmelerinden diskte hâlâ var olanları geri yükler.
  Future<void> _restoreExistingPdfPaths(WorldViewState view) async {
    final survivors = <String>[];
    for (final path in view.pdfOpenPaths) {
      if (await File(path).exists()) survivors.add(path);
    }
    if (!mounted) return;
    _pdfRestorePending = false;
    // Kullanıcı bu kısa pencerede elle bir PDF açtıysa onun seçimi kazanır.
    if (survivors.isEmpty || _pdfOpenPaths.isNotEmpty) return;
    setState(() {
      _pdfOpenPaths = survivors;
    });
    _pdfActiveIndexNotifier.value =
        view.pdfActiveIndex.clamp(0, survivors.length - 1);
  }

  @override
  void dispose() {
    _selectedEntity.dispose();
    _cardDepth.dispose();
    _sidebarWidthNotifier.dispose();
    _rightSidebarWidthNotifier.dispose();
    _rightSidebarCtrl.dispose();
    _pdfActiveIndexNotifier.dispose();
    HardwareKeyboard.instance.removeHandler(_handleGlobalKey);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Pause'da pending writes flush + realtime kanallarını kapat. Resume'da
    // `worldMirrorApplierProvider` invalidate edilir → subscribe +
    // applyInitialState yeniden tetiklenir.
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      // Combat/entity/etc. row-level writes ride PendingWriteBuffer with up
      // to 2s debounce. App close mid-debounce dropped them silently —
      // e.g. monster HP edits reverting on next launch. Flush before kanal
      // teardown so the disk write completes.
      unawaited(ref.read(pendingWriteBufferProvider).flush());
      final worldSync = ref.read(worldSyncServiceProvider);
      if (worldSync != null) unawaited(worldSync.unsubscribeAll());
    } else if (state == AppLifecycleState.resumed) {
      ref.invalidate(worldMirrorApplierProvider);
    }
  }

  /// Hub'a dönüşte tetiklenen ortak exit akışı:
  /// Pending row-level edit'leri flush
  /// "Saving..." overlay ile bekletilir. Sonra liste provider'ları invalidate
  /// + /hub. Kullanıcı arka tarafta data kaybetmesin diye sync zorlanır.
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
    await withLoading(
      ref.read(globalLoadingProvider.notifier),
      'exit-world',
      L10n.of(context)!.savingEllipsis,
      () async {
        await ref.read(pendingWriteBufferProvider).flush();
        // Flush'tan SONRA: henüz diske inmemiş bir seçim referanssız
        // görünüp silinmesin.
        await ref.read(activeCampaignProvider.notifier).sweepUnusedMedia();
      },
    );
    ref.invalidate(campaignInfoListProvider);
    ref.read(soundpadStateProvider.notifier).stopAll();
    if (mounted) context.go('/hub');
  }

  void _persistUiState() {
    ref.read(uiStateProvider.notifier).update((s) => s.copyWith(
      mainTabIndex: _tabIndex,
      sidebarOpen: _sidebarOpen,
      sidebarWidth: _sidebarWidth,
      rightSidebar: _rightSidebar,
      pdfSidebarWidth: _rightSidebarWidth,
      pdfOpenPaths: _pdfRestorePending ? null : _pdfOpenPaths,
      pdfActiveIndex: _pdfRestorePending ? null : _pdfActiveIndex,
    ));
  }

  /// Tab açar. [sourcePath] dünyanın PDF kütüphanesi dışındaysa önce oraya
  /// kopyalanır — kaynak dosya taşınsa/silinse de tab yaşamaya devam etsin.
  /// Hem file picker hem `pdfNavigationProvider` (entity PDF field'ı) bu
  /// kapıdan geçtiği için kopyalama tek yerde duruyor.
  Future<void> _openPdfTab(String sourcePath) async {
    final worldId = ref.read(activeCampaignProvider);
    final svc = ref.read(pdfLibraryServiceProvider);
    final path = worldId == null
        ? sourcePath
        : (await svc.import(worldId, sourcePath) ?? sourcePath);
    if (!mounted) return;

    // Zaten açıksa o tab'a geç
    final existing = _pdfOpenPaths.indexOf(path);
    if (existing != -1) {
      _pdfActiveIndexNotifier.value = existing;
      _rightSidebarCtrl.value = RightSidebar.pdf;
      _persistUiState();
      return;
    }
    // Maks 10 tab
    if (_pdfOpenPaths.length >= _maxPdfTabs) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(L10n.of(context)!.pdfLibraryMaxTabs(_maxPdfTabs)),
        ),
      );
      return;
    }
    setState(() {
      _pdfOpenPaths = [..._pdfOpenPaths, path];
    });
    _pdfActiveIndexNotifier.value = _pdfOpenPaths.length - 1;
    _rightSidebarCtrl.value = RightSidebar.pdf;
    _persistUiState();
  }

  void _closePdfTab(int index) {
    if (index < 0 || index >= _pdfOpenPaths.length) return;
    setState(() {
      _pdfOpenPaths = [..._pdfOpenPaths]..removeAt(index);
    });
    final cur = _pdfActiveIndex;
    if (_pdfOpenPaths.isEmpty) {
      _pdfActiveIndexNotifier.value = -1;
    } else if (cur >= _pdfOpenPaths.length) {
      _pdfActiveIndexNotifier.value = _pdfOpenPaths.length - 1;
    } else if (cur > index) {
      _pdfActiveIndexNotifier.value = cur - 1;
    }
    _persistUiState();
  }

  /// Son 50 kartın listesi — kapatılmış olanlar dahil. Dokunma kartı açar.
  /// Satırlar sidebar'la aynı [EntityRowTile] — renkli kategori noktası,
  /// ad + kaynak, kategori etiketi.
  void _showCardHistory() {
    final palette = Theme.of(context).extension<DmToolColors>()!;
    final recent = ref.read(
      dbRecentEntitiesProvider(ref.read(activeCampaignProvider) ?? ''),
    );
    final entities = ref.read(visibleEntityProvider);
    final cats = {
      for (final c in ref.read(worldSchemaProvider).categories) c.slug: c,
    };
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: palette.cbr.topLeft),
      ),
      builder: (ctx) => SafeArea(
        child: ConstrainedBox(
          // 50 satır ekrana sığmaz → kaydırılabilir; kısa listede
          // shrinkWrap yüksekliği içeriğe göre küçülür.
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
                        _selectEntity(id);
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
    final schema = ref.read(worldSchemaProvider);
    final palette = Theme.of(context).extension<DmToolColors>()!;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: palette.cbr.topLeft),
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
            _selectEntity(id);
            setState(() => _tabIndex = 0);
            _persistUiState();
          },
        ),
      ),
    );
  }

  Future<void> _openScreencastPicker(ProjectionController controller) async {
    final display = await ScreencastDisplayPicker.show(context);
    if (display == null || !mounted) return;
    controller.activateOutput(
      ProjectionOutputMode.screencast,
      displayId: display.id,
    );
  }

  /// Phone overflow-menu projection toggle. Mirrors [ProjectionStatusIcon]:
  /// each available output (screencast, online broadcast, …) gets its own
  /// entry; tapping toggles that specific mode so outputs can fan out.
  Future<void> _togglePhoneProjectionMode(ProjectionOutputMode mode) async {
    final controller = ref.read(projectionControllerProvider.notifier);
    final state = ref.read(projectionControllerProvider);
    if (state.outputModes.contains(mode)) {
      await controller.deactivateOutput(mode);
      return;
    }
    if (mode == ProjectionOutputMode.screencast) {
      await _openScreencastPicker(controller);
    } else {
      await controller.activateOutput(mode);
    }
  }

  static IconData _phoneProjectionIcon(ProjectionOutputMode mode) {
    return switch (mode) {
      ProjectionOutputMode.secondWindow => Icons.desktop_windows,
      ProjectionOutputMode.screencast => Icons.cast_connected,
      ProjectionOutputMode.online => Icons.groups,
      ProjectionOutputMode.none => Icons.cast,
    };
  }

  static String _phoneProjectionLabel(ProjectionOutputMode mode, bool active) {
    final base = switch (mode) {
      ProjectionOutputMode.secondWindow => 'Second Window',
      ProjectionOutputMode.screencast => 'Screen Cast',
      ProjectionOutputMode.online => 'Broadcast to Online Players',
      ProjectionOutputMode.none => '',
    };
    return active ? 'Close $base' : 'Open $base';
  }

  void _showLandscapeNavSheet(List<String> tabLabels, DmToolColors palette) {
    showModalBottomSheet(
      context: context,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: context.dmRadius(12).topLeft),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Wrap(
            alignment: WrapAlignment.center,
            children: List.generate(7, (i) {
              final isActive = i == _tabIndex;
              return InkWell(
                onTap: () {
                  Navigator.pop(ctx);
                  setState(() => _tabIndex = i);
                  _persistUiState();
                },
                child: SizedBox(
                  width: 80,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(_tabIcons[i], size: 24,
                            color: isActive ? palette.tabIndicator : palette.tabText),
                        const SizedBox(height: 4),
                        Text(tabLabels[i],
                          style: TextStyle(
                            fontSize: 11,
                            color: isActive ? palette.tabIndicator : palette.tabText,
                            fontWeight: isActive ? FontWeight.w600 : FontWeight.w400,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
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

  static const _tabIcons = [
    Icons.storage,          // Database
    Icons.event_note,       // Session
    Icons.account_tree,     // Mind Map
    Icons.map,              // Map
    Icons.picture_as_pdf,   // PDF (mobile/tablet only)
    Icons.music_note,       // Soundpad (mobile/tablet only)
    Icons.people,           // Characters (mobile/tablet only)
  ];

  /// Template-level numeric rules (ASI levels, HP table, AC constants).
  /// Saving goes through applyTemplateUpdate, which persists the schema and
  /// bumps the campaign revision so sheets/planner recompute immediately.
  void _openWorldSettings() {
    final worldId = ref.read(activeCampaignProvider);
    if (worldId == null) return;
    showWorldSettingsDialog(context, ref, worldId,
        ref.read(activeWorldNameProvider).valueOrNull ?? worldId);
  }

  void _openRuleSettings() {
    RuleConfigDialog.show(
      context,
      schema: ref.read(worldSchemaProvider),
      onSave: (updated) => ref
          .read(activeCampaignProvider.notifier)
          .applyTemplateUpdate(updated),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Free template update check once the world finished loading. Listened
    // before the splash return below: the splash build must hold it too.
    ref.listen<bool>(activeCampaignLoadingProvider, (prev, next) {
      if (prev == true && !next) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) unawaited(offerTemplateUpdate(context, ref));
        });
      }
    });

    // Cross-device hydrate gate: completeLoad awaits cloud applyInitialState
    // before flipping this flag. Without the splash here, battlemap / mindmap
    // / map tabs mount against stale local snapshot and the post-hydrate
    // revision bump only patches what their notifier listeners agree to
    // re-apply — token positions / drawings / fog can stay stale on a cold
    // open. Block the shell entirely until the load finishes.
    if (ref.watch(activeCampaignLoadingProvider)) {
      return const WorldOpenSplash();
    }

    // Online player ise tamamen ayrı, sade shell. role henüz resolve
    // olmadıysa DM görünümü ile başlar; resolve sonrası rebuild ile
    // PlayerMainScreen'e geçer.
    // U1: .select ile yalnızca çözülmüş role DEĞERİ değişince rebuild —
    // loading→data AsyncValue geçişleri tüm shell'i rebuild ettirmez.
    final roleState = ref.watch(
      currentWorldRoleProvider.select(
        (r) => (value: r.valueOrNull, loading: r.isLoading),
      ),
    );
    final roleHint = ref.watch(worldRoleHintProvider);
    final resolvedRole = roleState.value;
    // Resolve önceliği: provider somut dm/player verdiyse ona güven.
    // currentWorldRoleProvider re-resolve olurken AsyncLoading önceki
    // değeri (stale `none`) tutar → `valueOrNull` `null` değil `none`
    // döner. Bu yüzden `none`/`null` durumda açılış ipucuna düşeriz;
    // ipucu da yoksa ve hâlâ loading ise nötr splash → DM flash olmaz.
    final WorldRole? role;
    if (resolvedRole == WorldRole.dm || resolvedRole == WorldRole.player) {
      role = resolvedRole;
    } else if (roleHint != null) {
      role = roleHint;
    } else if (roleState.loading) {
      role = null;
    } else {
      role = WorldRole.none;
    }

    // Auto sync: worldMirrorApplierProvider'i watch et — provider hayatta
    // tutulur world açıkken. Provider içinde activeCampaignId/role resolve
    // olunca otomatik subscribe + applyInitialState çalışır. Role branch'ten
    // ÖNCE watch edilir ki player (PlayerMainScreen) de auto-sync alsın.
    // U1: .select((_) => 0) → keep-alive ama applier resolve/rebuild'i shell'i
    // rebuild ETTİRMEZ (dönüş değeri burada kullanılmıyor).
    ref.watch(worldMirrorApplierProvider.select((_) => 0));
    // Ortak Soundpad: DM yayınlar, oyuncu indirip çalar.
    ref.watch(soundpadSessionProvider);

    // Faz 4 push pompası — aynı keep-alive kalıbı. Pompa yazma tamponunun
    // tick'ini dinler, 3 sn sessizlikten sonra online dünyanın değişen
    // satırlarını buluta gönderir. Dünya offline'sa tur satır bulamadan
    // döner, yani offline kullanıcı için maliyeti yok.
    ref.watch(cloudPushPumpProvider);

    if (role == null) {
      // Rol henüz çözülmedi ve ipucu yok — nötr splash, DM flash etme.
      return Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        body: const SizedBox.shrink(),
      );
    }

    if (role == WorldRole.player) {
      return const PlayerMainScreen();
    }

    final l10n = L10n.of(context)!;
    final palette = Theme.of(context).extension<DmToolColors>()!;
    final worldId = ref.read(activeCampaignProvider) ?? '';
    // Başlıkta etiket, dosya yollarında kimlik.
    final worldTitle = ref.watch(activeWorldNameProvider).valueOrNull ?? '';

    // Faz 5d — limitin üstünde olduğu için buluta çıkmayan yeni dosya.
    ref.listen<List<String>>(worldMediaNoticeProvider, (_, names) {
      if (names.isEmpty) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.worldMediaNotSent(names.join(', ')))),
      );
    });
    ref.listen(activeCampaignSyncProvider, (_, _) {});
    // U1: keep-alive only — sync state değişimi shell'i rebuild ettirmesin.
    ref.watch(activeCampaignSyncProvider.select((_) => 0));
    final screen = getScreenType(context);
    final isLandscapePhone = screen == ScreenType.phone &&
        MediaQuery.orientationOf(context) == Orientation.landscape;

    final tabLabels = [
      l10n.tabDatabase,
      l10n.tabSession,
      l10n.tabMindMap,
      l10n.tabMap,
      l10n.tabPdf,
      l10n.tabSoundpad,
      l10n.tabCharacters,
    ];

    // Listen for entity navigation requests from anywhere in the app
    ref.listen<String?>(entityNavigationProvider, (_, entityId) {
      if (entityId != null) {
        final panel = ref.read(entityNavigationTargetPanelProvider);
        _selectEntity(entityId, panel: panel);
        setState(() => _tabIndex = 0);
        _persistUiState();
        ref.read(entityNavigationProvider.notifier).state = null;
        ref.read(entityNavigationTargetPanelProvider.notifier).state = null;
      }
    });

    // Listen for PDF navigation requests from anywhere in the app
    ref.listen<String?>(pdfNavigationProvider, (_, path) {
      if (path != null) {
        _openPdfTab(path);
        ref.read(pdfNavigationProvider.notifier).state = null;
      }
    });

    // Listen for soundpad navigation requests
    ref.listen<bool?>(soundpadNavigationProvider, (_, value) {
      if (value != null) {
        _rightSidebarCtrl.value = RightSidebar.soundpad;
        _persistUiState();
        ref.read(soundpadNavigationProvider.notifier).state = null;
      }
    });

    // Keep battle map and entity card projections in sync with their
    // source state. Watching these providers installs their inner
    // listeners, which rebuild snapshots whenever the underlying data
    // changes. Both are no-ops when no matching projection items exist.
    // U1: .select((_) => 0) → inner listener'lar kurulur ama provider
    // emit'leri main shell'i rebuild ettirmez.
    ref.watch(projectionBattleMapSyncProvider.select((_) => 0));
    ref.watch(projectionEntitySyncProvider.select((_) => 0));
    // Online oyuncunun kendi turunda token oynatma izni (DM tarafı).
    ref.watch(dmTurnControlProvider.select((_) => 0));
    // Oyuncuların zar atışları oturum günlüğüne (DM tarafı).
    ref.watch(dmDiceLogProvider.select((_) => 0));

    final editMode = ref.watch(editModeProvider);
    // Rule settings tune the built-in rules engine; a free template has none.
    final showRules =
        editMode && !isFreeTemplate(ref.watch(worldSchemaProvider));

    // "View" on the projected snackbar → player view window.
    ref.listen<bool?>(projectionPanelNavigationProvider, (_, value) {
      if (value == true) {
        ref.read(projectionPanelNavigationProvider.notifier).state = null;
        showPlayerViewWindow(context);
      }
    });

    // Desktop'ta tab index 4/5 geçersiz — guard
    final wide = palette.isStyled
        ? styledWide(context)
        : screen == ScreenType.desktop;
    if (wide && _tabIndex > 3) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        setState(() => _tabIndex = 0);
        _persistUiState();
      });
    }

    final schema = ref.read(worldSchemaProvider);

    void openCard(String id) {
      _selectEntity(id);
      setState(() => _tabIndex = 0);
      _persistUiState();
    }

    // Vitrin'de sayfa üst ve alt çubuğun altından geçer; kendi boşluğunu
    // bırakmayan sekmeler ikisinin arasında kalır.
    Widget inset(Widget child) =>
        palette.isGallery && !wide ? SafeArea(child: child) : child;

    final tabStack = LazyIndexedStack(
      index: _tabIndex,
      // Pre-warm offstage tabs after first paint so tab switches are
      // cheap IndexedStack swaps instead of cold subtree mounts.
      //
      // Telefonda KAPALI: burada altı ağır alt ağaç (session, mind map, world
      // map, pdf, soundpad, characters) mount ediliyor. Idle önceliğinde
      // olsalar bile düşük-RAM'li bir cihazda kullanıcı world açılışından
      // hemen sonra kart listesini kaydırırken onunla yarışıyorlar, ve mount
      // olan her sekme `IndexedStack` yüzünden sonraki her rebuild'de yeniden
      // build ediliyor. Sekme ilk ziyaretinde zaten mount edilip saklanıyor.
      prewarm: screen != ScreenType.phone,
      children: [
        ValueListenableBuilder<({String? id, String? panel, int seq})>(
          valueListenable: _selectedEntity,
          builder: (_, sel, _) => DatabaseScreen(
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
            selectedEntityId: sel.id,
            selectedEntityPanel: sel.panel,
            selectionSeq: sel.seq,
            onEntitySelected: (id) => _selectEntity(id),
          ),
        ),
        inset(const SessionScreen()),
        MindMapScreen(editMode: editMode, onOpenEntity: openCard),
        WorldMapScreen(onOpenEntity: openCard),
        // PDF tab (mobile/tablet only — desktop uses overlay sidebar)
        inset(ValueListenableBuilder<int>(
          valueListenable: _pdfActiveIndexNotifier,
          builder: (_, activeIdx, _) => PdfSidebar(
            openPaths: _pdfOpenPaths,
            activeIndex: activeIdx,
            palette: palette,
            worldId: worldId,
            onTabSelect: (i) {
              _pdfActiveIndexNotifier.value = i;
              _persistUiState();
            },
            onTabClose: _closePdfTab,
            onOpenFile: _openPdfTab,
          ),
        )),
        // Soundpad tab (mobile/tablet only — desktop uses overlay sidebar)
        inset(SoundpadSidebar(palette: palette)),
        // Characters tab (mobile/tablet only — desktop uses overlay sidebar)
        inset(CharactersSidebar(palette: palette)),
      ],
    );

    if (palette.isStyled) {
      return _styledShell(
        palette,
        l10n,
        wide: wide,
        landscapePhone: isLandscapePhone,
        title: worldTitle,
        worldId: worldId,
        tabLabels: tabLabels,
        editMode: editMode,
        showRules: showRules,
        tabStack: tabStack,
        index: EntitySidebar(schema: schema, onEntitySelected: openCard),
      );
    }

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          _exitToHub();
        }
      },
      child: Scaffold(
      // --- Toolbar (AppBar) ---
      // On a phone the five actions use 40 px targets so the name fits.
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(kToolbarHeight),
        child: Theme(
          data: Theme.of(context).copyWith(
            materialTapTargetSize: screen == ScreenType.phone
                ? MaterialTapTargetSize.shrinkWrap
                : null,
          ),
          child: AppBar(
        titleSpacing: isLandscapePhone || screen == ScreenType.phone ? 0 : 8,
        // The five actions of a phone leave the world name little room.
        leadingWidth: screen == ScreenType.phone ? 44 : null,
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
        automaticallyImplyLeading: false,
        title: Row(
          children: [
            // On a phone the actions leave no room for the mark.
            if (screen != ScreenType.phone) ...const [
              AppIconImage(size: 30),
              SizedBox(width: 8),
            ],
            Expanded(
              child: Text(
                worldTitle,
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                softWrap: false,
                overflow: TextOverflow.fade,
              ),
            ),
          ],
        ),
        actions: [
          // Undo / Redo
          _UndoRedoButtons(tabIndex: _tabIndex),
          const SizedBox(width: 4),
          // Save indicator — unified local + cloud + live-link status.
          const SaveSyncIndicator(),
          const SizedBox(width: 4),
          // Help wiki at the page of the open tab (order = tabLabels).
          HelpIconButton(
            page: const [
              'codex', 'session', 'mind-map', 'world-map',
              'pdf-soundpad', 'pdf-soundpad', 'characters',
            ].elementAtOrNull(_tabIndex) ?? 'worlds',
          ),
          // Edit Mode toggle
          IconButton(
            icon: Icon(
              editMode ? Icons.visibility : Icons.edit,
              color: editMode ? palette.tokenBorderActive : null,
            ),
            tooltip: editMode ? l10n.mainViewMode : l10n.mainEditMode,
            onPressed: () => ref
                .read(editModeProvider.notifier)
                .update((s) => !s),
          ),
          // Player window status — desktop/tablet only. Phone collapses it
          // into the overflow menu below ("Player Window") to save AppBar
          // real estate.
          if (screen != ScreenType.phone) const ProjectionStatusIcon(),
          // Phone: collapse infrequent actions into overflow menu
          if (screen == ScreenType.phone) ...[
            PopupMenuButton<String>(
              icon: const Icon(Icons.more_vert, size: 20),
              onSelected: (action) {
                switch (action) {
                  case 'import':
                    ImportPackageDialog.show(context);
                  case 'rules':
                    _openRuleSettings();
                  case 'settings':
                    _openWorldSettings();
                  case 'app_settings':
                    SettingsTab.show(context);
                  case 'bug':
                    BugReportDialog.show(context);
                  case 'player_view':
                    showPlayerViewWindow(context);
                  default:
                    if (action.startsWith('projection:')) {
                      final mode = ProjectionOutputMode.values.firstWhere(
                        (m) => m.name == action.substring('projection:'.length),
                        orElse: () => ProjectionOutputMode.none,
                      );
                      if (mode != ProjectionOutputMode.none) {
                        _togglePhoneProjectionMode(mode);
                      }
                    }
                }
              },
              itemBuilder: (_) {
                final projState = ref.read(projectionControllerProvider);
                final projAvail = ref.read(availableProjectionOutputsProvider);
                return [
                  for (final mode in projAvail)
                    PopupMenuItem(
                      value: 'projection:${mode.name}',
                      child: Row(children: [
                        Icon(
                          _phoneProjectionIcon(mode),
                          size: 18,
                          color: projState.outputModes.contains(mode)
                              ? palette.tokenBorderActive
                              : null,
                        ),
                        const SizedBox(width: 8),
                        Text(_phoneProjectionLabel(
                            mode, projState.outputModes.contains(mode))),
                      ]),
                    ),
                PopupMenuItem(value: 'player_view', child: Row(children: [const Icon(Icons.tv, size: 18), const SizedBox(width: 8), Text(l10n.sessionPlayerScreen)])),
                PopupMenuItem(value: 'import', child: Row(children: [const Icon(Icons.inventory_2, size: 18), const SizedBox(width: 8), Text(l10n.importPackage)])),
                if (showRules)
                  PopupMenuItem(value: 'rules', child: Row(children: [const Icon(Icons.tune, size: 18), const SizedBox(width: 8), Text(L10n.of(context)!.ruleSettingsTitle)])),
                const PopupMenuDivider(),
                PopupMenuItem(value: 'settings', child: Row(children: [const Icon(Icons.info_outline, size: 18), const SizedBox(width: 8), Text(l10n.tabSettings)])),
                PopupMenuItem(value: 'app_settings', child: Row(children: [const Icon(Icons.settings_outlined, size: 18), const SizedBox(width: 8), Text(l10n.appSettings)])),
                PopupMenuItem(value: 'bug', child: Row(children: [const Icon(Icons.bug_report_outlined, size: 18), const SizedBox(width: 8), Text(l10n.menuReportBug)])),
                ];
              },
            ),
          ] else ...[
            // Desktop/Tablet: show all buttons
            // Import Package
            IconButton(
              icon: const Icon(Icons.inventory_2, size: 20),
              tooltip: l10n.importPackage,
              onPressed: () => ImportPackageDialog.show(context),
            ),
            // Rule Settings (template-level numeric rules) — edit mode only.
            if (showRules)
              IconButton(
                icon: const Icon(Icons.tune, size: 20),
                tooltip: L10n.of(context)!.ruleSettingsTitle,
                onPressed: _openRuleSettings,
              ),
            // Dünya ayarları — hub kartındaki ayarlar penceresiyle aynı.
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
        ),
      ),

      // --- Body: Responsive Layout ---
      body: RepaintBoundary(
        child: switch (screen) {
        // Desktop: Sidebar (sol) + Tab bar + content + PDF sidebar (overlay)
        ScreenType.desktop => Stack(
          children: [
            // Ana içerik: sol sidebar + tab bar/content
            Row(
              children: [
                // Sol sidebar — collapsible + resizable
                if (_sidebarOpen)
                  ValueListenableBuilder<double>(
                    valueListenable: _sidebarWidthNotifier,
                    builder: (_, width, child) => SizedBox(width: width, child: child),
                    child: Row(
                      children: [
                        Expanded(
                          child: EntitySidebar(
                            schema: schema,
                            onEntitySelected: (id) {
                              _selectEntity(id);
                              setState(() => _tabIndex = 0);
                              _persistUiState();
                            },
                          ),
                        ),
                        // Drag handle — sürükleyerek genişletme
                        _DragHandle(
                          palette: palette,
                          onDragUpdate: (dx) {
                            _sidebarWidth = (_sidebarWidth + dx).clamp(_minSidebarWidth, _maxSidebarWidth);
                            _sidebarWidthNotifier.value = _sidebarWidth;
                          },
                          onDragEnd: () => _persistUiState(),
                        ),
                      ],
                    ),
                  ),
                // Orta: tab bar + tab content
                Expanded(
                  child: RepaintBoundary(
                    child: Column(
                      children: [
                        // Tab bar — sağ sidebar overlay top:_tabBarHeight'tan başlar,
                        // toggle butonları her zaman ekranın en sağında sabit.
                        SizedBox(
                          height: _tabBarHeight,
                          child: Container(
                            color: palette.tabBg,
                            child: Row(
                            children: [
                              // Sol kisim: sidebar toggle + tab butonlari (scrollable)
                              Expanded(
                                child: SingleChildScrollView(
                                  scrollDirection: Axis.horizontal,
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      // Database sidebar toggle
                                      IconButton(
                                        icon: Icon(
                                          _sidebarOpen ? Icons.view_sidebar : Icons.view_sidebar_outlined,
                                          size: 18,
                                        ),
                                        tooltip: _sidebarOpen ? l10n.mainCloseSidebar : l10n.mainOpenSidebar,
                                        onPressed: () { setState(() { _sidebarOpen = !_sidebarOpen; if (_sidebarOpen) _sidebarWidthNotifier.value = _sidebarWidth; }); _persistUiState(); },
                                        color: palette.tabText,
                                        iconSize: 18,
                                        constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
                                        padding: const EdgeInsets.symmetric(horizontal: 8),
                                      ),
                                      // Tab butonları (desktop: 4 tab)
                                      ...List.generate(4, (i) {
                                        final isActive = i == _tabIndex;
                                        return InkWell(
                                          onTap: () { setState(() => _tabIndex = i); _persistUiState(); },
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 16),
                                            decoration: BoxDecoration(
                                              color: isActive ? palette.tabActiveBg : palette.tabBg,
                                            ),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Icon(_tabIcons[i], size: 18,
                                                  color: isActive ? palette.tabActiveText : palette.tabText),
                                                const SizedBox(width: 6),
                                                Text(tabLabels[i],
                                                  style: TextStyle(
                                                    color: isActive ? palette.tabActiveText : palette.tabText,
                                                    fontWeight: FontWeight.w500,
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
                              // Right-sidebar toggle group — wrapped in a single
                              // VLB so toggling any of the three rebuilds only
                              // this 3-button cluster (icons/color), not the
                              // whole MainScreen tab bar.
                              ValueListenableBuilder<RightSidebar>(
                                valueListenable: _rightSidebarCtrl,
                                builder: (context, current, _) {
                                  void toggle(RightSidebar target) {
                                    _rightSidebarCtrl.value =
                                        current == target ? RightSidebar.none : target;
                                    _persistUiState();
                                  }
                                  return Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      // PDF sidebar toggle
                                      IconButton(
                                        icon: Icon(
                                          current == RightSidebar.pdf ? Icons.chrome_reader_mode : Icons.chrome_reader_mode_outlined,
                                          size: 18,
                                        ),
                                        tooltip: current == RightSidebar.pdf ? l10n.mainClosePdf : l10n.mainOpenPdf,
                                        color: current == RightSidebar.pdf ? palette.tabIndicator : palette.tabText,
                                        onPressed: () => toggle(RightSidebar.pdf),
                                        iconSize: 18,
                                        constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
                                        padding: const EdgeInsets.symmetric(horizontal: 8),
                                      ),
                                      // Soundpad sidebar toggle
                                      IconButton(
                                        icon: Icon(
                                          current == RightSidebar.soundpad ? Icons.music_note : Icons.music_note_outlined,
                                          size: 18,
                                        ),
                                        tooltip: current == RightSidebar.soundpad ? l10n.mainCloseSoundpad : l10n.mainOpenSoundpad,
                                        color: current == RightSidebar.soundpad ? palette.tabIndicator : palette.tabText,
                                        onPressed: () => toggle(RightSidebar.soundpad),
                                        iconSize: 18,
                                        constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
                                        padding: const EdgeInsets.symmetric(horizontal: 8),
                                      ),
                                      // Characters sidebar toggle
                                      IconButton(
                                        icon: Icon(
                                          current == RightSidebar.characters ? Icons.people : Icons.people_outline,
                                          size: 18,
                                        ),
                                        tooltip: current == RightSidebar.characters ? l10n.mainCloseCharacters : l10n.mainOpenCharacters,
                                        color: current == RightSidebar.characters ? palette.tabIndicator : palette.tabText,
                                        onPressed: () => toggle(RightSidebar.characters),
                                        iconSize: 18,
                                        constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
                                        padding: const EdgeInsets.symmetric(horizontal: 8),
                                      ),
                                    ],
                                  );
                                },
                              ),
                            ],
                          ),
                          ),
                        ),
                        // Tab content
                        Expanded(child: RepaintBoundary(child: tabStack)),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            // Right sidebar — overlay olarak sağdan açılır (PDF / Soundpad /
            // Characters). Always rendered so sub-sidebars (visited via
            // LazyIndexedStack) preserve their state across toggles. When
            // current == none, the Positioned collapses to width 0 + Offstage
            // skips layout/paint of the inner subtree, while TickerMode
            // disables any animations of the hidden sidebars.
            ValueListenableBuilder<RightSidebar>(
              valueListenable: _rightSidebarCtrl,
              builder: (context, current, _) {
                final visible = current != RightSidebar.none;
                final sidebarIdx = switch (current) {
                  RightSidebar.none => 0,
                  RightSidebar.pdf => 1,
                  RightSidebar.soundpad => 2,
                  RightSidebar.characters => 3,
                };
                final content = Offstage(
                  offstage: !visible,
                  child: TickerMode(
                    enabled: visible,
                    child: Row(
                      children: [
                        // Drag handle — sürükleyerek genişletme
                        _DragHandle(
                          palette: palette,
                          dividerOnRight: true,
                          onDragUpdate: (dx) {
                            final totalW = MediaQuery.sizeOf(context).width;
                            final leftW = _sidebarOpen ? _sidebarWidthNotifier.value : 0.0;
                            final dynamicMax = (totalW - leftW - _minCenterWidth).clamp(0.0, _maxRightSidebarWidth);
                            _rightSidebarWidth = (_rightSidebarWidth - dx).clamp(_minRightSidebarWidth, dynamicMax);
                            _rightSidebarWidthNotifier.value = _rightSidebarWidth;
                          },
                          onDragEnd: () => _persistUiState(),
                        ),
                        // Sidebar content — LazyIndexedStack mounts each
                        // sub-sidebar at most once (on first visit) and keeps
                        // it alive afterwards, so re-opening PDF/Soundpad/
                        // Characters skips the cold-mount + provider re-init.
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
                            child: LazyIndexedStack(
                              index: sidebarIdx,
                              children: [
                                // 0: none → empty placeholder so untouched
                                // sub-sidebars don't mount until first open.
                                const SizedBox.shrink(),
                                // 1: PDF (activeIndex scoped to inner VLB).
                                ValueListenableBuilder<int>(
                                  valueListenable: _pdfActiveIndexNotifier,
                                  builder: (_, idx, _) => PdfSidebar(
                                    openPaths: _pdfOpenPaths,
                                    activeIndex: idx,
                                    palette: palette,
                                    worldId: worldId,
                                    onTabSelect: (i) {
                                      _pdfActiveIndexNotifier.value = i;
                                      _persistUiState();
                                    },
                                    onTabClose: _closePdfTab,
                                    onOpenFile: _openPdfTab,
                                  ),
                                ),
                                // 2: Soundpad.
                                SoundpadSidebar(palette: palette),
                                // 3: Characters.
                                CharactersSidebar(palette: palette),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
                return ValueListenableBuilder<double>(
                  valueListenable: _rightSidebarWidthNotifier,
                  builder: (_, width, child) => Positioned(
                    top: _tabBarHeight,
                    bottom: 0,
                    right: 0,
                    // Collapse to 0 when hidden so the center pane reclaims
                    // the space without paying any sidebar layout cost.
                    width: visible ? width : 0,
                    child: child!,
                  ),
                  child: content,
                );
              },
            ),
            // Dice — bottom right of the content, left of an open right sidebar.
            ValueListenableBuilder<RightSidebar>(
              valueListenable: _rightSidebarCtrl,
              builder: (_, current, _) => ValueListenableBuilder<double>(
                valueListenable: _rightSidebarWidthNotifier,
                builder: (_, width, child) => Positioned(
                  right: (current == RightSidebar.none ? 0 : width) + kFabMargin,
                  bottom: kFabMargin,
                  child: child!,
                ),
                child: const DiceFab(),
              ),
            ),
          ],
        ),

        // Tablet: NavigationRail + content
        ScreenType.tablet => Row(
            children: [
              SingleChildScrollView(
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: MediaQuery.sizeOf(context).height - kToolbarHeight - MediaQuery.paddingOf(context).top),
                  child: IntrinsicHeight(
                    child: NavigationRail(
                      selectedIndex: _tabIndex,
                      onDestinationSelected: (i) { setState(() => _tabIndex = i); _persistUiState(); },
                      labelType: NavigationRailLabelType.selected,
                      destinations: List.generate(
                        7,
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

        // Mobile: portrait=BottomNav, landscape=leading menu in AppBar
        ScreenType.phone => tabStack,
        },
      ),

      // FABs for mobile/tablet: entity sidebar + card history on the
      // database tab, dice on every tab (desktop places dice in the Stack).
      // The phone's battle map has a bar along the bottom with a slot for the
      // dice button: sit inside it instead of hanging over its edge.
      floatingActionButtonLocation:
          screen == ScreenType.phone && _tabIndex == 1
              ? const _InMapBarFabLocation()
              : null,
      floatingActionButton: screen != ScreenType.desktop
          ? Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_tabIndex == 0) ...[
                  StackFab(
                    heroTag: 'main_screen_card_history_fab',
                    onPressed: _showCardHistory,
                    child: const Icon(Icons.history),
                  ),
                  const SizedBox(height: kFabGap),
                  StackFab(
                    heroTag: 'main_screen_entity_sidebar_fab',
                    onPressed: _showMobileSidebar,
                    child: const Icon(Icons.list),
                  ),
                  const SizedBox(height: kFabGap),
                ],
                const DiceFab(),
              ],
            )
          : null,

      // Mobile bottom nav (portrait only — landscape uses burger menu overlay).
      // Display order: database, session, mindmap, map, characters, soundpad,
      // pdf. Horizontal scroll so labels don't compress at narrow widths.
      bottomNavigationBar: (screen == ScreenType.phone && !isLandscapePhone)
          ? _MobileBottomTabBar(
              physicalOrder: const [0, 1, 2, 3, 6, 5, 4],
              tabIcons: _tabIcons,
              tabLabels: tabLabels,
              selectedPhysicalIndex: _tabIndex,
              onSelect: (i) {
                setState(() => _tabIndex = i);
                _persistUiState();
              },
              palette: palette,
            )
          : null,
    ),
    );
  }

  static const _helpPages = [
    'codex', 'session', 'mind-map', 'world-map',
    'pdf-soundpad', 'pdf-soundpad', 'characters',
  ];

  /// Kural Kitabı ve Vitrin kabuğu. Klasik'teki her düğmenin burada bir yeri
  /// var: telefonda seyrek olanlar "…" içinde, genişte üst satırda/sırtta.
  Widget _styledShell(
    DmToolColors palette,
    L10n l10n, {
    required bool wide,
    required bool landscapePhone,
    required String title,
    required String worldId,
    required List<String> tabLabels,
    required bool editMode,
    required bool showRules,
    required Widget tabStack,
    required Widget index,
  }) {
    // The first three or four stand in the bar, the rest behind "More".
    const phoneOrder = [0, 1, 3, 6, 2, 5, 4];
    final order = wide ? const [0, 1, 2, 3] : phoneOrder;
    void select(int i) {
      // Kodeks'teyken Kodeks'e dokunmak listeye döner.
      if (i == 0 && _tabIndex == 0) _databaseKey.currentState?.closeAll();
      setState(() => _tabIndex = i);
      _persistUiState();
    }

    List<StyledAction> more() {
      final outputs = ref.read(projectionControllerProvider).outputModes;
      return [
        if (!wide) ...[
          for (final mode in ref.read(availableProjectionOutputsProvider))
            StyledAction(
              _phoneProjectionIcon(mode),
              _phoneProjectionLabel(mode, outputs.contains(mode)),
              () => _togglePhoneProjectionMode(mode),
            ),
          StyledAction(
            Icons.tv,
            l10n.sessionPlayerScreen,
            () => showPlayerViewWindow(context),
          ),
        ],
        StyledAction(
          Icons.inventory_2_outlined,
          l10n.importPackage,
          () => ImportPackageDialog.show(context),
        ),
        if (showRules)
          StyledAction(Icons.tune, l10n.ruleSettingsTitle, _openRuleSettings),
        StyledAction(Icons.info_outline, l10n.worldSettings, _openWorldSettings),
        StyledAction(
          Icons.settings_outlined,
          l10n.appSettings,
          () => SettingsTab.show(context),
        ),
        if (!wide)
          StyledAction(
            Icons.help_outline,
            l10n.helpButtonTooltip,
            () => HelpWikiDialog.show(context, _helpPages[_tabIndex]),
          ),
        StyledAction(
          Icons.bug_report_outlined,
          l10n.menuReportBug,
          () => BugReportDialog.show(context),
        ),
      ];
    }

    final tools = <Widget>[
      _UndoRedoButtons(tabIndex: _tabIndex, onlyUsable: !wide),
      const SaveSyncIndicator(),
      if (wide) HelpIconButton(page: _helpPages[_tabIndex]),
      IconButton(
        icon: Icon(
          editMode ? Icons.visibility_outlined : Icons.edit_outlined,
          color: editMode ? palette.accentInk : null,
        ),
        tooltip: editMode ? l10n.mainViewMode : l10n.mainEditMode,
        onPressed: () =>
            ref.read(editModeProvider.notifier).update((s) => !s),
      ),
      if (wide) const ProjectionStatusIcon(),
    ];

    FramePanel panel(RightSidebar p, IconData icon, String label) =>
        FramePanel(
          icon,
          label,
          () {
            _rightSidebarCtrl.value =
                _rightSidebar == p ? RightSidebar.none : p;
            _persistUiState();
          },
          open: _rightSidebar == p,
        );

    return ListenableBuilder(
      listenable: Listenable.merge([_cardDepth, _rightSidebarCtrl]),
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
            entries: [for (final i in order) NavEntry(_tabIcons[i], tabLabels[i])],
            selected: order.indexOf(_tabIndex),
            onSelect: (i) => select(order[i]),
            tools: tools,
            more: more,
            body: tabStack,
            index: wide ? _resizableIndex(palette, index) : null,
            indexOpen: _tabIndex == 0 ? _sidebarOpen : _indexElsewhere,
            onToggleIndex: wide
                ? () {
                    setState(() {
                      if (_tabIndex == 0) {
                        _sidebarOpen = !_sidebarOpen;
                      } else {
                        _indexElsewhere = !_indexElsewhere;
                      }
                    });
                    _persistUiState();
                  }
                : null,
            panels: [
              if (wide) ...[
                panel(RightSidebar.characters, Icons.people_outline,
                    l10n.tabCharacters),
                panel(RightSidebar.soundpad, Icons.music_note_outlined,
                    l10n.tabSoundpad),
                panel(RightSidebar.pdf, Icons.picture_as_pdf_outlined,
                    l10n.tabPdf),
              ],
            ],
            panelOpen: wide && _rightSidebar != RightSidebar.none,
            panel: wide ? _styledRightPanel(palette, worldId) : null,
          ),
        );
      },
    );
  }

  Widget _resizableIndex(DmToolColors palette, Widget child) =>
      ValueListenableBuilder<double>(
        valueListenable: _sidebarWidthNotifier,
        builder: (_, width, child) => SizedBox(width: width, child: child),
        child: Row(
          children: [
            Expanded(child: child),
            _DragHandle(
              palette: palette,
              line: false,
              onDragUpdate: (dx) {
                _sidebarWidth = (_sidebarWidth + dx)
                    .clamp(_minSidebarWidth, _maxSidebarWidth);
                _sidebarWidthNotifier.value = _sidebarWidth;
              },
              onDragEnd: _persistUiState,
            ),
          ],
        ),
      );

  Widget _styledRightPanel(DmToolColors palette, String worldId) =>
      ValueListenableBuilder<double>(
        valueListenable: _rightSidebarWidthNotifier,
        builder: (_, width, child) => SizedBox(width: width, child: child),
        child: Row(
          children: [
            _DragHandle(
              palette: palette,
              line: false,
              onDragUpdate: (dx) {
                _rightSidebarWidth = (_rightSidebarWidth - dx)
                    .clamp(_minRightSidebarWidth, _maxRightSidebarWidth);
                _rightSidebarWidthNotifier.value = _rightSidebarWidth;
              },
              onDragEnd: _persistUiState,
            ),
            Expanded(
              child: LazyIndexedStack(
                index: switch (_rightSidebar) {
                  RightSidebar.none => 0,
                  RightSidebar.pdf => 1,
                  RightSidebar.soundpad => 2,
                  RightSidebar.characters => 3,
                },
                children: [
                  const SizedBox.shrink(),
                  ValueListenableBuilder<int>(
                    valueListenable: _pdfActiveIndexNotifier,
                    builder: (_, idx, _) => PdfSidebar(
                      openPaths: _pdfOpenPaths,
                      activeIndex: idx,
                      palette: palette,
                      worldId: worldId,
                      onTabSelect: (i) {
                        _pdfActiveIndexNotifier.value = i;
                        _persistUiState();
                      },
                      onTabClose: _closePdfTab,
                      onOpenFile: _openPdfTab,
                    ),
                  ),
                  SoundpadSidebar(palette: palette),
                  CharactersSidebar(palette: palette),
                ],
              ),
            ),
          ],
        ),
      );

  bool _handleGlobalKey(KeyEvent event) {
    if (event is! KeyDownEvent) return false;
    final ctrl = HardwareKeyboard.instance.isControlPressed;
    final shiftPressed = HardwareKeyboard.instance.isShiftPressed;

    // F9: toggle player window blackout — works without Ctrl, from any tab
    if (event.logicalKey == LogicalKeyboardKey.f9) {
      ref.read(projectionControllerProvider.notifier).toggleBlackout();
      return true;
    }

    if (!ctrl) return false;

    // Ctrl+E: always toggle edit mode (even when a text field has focus)
    if (event.logicalKey == LogicalKeyboardKey.keyE) {
      ref.read(editModeProvider.notifier).update((s) => !s);
      return true;
    }

    // Ctrl+Shift+P: toggle projection output
    if (shiftPressed && event.logicalKey == LogicalKeyboardKey.keyP) {
      final controller = ref.read(projectionControllerProvider.notifier);
      final pState = ref.read(projectionControllerProvider);
      if (pState.isActive) {
        controller.deactivateOutput();
      } else {
        // Activate with platform default (first available mode).
        final available = ref.read(availableProjectionOutputsProvider);
        if (available.isNotEmpty) {
          final mode = available.first;
          if (mode == ProjectionOutputMode.screencast) {
            _openScreencastPicker(controller);
          } else {
            controller.activateOutput(mode);
          }
        }
      }
      return true;
    }

    // Ctrl+P: toggle PDF sidebar
    if (event.logicalKey == LogicalKeyboardKey.keyP) {
      _rightSidebarCtrl.value = _rightSidebar == RightSidebar.pdf
          ? RightSidebar.none
          : RightSidebar.pdf;
      _persistUiState();
      return true;
    }

    // Ctrl+M: toggle Soundpad sidebar
    if (event.logicalKey == LogicalKeyboardKey.keyM) {
      _rightSidebarCtrl.value = _rightSidebar == RightSidebar.soundpad
          ? RightSidebar.none
          : RightSidebar.soundpad;
      _persistUiState();
      return true;
    }

    // Ctrl+H: toggle Characters sidebar
    if (event.logicalKey == LogicalKeyboardKey.keyH) {
      _rightSidebarCtrl.value = _rightSidebar == RightSidebar.characters
          ? RightSidebar.none
          : RightSidebar.characters;
      _persistUiState();
      return true;
    }

    // Ctrl+. : stop all sounds
    if (event.logicalKey == LogicalKeyboardKey.period) {
      ref.read(soundpadStateProvider.notifier).stopAll();
      return true;
    }

    // Ctrl+, : stop ambience
    if (event.logicalKey == LogicalKeyboardKey.comma) {
      ref.read(soundpadStateProvider.notifier).stopAmbience();
      return true;
    }

    // Ctrl+Z / Ctrl+Y: skip if a text field has focus (TextField handles its own undo)
    final focus = FocusManager.instance.primaryFocus;
    final isTextEditing = focus?.context?.findAncestorStateOfType<EditableTextState>() != null;
    if (isTextEditing) return false;

    final shift = HardwareKeyboard.instance.isShiftPressed;
    final dispatcher = ref.read(undoRedoDispatcherProvider);
    if (event.logicalKey == LogicalKeyboardKey.keyZ) {
      if (shift) {
        dispatcher.redo(_tabIndex);
      } else {
        dispatcher.undo(_tabIndex);
      }
      return true;
    } else if (event.logicalKey == LogicalKeyboardKey.keyY) {
      dispatcher.redo(_tabIndex);
      return true;
    }
    return false;
  }
}

/// Undo / Redo buttons that dispatch to the active tab's notifier.
class _UndoRedoButtons extends ConsumerWidget {
  final int tabIndex;

  /// Yer dar: yalnız yapılabilecek bir şey varken görünür.
  final bool onlyUsable;
  const _UndoRedoButtons({required this.tabIndex, this.onlyUsable = false});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dispatcher = ref.read(undoRedoDispatcherProvider);
    final (canUndoVN, canRedoVN) = dispatcher.activeNotifiers(tabIndex);
    final palette = Theme.of(context).extension<DmToolColors>()!;
    final l10n = L10n.of(context)!;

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
            onPressed: canUndo ? () => dispatcher.undo(tabIndex) : null,
            color: palette.tabActiveText,
            disabledColor: palette.tabText.withValues(alpha: 0.3),
            iconSize: 18,
            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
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
            onPressed: canRedo ? () => dispatcher.redo(tabIndex) : null,
            color: palette.tabActiveText,
            disabledColor: palette.tabText.withValues(alpha: 0.3),
            iconSize: 18,
            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
            padding: const EdgeInsets.all(4),
          ),
        ),
      ],
    );
  }
}

/// İnce drag handle — sidebar kenarında sürükleyerek genişletme.
/// ValueNotifier ile çalışır, setState çağırmaz — performanslı.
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
            color: line ? palette.sidebarDivider : null,
          ),
        ),
      ),
    );
  }
}

class _MobileBottomTabBar extends StatelessWidget {
  final List<int> physicalOrder;
  final List<IconData> tabIcons;
  final List<String> tabLabels;
  final int selectedPhysicalIndex;
  final ValueChanged<int> onSelect;
  final DmToolColors palette;

  const _MobileBottomTabBar({
    required this.physicalOrder,
    required this.tabIcons,
    required this.tabLabels,
    required this.selectedPhysicalIndex,
    required this.onSelect,
    required this.palette,
  });

  @override
  Widget build(BuildContext context) {
    return StyledNavBar(
      child: SizedBox(
        height: 64,
        // Five tabs fill the bar exactly; the rest are a swipe away.
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final i in physicalOrder)
                  SizedBox(
                    width: (constraints.maxWidth - 8) / 5,
                    child: _TabItem(
                      icon: tabIcons[i],
                      label: tabLabels[i],
                      active: i == selectedPhysicalIndex,
                      onTap: () => onSelect(i),
                      palette: palette,
                    ),
                  ),
              ],
            ),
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
    return StyledNavItem(
      selected: active,
      onTap: onTap,
      builder: (color) => SizedBox.expand(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 24, color: color),
              const SizedBox(height: 4),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 11,
                    color: color,
                    fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InMapBarFabLocation extends FloatingActionButtonLocation {
  const _InMapBarFabLocation();

  @override
  Offset getOffset(ScaffoldPrelayoutGeometry g) => Offset(
        g.scaffoldSize.width -
            g.floatingActionButtonSize.width -
            g.minInsets.right -
            kFabMargin,
        g.contentBottom -
            g.floatingActionButtonSize.height -
            (kBattleMapMobileToolbarHeight - kFabSize) / 2,
      );
}
