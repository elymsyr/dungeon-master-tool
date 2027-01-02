import 'dart:async';
import 'dart:math';

import 'package:collection/collection.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../application/character_creation/level_up_planner.dart';
import '../../../application/character_creation/multiclass_helper.dart';
import '../../../application/character_creation/pending_choices.dart';
import '../../../application/providers/account_gate.dart';
import '../../../application/providers/auth_provider.dart';
import '../../../application/providers/campaign_provider.dart';
import '../../../application/providers/character_provider.dart';
import '../../../application/providers/entity_provider.dart';
import '../../../application/providers/global_loading_provider.dart';
import '../../../application/providers/rule_config_provider.dart';
import '../../../application/providers/online_worlds_provider.dart';
import '../../../application/providers/role_provider.dart';
import '../../../application/providers/template_provider.dart';
import '../../../domain/entities/online/world_role.dart';
import '../../../application/services/builtin_srd_entities.dart';
import '../../../application/services/package_source_entities.dart';
import '../../../application/services/entity_media_cleanup_service.dart';
import '../../../application/services/marketplace_cover_sync_service.dart';
import '../../../application/services/pending_write_buffer.dart';
import '../../widgets/character_stat_chips.dart';
import '../../widgets/field_widgets/entity_link.dart';
import '../../../application/providers/free_character_provider.dart';
import '../../../domain/entities/schema/builtin/builtin_dnd5e_v2_schema.dart'
    show builtinDnd5eV2SchemaId;
import 'free_character_sheet.dart';
import 'level_up_dialog.dart';
import 'pending_choice_resolver_dialog.dart';
import '../../../core/services/perf_probe.dart';
import '../../../domain/entities/character.dart';
import '../../../domain/entities/character/effective_character.dart';
import '../../../domain/entities/schema/builtin/groups.dart';
import '../../../domain/entities/schema/rule_config.dart';
import '../../../domain/entities/character_ext.dart';
import '../../../domain/entities/entity.dart';
import '../../../domain/entities/schema/entity_category_schema.dart';
import '../../../domain/entities/schema/field_schema.dart';
import '../../../domain/entities/schema/world_schema.dart';
import '../../../domain/services/character_resolver.dart';
import '../../../domain/services/entity_ref.dart';
import '../../../domain/value_objects/asset_ref.dart';
import '../../../core/utils/screen_type.dart';
import '../../dialogs/bug_report_dialog.dart';
import '../../dialogs/import_package_dialog.dart';
import '../hub/characters_tab.dart';
import '../hub/settings_tab.dart';
import '../../l10n/app_localizations.dart';
import '../../theme/dm_tool_colors.dart';
import '../../widgets/app_icon_image.dart';
import '../../widgets/dice/dice_fab.dart';
import '../../widgets/asset_ref_image.dart';
import '../../widgets/class_level_up_table.dart';
import '../../widgets/expandable_section.dart';
import '../../widgets/field_widgets/field_widget_factory.dart';
import '../../widgets/markdown_text_area.dart';
import '../../widgets/pending_choices_badge.dart';
import '../../widgets/perf/image_cache_size.dart';
import '../../widgets/class_resources_card.dart';
import '../../widgets/resolved_grants_card.dart';
import '../../widgets/save_info_section.dart';
import '../../widgets/save_sync_indicator.dart' show CharacterOnlineRow;
import '../../widgets/section_jump_pad.dart';

import '../../widgets/styled/battle.dart';
import '../../widgets/styled/card_page.dart';
import '../../widgets/styled/field_facts.dart';
import '../../widgets/styled/kit.dart';
import '../../widgets/styled/option_row.dart' show headStyle;
import '../database/entity_card.dart';
import 'styled_sheet.dart';
import '../../widgets/srd_text.dart';
import '../../../domain/services/content_translator.dart';
import '../../../application/providers/content_translator_provider.dart';
import '../../widgets/styled/reading_text.dart';

/// Standalone character editor. Hub-level Characters tab'dan push edilir.
/// Bir Character'ı template'inin Player kategorisine göre render eder.
///
/// When `onClose` is non-null the screen is rendered embedded (player tab /
/// world sidebar). The AppBar collapses to back + name + view/edit + undo/redo
/// + save-sync and the back arrow calls `onClose` instead of popping the
/// route. Global actions (theme/language/import/bug) drop since the host
/// shell already exposes them.
class CharacterEditorScreen extends ConsumerStatefulWidget {
  final String characterId;
  final VoidCallback? onClose;

  const CharacterEditorScreen({
    super.key,
    required this.characterId,
    this.onClose,
  });

  @override
  ConsumerState<CharacterEditorScreen> createState() =>
      _CharacterEditorScreenState();
}

class _CharacterEditorScreenState
    extends ConsumerState<CharacterEditorScreen> {
  Character? _working;
  bool _saving = false;
  bool _readOnly = true;

  /// Open page of the styled sheet.
  int _page = 0;
  bool _grantsBackfilled = false;

  // ── Build-pass caches (reset every _buildCardBody call) ──────────
  // Same entities map instance reused across _readEntitiesFor calls within
  // one build. Keeps identity stable so the Expando name-index in
  // entity_ref.dart stays warm (7K-entry O(n) rebuild avoided per tile).
  Map<String, Entity>? _entitiesCache;
  // Cache'in üretildiği kaynak map kimlikleri. `EntityNotifier` her düzenlemede
  // yeni bir map instance'ı ürettiği için, build dışından (async handler)
  // gelen bir çağrı eski bir `CombinedMapView`'i görmesin diye kimlik
  // değişince cache düşürülür.
  Map<String, Entity>? _entitiesCacheCampaign;
  Map<String, Entity>? _entitiesCacheBuiltin;
  List<String>? _entitiesCachePackages;
  // Parsed pending choices for the current build — avoids re-parsing the
  // same raw list inside every _pendingChoicesForField call (~20×/build).
  List<PendingChoice> _buildPendingChoices = const [];

  // ── Bölüm atlama (sağ üstteki kare) ──────────────────────────────
  // Sayfa satırları her build'de yeniden kuruluyor; key'ler state'te
  // tutuluyor ki bölüm satırının context'i build'ler arası stabil kalsın.
  final ScrollController _sheetScroll = ScrollController();
  final List<GlobalKey> _rowKeys = [];
  List<({String label, int row})> _navTargets = const [];

  // Markdown controllers — kept in sync with `_working.entity` so user input
  // doesn't fight the rebuild loop. Initialized lazily on first build.
  final TextEditingController _descController = TextEditingController();
  final FocusNode _descFocus = FocusNode();
  final TextEditingController _dmNotesController = TextEditingController();
  final FocusNode _dmNotesFocus = FocusNode();
  bool _controllersPrimed = false;

  // Undo/redo — character scoped. Idle timer coalesces rapid mutations into
  // a single undo step so typing doesn't produce per-keystroke history.
  final List<Character> _undoStack = [];
  final List<Character> _redoStack = [];
  Character? _undoBaseline;
  Timer? _undoIdleTimer;
  Timer? _textRebuildTimer;

  // Captured at initState — Riverpod marks `ref` disposed before
  // `state.dispose()` runs during unmount, so we cannot `ref.read(...)` in
  // dispose(). Hold a direct reference to flush any pending writes.
  PendingWriteBuffer? _pendingBuffer;

  @override
  void initState() {
    super.initState();
    _pendingBuffer = ref.read(pendingWriteBufferProvider);
    // Cross-device freshness: another device may have pushed a newer
    // cloud_backup while we were away. Pull on open so the editor renders
    // the latest payload instead of stale local state. Skips silently when
    // local is already at least as new.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // ignore: discarded_futures
      ref
          .read(characterListProvider.notifier)
          .pullCharFromCloudIfNewer(widget.characterId);
    });
  }

  @override
  void dispose() {
    _undoIdleTimer?.cancel();
    _textRebuildTimer?.cancel();
    // Dispose sırasında bekleyen debounced write varsa hemen fire et —
    // kullanıcı back tuşunu atlatarak (router pop, app close) çıkarsa
    // son edit'in kaybolmasını önle.
    // ignore: discarded_futures
    _pendingBuffer?.flushPrefix('character:${widget.characterId}');
    _descController.dispose();
    _descFocus.dispose();
    _dmNotesController.dispose();
    _dmNotesFocus.dispose();
    _sheetScroll.dispose();
    super.dispose();
  }

  void _primeControllers(Character c) {
    if (_controllersPrimed) return;
    _descController.text = c.entity.description;
    _dmNotesController.text = c.entity.dmNotes;
    _controllersPrimed = true;
  }

  /// Sync controller text from entity only when not focused — avoids
  /// fighting in-flight typing.
  void _syncIfNotFocused(
      TextEditingController ctrl, FocusNode focus, String value) {
    if (!focus.hasFocus && ctrl.text != value) ctrl.text = value;
  }

  /// Central mutation entry point — records undo baseline, updates state,
  /// schedules autosave. All edits (name, desc, tags, portrait, fields)
  /// should go through this.
  ///
  /// [deferRebuild]: serbest metin alanları (ad, açıklama, DM notu) için.
  /// TextField kendi metnini zaten gösteriyor; tüm satır listesini her
  /// harfte yeniden kurmak yerine `_working` hemen güncellenir (autosave +
  /// undo onu okur), rebuild yazma 300 ms durunca tek sefer yapılır.
  void _mutate(Character next, {bool deferRebuild = false}) {
    // Phase 0 — time keystroke → committed frame (no-op in release).
    final probe = PerfProbe.instance.start();
    if (probe != null) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => PerfProbe.instance.stop(PerfProbe.editorKeystroke, probe),
      );
    }
    final prev = _working;
    // Ertelenmiş metin varken gelen normal edit, build anında yakalanmış
    // (metni henüz görmemiş) bir kopyadan türemiş olabilir — metni koru.
    if (!deferRebuild && (_textRebuildTimer?.isActive ?? false) && prev != null) {
      next = next.copyWith(
        entity: next.entity.copyWith(
          name: prev.entity.name,
          description: prev.entity.description,
          dmNotes: prev.entity.dmNotes,
        ),
      );
    }
    _textRebuildTimer?.cancel();
    if (deferRebuild) {
      _working = next;
      _textRebuildTimer = Timer(const Duration(milliseconds: 300), () {
        if (mounted) setState(() {});
      });
    } else {
      setState(() => _working = next);
    }
    _undoBaseline ??= prev;
    _undoIdleTimer?.cancel();
    _undoIdleTimer = Timer(const Duration(milliseconds: 400), () {
      if (!mounted) return;
      final baseline = _undoBaseline;
      if (baseline != null && baseline != _working) {
        _undoStack.add(baseline);
        if (_undoStack.length > 100) _undoStack.removeAt(0);
        _redoStack.clear();
      }
      _undoBaseline = null;
      // No setState — `_canUndo` is invariant across the baseline → stack
      // transition (true before AND after), so no visible state changes.
      // Dropping the full-editor rebuild that used to fire 400 ms after
      // every keystroke.
    });
    _scheduleAutoSave();
  }

  bool get _canUndo => _undoStack.isNotEmpty || _undoBaseline != null;
  bool get _canRedo => _redoStack.isNotEmpty;

  /// 039 model edit permission: owner VEYA world DM. Auth yoksa true (pure
  /// offline). World-bound karakterde DM role lookup `worldId` (canonical) ile
  /// yapılır; eski `worldName` set ama `worldId` null durumunda DM gate
  /// kapalıdır — kullanıcı bir kez save edip worldId hidratasyonu olunca açılır.
  ///
  /// Multiplayer olmayan (mirror'lanmamış) bir dünyanın karakterleri her zaman
  /// düzenlenebilir: ownership'i doğrulayacak bir server satırı yoktur ve
  /// indirilen/paketlenmiş dünyalar `ownerId` null (veya yazarın uid'i) ile
  /// gelir — bunlar aksi halde kalıcı read-only kalırdı.
  bool get _canEdit {
    final c = _working;
    if (c == null) return false;
    final selfUid = ref.read(authProvider)?.uid;
    if (selfUid == null) return true;
    if (c.ownerId == selfUid) return true;
    final wid = c.worldId;
    if (wid == null) return false;
    if (!ref.read(onlineWorldIdsProvider).contains(wid)) return true;
    final role = ref.read(worldRoleProvider(wid)).valueOrNull;
    return role == WorldRole.dm;
  }

  void _undo() {
    // Commit any pending baseline first so the user's in-progress edit
    // counts as one undo step.
    _undoIdleTimer?.cancel();
    final baseline = _undoBaseline;
    if (baseline != null && baseline != _working) {
      _undoStack.add(baseline);
    }
    _undoBaseline = null;
    if (_undoStack.isEmpty) return;
    final prev = _undoStack.removeLast();
    final cur = _working;
    if (cur != null) _redoStack.add(cur);
    setState(() => _working = prev);
    _scheduleAutoSave();
  }

  void _redo() {
    if (_redoStack.isEmpty) return;
    final next = _redoStack.removeLast();
    final cur = _working;
    if (cur != null) _undoStack.add(cur);
    setState(() => _working = next);
    _scheduleAutoSave();
  }

  /// Worlds parity: edit'leri row-level debounce et ve gecikmeli olarak
  /// `characterListProvider.update()` ile diske + outbox'a yaz. Aynı key
  /// (`character:$id`) ardışık fire'larda son `_working` snapshot'ını yazar
  /// (coalesced). Owner/DM yetkisi yoksa fire silent no-op.
  ///
  /// Sidebar embed: widget close → State dispose → Riverpod marks `ref`
  /// disposed → pending action `ref.read(...)` throws → save lost. Capture
  /// the notifier + a snapshot of `_working` at schedule time so the
  /// deferred fire is independent of widget lifecycle.
  void _scheduleAutoSave({WriteKind kind = WriteKind.shortText}) {
    final c = _working;
    if (c == null) return;
    if (!_canEdit) return;
    final id = c.id;
    final notifier = ref.read(characterListProvider.notifier);
    ref.read(pendingWriteBufferProvider).schedule(
          key: 'character:$id',
          kind: kind,
          action: () async {
            final cur = _working ?? c;
            if (cur.id != id) return;
            await notifier.update(cur);
          },
        );
  }

  @override
  Widget build(BuildContext context) {
    // İlişki adları SRD çevirisiyle gösterilir; tablo yüklenince yeniden çiz.
    ref.watch(contentTranslatorProvider);
    final palette = Theme.of(context).extension<DmToolColors>()!;
    // Cross-device freshness: when the cloud-pull (initState) replaces the
    // local Character with a newer payload, adopt it into `_working` so the
    // editor renders the new data instead of the stale snapshot it cached
    // on first build. Auto-save kaldırıldı; user actively editing iken
    // bile cloud-newer geldiğinde overwrite ediyoruz (kullanıcı Save'e
    // basana kadar `_working` zaten kaydedilmiş değil — tek meşru kaynak
    // cloud).
    ref.listen<Character?>(
      characterByIdProvider(widget.characterId),
      (prev, next) {
        if (next == null || !mounted) return;
        final working = _working;
        if (working == null) return;
        final nextAt = DateTime.tryParse(next.updatedAt);
        final workingAt = DateTime.tryParse(working.updatedAt);
        if (nextAt == null || workingAt == null) return;
        if (!nextAt.isAfter(workingAt)) return;
        // Own-save echo: the persisted copy only differs in `updatedAt`
        // (same content the editor just wrote). Adopt the timestamp
        // without triggering a full-frame rebuild + resolver pass.
        if (next.copyWith(updatedAt: working.updatedAt) == working) {
          _working = next;
          return;
        }
        setState(() => _working = next);
      },
    );
    final character =
        _working ?? ref.watch(characterByIdProvider(widget.characterId));

    if (character == null) {
      final onClose = widget.onClose;
      return Scaffold(
        appBar: AppBar(
          titleSpacing: 8,
          automaticallyImplyLeading: false,
          title: Row(
            children: [
              IconButton(
                icon: const Icon(Icons.arrow_back, size: 20),
                tooltip: L10n.of(context)!.btnBack,
                onPressed: () {
                  if (onClose != null) {
                    onClose();
                  } else {
                    context.pop();
                  }
                },
                visualDensity: VisualDensity.compact,
              ),
              const SizedBox(width: 4),
              Text(L10n.of(context)!.itemTypeCharacter),
            ],
          ),
        ),
        body: Center(child: Text(L10n.of(context)!.charNotFound)),
      );
    }

    // A free template's character has its own sheet (ROADMAP K3).
    if (character.templateId != builtinDnd5eV2SchemaId) {
      final free = ref.watch(
        freeCharacterSchemaProvider((
          worldId: character.worldId,
          templateId: character.templateId,
        )),
      );
      final schema = free.valueOrNull;
      if (schema != null) {
        return FreeCharacterSheet(
          characterId: widget.characterId,
          schema: schema,
          onClose: widget.onClose,
        );
      }
      if (free.isLoading) {
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      }
    }

    _working ??= character;
    _backfillDefensesFromResolverIfNeeded();

    final templatesAsync = ref.watch(allTemplatesProvider);
    return templatesAsync.when(
      loading: () => const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      ),
      error: (e, _) => Scaffold(body: Center(child: Text(L10n.of(context)!.hubErrorGeneric('$e')))),
      data: (templates) {
        final template = templates
            .where((t) => t.schemaId == character.templateId)
            .firstOrNull;
        if (template == null) {
          return Scaffold(
            appBar: AppBar(title: Text(character.entity.name)),
            body: Center(
              child: Text(
                L10n.of(context)!.charTemplateMissing(character.templateName),
                textAlign: TextAlign.center,
                style: TextStyle(color: palette.sidebarLabelSecondary),
              ),
            ),
          );
        }
        final playerCat = findPlayerCategory(template);
        if (playerCat == null) {
          return Scaffold(
            appBar: AppBar(title: Text(character.entity.name)),
            body: Center(
              child: Text(L10n.of(context)!.charTemplateNoPlayer),
            ),
          );
        }
        return _buildEditor(context, palette, playerCat, template);
      },
    );
  }

  Widget _buildEditor(
    BuildContext context,
    DmToolColors palette,
    EntityCategorySchema playerCat,
    WorldSchema template,
  ) {
    final character = _working!;
    final l10n = L10n.of(context)!;
    final embedded = widget.onClose != null;
    if (palette.isStyled) {
      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _saveAndClose(context);
        },
        child: _styledSheet(context, palette, character, playerCat, template),
      );
    }
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _saveAndClose(context);
      },
      child: Scaffold(
        appBar: AppBar(
          titleSpacing: 8,
          automaticallyImplyLeading: false,
          title: Row(
            children: [
              IconButton(
                icon: const Icon(Icons.arrow_back, size: 20),
                tooltip: L10n.of(context)!.btnBack,
                onPressed: () => _saveAndClose(context),
                visualDensity: VisualDensity.compact,
              ),
              const SizedBox(width: 4),
              if (!embedded) const AppIconImage(size: 30),
              if (!embedded) const SizedBox(width: 8),
              Expanded(
                child: Row(
                  children: [
                    Flexible(
                      child: Text(
                        character.entity.name.isEmpty
                            ? 'Character'
                            : character.entity.name,
                        style: const TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 15),
                        softWrap: false,
                        overflow: TextOverflow.fade,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        template.name,
                        style: TextStyle(
                          fontSize: 11,
                          color: palette.sidebarLabelSecondary,
                        ),
                        softWrap: false,
                        overflow: TextOverflow.fade,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          actions: [
            // View / Edit toggle — gated by _canEdit (owner VEYA world DM).
            // Yetki yoksa görüntü-only zorla, toggle disable.
            if (!_canEdit && !_readOnly) ...[
              const SizedBox.shrink(),
            ],
            IconButton(
              icon: Icon(_readOnly ? Icons.edit : Icons.visibility,
                  size: 20),
              tooltip: _canEdit
                  ? (_readOnly ? L10n.of(context)!.btnEdit : L10n.of(context)!.btnView)
                  : L10n.of(context)!.charReadOnlyNotOwner,
              onPressed: !_canEdit
                  ? null
                  : () => setState(() => _readOnly = !_readOnly),
              visualDensity: VisualDensity.compact,
            ),
            // Undo / Redo — available in view mode too, since pending
            // upgrade resolution + dismiss/restore bypass the edit gate
            // and the user explicitly asked for those mutations to be
            // undoable/redoable from anywhere.
            IconButton(
              icon: const Icon(Icons.undo, size: 18),
              tooltip: L10n.of(context)!.mainUndoShort,
              onPressed: !_canUndo ? null : _undo,
              iconSize: 18,
              visualDensity: VisualDensity.compact,
            ),
            IconButton(
              icon: const Icon(Icons.redo, size: 18),
              tooltip: L10n.of(context)!.mainRedoShort,
              onPressed: !_canRedo ? null : _redo,
              iconSize: 18,
              visualDensity: VisualDensity.compact,
            ),
            // Cloud save & sync — desktop/tablet only. On phone the entry
            // moves into the overflow menu below to free AppBar space.
            if (getScreenType(context) != ScreenType.phone)
              CharacterSaveSyncButton(
                character: character,
                saving: _saving,
                flushLocal: () => _save(silent: true),
              ),
            // Embedded mode (player tab / world sidebar host): drop global
            // actions — host shell already surfaces them.
            if (!embedded && getScreenType(context) == ScreenType.phone) ...[
              PopupMenuButton<String>(
                icon: const Icon(Icons.more_vert, size: 20),
                onSelected: (action) {
                  switch (action) {
                    case 'sync':
                      showDialog<void>(
                        context: context,
                        builder: (ctx) => CharacterSaveSyncDialog(
                          character: character,
                          flushLocal: () => _save(silent: true),
                        ),
                      );
                    case 'import':
                      ImportPackageDialog.show(context);
                    case 'settings':
                      showCharacterSettingsDialog(context, ref, character.id);
                    case 'app_settings':
                      SettingsTab.show(context);
                    case 'bug':
                      BugReportDialog.show(context);
                  }
                },
                itemBuilder: (_) => [
                  PopupMenuItem(value: 'sync', child: Row(children: [
                    Icon(_saving ? Icons.cloud_upload : Icons.cloud_done, size: 18, color: palette.sidebarLabelSecondary),
                    const SizedBox(width: 8),
                    Text(_saving ? L10n.of(context)!.savingEllipsis : L10n.of(context)!.saveAndSync),
                  ])),
                  const PopupMenuDivider(),
                  PopupMenuItem(value: 'import', child: Row(children: [const Icon(Icons.inventory_2, size: 18), const SizedBox(width: 8), Text(l10n.importPackage)])),
                  const PopupMenuDivider(),
                  PopupMenuItem(value: 'settings', child: Row(children: [const Icon(Icons.info_outline, size: 18), const SizedBox(width: 8), Text(l10n.tabSettings)])),
                  PopupMenuItem(value: 'app_settings', child: Row(children: [const Icon(Icons.settings_outlined, size: 18), const SizedBox(width: 8), Text(l10n.appSettings)])),
                  PopupMenuItem(value: 'bug', child: Row(children: [const Icon(Icons.bug_report_outlined, size: 18), const SizedBox(width: 8), Text(L10n.of(context)!.menuReportBug)])),
                ],
              ),
            ] else if (!embedded) ...[
              // Import package / world — shared dialog.
              IconButton(
                icon: const Icon(Icons.inventory_2, size: 20),
                tooltip: l10n.importPackage,
                onPressed: () => ImportPackageDialog.show(context),
              ),
              // Karakter ayarları — hub kartındaki ayarlar penceresiyle aynı.
              IconButton(
                icon: const Icon(Icons.info_outline, size: 20),
                tooltip: l10n.tabSettings,
                onPressed: () =>
                    showCharacterSettingsDialog(context, ref, character.id),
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
                tooltip: L10n.of(context)!.menuReportBug,
                onPressed: () => BugReportDialog.show(context),
              ),
            ],
            const SizedBox(width: 4),
          ],
        ),
        body: _buildCardBody(context, palette, character, playerCat, template),
        // Embedded in a world screen, that screen's dice button is already there.
        floatingActionButton: embedded ? null : const DiceFab(),
      ),
    );
  }

  /// The sheet in the Rulebook and the Gallery: the same fields, sorted onto
  /// pages by their group. [StyledSheet] lays them out.
  Widget _styledSheet(
    BuildContext context,
    DmToolColors palette,
    Character c,
    EntityCategorySchema cat,
    WorldSchema template,
  ) {
    final l10n = L10n.of(context)!;
    final resolved = _prepareBuild(c);
    final entities = _readEntitiesFor(c);
    final tx = ref.read(contentTranslatorProvider);
    final fields = c.entity.fields;

    CardValue link(String id) => CardValue(
      srdName(context, entities[id]!),
      onTap: () => navigateToEntity(ref, id, context: context),
      onLongPress: entityPreviewHandler(context, ref, id, entities),
    );

    SheetSection section(String title, List<FieldSchema> list) {
      final facts = <CardFact>[];
      final body = <Widget>[];
      for (final f in list) {
        final raw = fields[f.fieldKey];
        final pending = _pendingChoicesForField(c, f.fieldKey).isNotEmpty;
        if (_readOnly && !pending) {
          // Hit points, armour and speed stand at the head of the sheet.
          if (f.fieldType == FieldType.combatStats) continue;
          final counter = isPipCounterKey(f.fieldKey);
          if (!counter && !isFieldFilled(f, raw)) continue;
          // A zero says no more than nothing at all.
          if (!counter && raw == 0) continue;
          final fact = counter
              ? null
              : fieldFact(
                  context,
                  ref,
                  f,
                  raw,
                  slug: cat.slug,
                  tx: tx,
                  entities: entities,
                  free: false,
                  link: link,
                );
          if (fact != null) {
            facts.add(fact);
            continue;
          }
          if (isReadingField(f, raw, entities)) {
            body.add(
              Padding(
                padding: const EdgeInsets.only(top: 8, bottom: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      tx.field(f).label,
                      style: headStyle(palette, 14),
                    ),
                    const SizedBox(height: 4),
                    _fieldTile(
                      f.copyWith(label: ''),
                      c,
                      resolved.armorClass,
                      resolved.armorNotes,
                    ),
                  ],
                ),
              ),
            );
            continue;
          }
        }
        // A field named like its group needs no heading of its own.
        body.add(
          _fieldTile(
            tx.field(f).label == title ? f.copyWith(label: '') : f,
            c,
            resolved.armorClass,
            resolved.armorNotes,
          ),
        );
        if (!_readOnly && f.fieldKey == 'species_ref') {
          body.add(_subspeciesPickerTile(c));
        }
      }
      return SheetSection(title, facts: facts, body: body);
    }

    final byGroup = <String?, List<FieldSchema>>{};
    for (final f in cat.fields) {
      if (_hiddenCharacterFieldKeys.contains(f.fieldKey)) continue;
      byGroup.putIfAbsent(f.groupId, () => []).add(f);
    }
    for (final list in byGroup.values) {
      list.sort((a, b) => a.orderIndex.compareTo(b.orderIndex));
    }
    final groups = [...cat.fieldGroups]
      ..sort((a, b) => a.orderIndex.compareTo(b.orderIndex));
    // Groups of the built-in template go to the page they are used on; any
    // other group lands under the character's own details.
    const play = {grpAbilityScores, grpCombat, grpFeatures};
    const traits = {grpTraitsActions, grpResistances, grpSensesLanguages};
    const gear = {grpProperties, grpCostWeight};
    List<SheetSection> of(bool Function(String id) on) => [
      for (final g in groups)
        if (on(g.groupId))
          g.groupId == grpFeatures
              ? SheetSection(
                  ClassResourcesTracker(
                    effective: resolved,
                    entities: entities,
                    palette: palette,
                  ).entries.isEmpty
                      ? ''
                      : srdText(
                          context, ContentTranslator.schemaScope, g.name),
                  body: [
                    _classResourcesTracker(palette, c),
                    for (final f in byGroup[g.groupId] ?? const <FieldSchema>[])
                      _fieldTile(
                        f,
                        c,
                        resolved.armorClass,
                        resolved.armorNotes,
                      ),
                  ],
                )
              : section(
                  srdText(context, ContentTranslator.schemaScope, g.name),
                  byGroup[g.groupId] ?? const [],
                ),
    ];
    final grants = _renderResolvedGrants(palette, c);
    final table = _renderLevelUpTable(palette, c);
    final spells = of((id) => id == grpSpells);
    final pages = [
      SheetPage(Icons.shield_outlined, l10n.sheetPlay, of(play.contains)),
      SheetPage(Icons.auto_awesome_outlined, l10n.sheetTraits, [
        ...of(traits.contains),
        if (grants.isNotEmpty) SheetSection(l10n.grantsResolved, body: grants),
      ]),
      // No empty spell page for those who cast none.
      if (!_readOnly || spells.any((s) => !s.isEmpty))
        SheetPage(Icons.auto_stories_outlined, l10n.sheetSpells, spells),
      SheetPage(Icons.backpack_outlined, l10n.sheetGear, of(gear.contains)),
      SheetPage(Icons.person_outline, l10n.sheetStory, [
        if (!_readOnly || c.entity.description.isNotEmpty)
          SheetSection('', body: [_descArea(palette)]),
        section('', byGroup[null] ?? const []),
        ...of(
          (id) =>
              !play.contains(id) &&
              !traits.contains(id) &&
              !gear.contains(id) &&
              id != grpSpells,
        ),
        // The table's own spacing and heading are already in the list.
        if (table.length > 3)
          SheetSection(l10n.levelUpTableTitle, body: [table.last]),
        if (!_readOnly || c.entity.dmNotes.isNotEmpty)
          SheetSection(l10n.dmNotesTitle, body: [_dmNotesArea(palette)]),
      ]),
    ];

    final ids = characterRaceClassIds(c, entities);
    String? named(String? id, String? fallback, String slug) => id != null &&
            entities.containsKey(id)
        ? srdName(context, entities[id]!)
        : fallback == null
        ? null
        : tx.tr(slug, fallback);
    final sub = fields['subspecies_id'];
    final combat = fields['combat_stats'];
    final (hp, maxHp) = _readHp(fields);
    var level = _asInt(fields['level']);
    if (level == 0 && combat is Map) level = _asInt(combat['level'], 1);
    final initiative = combat is Map ? '${combat['initiative'] ?? ''}' : '';
    final speed = combat is Map ? '${combat['speed'] ?? ''}' : '';
    final art = ArtSource(path: c.entity.imagePath, icon: Icons.person);
    final world = c.worldId == null ? null : _displayWorldLabelFor(c, l10n);
    final pending = _buildPendingChoices.where((p) => !p.dismissed).toList();

    return StyledSheet(
      name: c.entity.name.isEmpty ? l10n.itemTypeCharacter : c.entity.name,
      line: [
        named(sub is String ? sub : null, null, 'subspecies') ??
            named(ids.raceId, ids.raceName, 'species'),
        named(ids.classId, ids.className, 'class'),
        if (level > 0) l10n.sheetLevel('$level'),
      ].nonNulls.join(' · '),
      world: world,
      onWorld: world == null ? null : () => _openWorld(c),
      art: art,
      onArt: _readOnly ? null : _pickPortrait,
      nameField: _readOnly ? null : _styledNameField(palette, c),
      hp: hp,
      maxHp: maxHp,
      onHp: !_canEdit ? null : () => _openHpPad(c, hp, maxHp, art),
      stats: [
        (l10n.sheetAc, '${resolved.armorClass}'),
        if (initiative.isNotEmpty) (l10n.battleInitiative, initiative),
        if (speed.isNotEmpty) (l10n.sheetSpeed, speed),
        if (fields['proficiency_bonus'] != null)
          (l10n.sheetProf, '+${_asInt(fields['proficiency_bonus'])}'),
      ],
      actions: [
        StyledAction(Icons.arrow_upward, l10n.charLevelUp, () => _levelUp(c)),
        StyledAction(
          Icons.bedtime_outlined,
          l10n.charShortRest,
          () => _shortRest(c),
        ),
        StyledAction(
          Icons.nightlight_round,
          l10n.charLongRest,
          () => _longRest(c),
        ),
      ],
      pending: pending.length,
      onPending: () => _openPending(c, pending),
      pages: pages,
      page: _page,
      onPage: (i) => setState(() => _page = i),
      onBack: () => _saveAndClose(context),
      embedded: widget.onClose != null,
      tools: [
        if (_canUndo)
          IconButton(
            icon: const Icon(Icons.undo, size: 20),
            tooltip: l10n.mainUndoShort,
            onPressed: _undo,
          ),
        if (_canRedo)
          IconButton(
            icon: const Icon(Icons.redo, size: 20),
            tooltip: l10n.mainRedoShort,
            onPressed: _redo,
          ),
        IconButton(
          icon: Icon(_readOnly ? Icons.edit_outlined : Icons.check, size: 21),
          tooltip: _canEdit
              ? (_readOnly ? l10n.btnEdit : l10n.btnDone)
              : l10n.charReadOnlyNotOwner,
          onPressed: !_canEdit
              ? null
              : () => setState(() => _readOnly = !_readOnly),
        ),
      ],
      more: () => [
        StyledAction(
          _saving ? Icons.cloud_upload : Icons.cloud_done_outlined,
          _saving ? l10n.savingEllipsis : l10n.saveAndSync,
          () => showDialog<void>(
            context: context,
            builder: (ctx) => CharacterSaveSyncDialog(
              character: c,
              flushLocal: () => _save(silent: true),
            ),
          ),
        ),
        if (widget.onClose == null) ...[
          StyledAction(
            Icons.inventory_2_outlined,
            l10n.importPackage,
            () => ImportPackageDialog.show(context),
          ),
          StyledAction(
            Icons.info_outline,
            l10n.sheetCharacterSettings,
            () => showCharacterSettingsDialog(context, ref, c.id),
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
      ],
    );
  }

  Widget _styledNameField(DmToolColors palette, Character c) => TextFormField(
    key: ValueKey('hdr_name_${c.id}'),
    initialValue: c.entity.name,
    style: TextStyle(
      fontFamily: palette.headingFont,
      fontSize: palette.isBook ? 30 : 26,
      fontWeight: FontWeight.bold,
      color: palette.isBook ? palette.headInk : palette.tabActiveText,
    ),
    decoration: InputDecoration(hintText: L10n.of(context)!.charNameHint),
    onChanged: (v) {
      final cur = _working ?? c;
      _mutate(cur.copyWith(entity: cur.entity.copyWith(name: v)),
          deferRebuild: true);
    },
  );

  Future<void> _openHpPad(
    Character c,
    int hp,
    int maxHp,
    ArtSource art,
  ) async {
    final change = await showHpPad(
      context,
      fighter: BattleFighter(
        id: c.id,
        name: c.entity.name,
        art: art,
        init: null,
        hp: hp,
        maxHp: maxHp,
        stats: const [],
        conditionNames: const [],
        conditions: const [],
        actions: const [],
        onHp: () {},
        onInit: () {},
      ),
    );
    final cur = _working;
    if (change == null || cur == null || !mounted) return;
    final next = (hp + change).clamp(0, maxHp > 0 ? maxHp : 9999);
    _mutate(
      cur.copyWith(
        entity: cur.entity.copyWith(
          fields: _writeHp(cur.entity.fields, hp: next),
        ),
      ),
    );
  }

  /// The choices a level left open, in one list.
  Future<void> _openPending(Character c, List<PendingChoice> pending) async {
    final palette = Theme.of(context).extension<DmToolColors>()!;
    final picked = await showModalBottomSheet<PendingChoice>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      constraints: const BoxConstraints(maxWidth: 560),
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              StyledSection(L10n.of(ctx)!.sheetPending('${pending.length}')),
              for (final p in pending)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    pendingChoiceLabel(ctx, p),
                    style: TextStyle(
                      fontFamily: palette.headingFont,
                      fontSize: palette.isBook ? 18 : 15.5,
                      fontWeight: FontWeight.w600,
                      color: palette.tabActiveText,
                    ),
                  ),
                  trailing: Icon(Icons.chevron_right, color: palette.accentInk),
                  onTap: () => Navigator.pop(ctx, p),
                ),
            ],
          ),
        ),
      ),
    );
    if (picked != null && mounted) {
      await _resolvePendingChoice(_working ?? c, picked);
    }
  }

  /// Verilen satırı sayfanın üstüne hizalar; tüm satırlar mount'lu.
  Future<void> _jumpToRow(int index) async {
    final ctx = index < _rowKeys.length ? _rowKeys[index].currentContext : null;
    if (ctx != null) await Scrollable.ensureVisible(ctx, alignment: 0.02);
  }

  /// Controllers, build-pass caches and the one resolve of this build.
  EffectiveCharacter _prepareBuild(Character character) {
    _primeControllers(character);
    _syncIfNotFocused(
        _descController, _descFocus, character.entity.description);
    _syncIfNotFocused(
        _dmNotesController, _dmNotesFocus, character.entity.dmNotes);

    // Reset build-pass caches so the first _readEntitiesFor call within
    // this build creates a fresh map, and subsequent calls reuse it.
    _invalidateEntitiesCache();
    _buildPendingChoices = readPendingChoices(
      character.entity.fields['pending_choices'],
    );

    // UI-1: resolve the effective character ONCE per build and thread the
    // derived armour values into BOTH the combat-stats tile and the header
    // stat-chips, instead of re-running the ~1500-line CharacterResolver in
    // each (twice per keystroke). Resolved against the live working copy
    // (entities via _readEntitiesFor) so unsaved equip toggles stay fresh —
    // effectiveCharacterProvider only sees the persisted copy and lags behind
    // (see the in-tile notes at ~2037 and the header notes at ~3680).
    return _resolveMemo(character);
  }

  Widget _buildCardBody(
    BuildContext context,
    DmToolColors palette,
    Character character,
    EntityCategorySchema playerCat,
    WorldSchema template,
  ) {
    final resolved = _prepareBuild(character);
    final effectiveAc = resolved.armorClass;
    final armorNotes = resolved.armorNotes;

    final baseTheme = Theme.of(context);
    final cardTheme = palette.cardBorderlessInputs
        ? baseTheme.copyWith(
            inputDecorationTheme: baseTheme.inputDecorationTheme.copyWith(
              filled: false,
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              isDense: true,
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
            ),
          )
        : baseTheme;

    // Not a lazy ListView on purpose: the rows are few and wildly uneven
    // (an 8 px gap next to a whole group card), so a sliver's guessed
    // extent changed as rows came on screen — the scrollbar resized and the
    // sheet sped up, slowed down and jumped. Each row gets its own
    // RepaintBoundary, so a scroll frame only recomposites.
    final rows = <Widget>[
    _entityHeader(palette, character, template, effectiveAc),
    const SizedBox(height: 12),
    _renderRestActions(palette, character),
    const SizedBox(height: 16),
    ..._renderResolvedGrants(palette, character),
    ..._renderSchemaFields(
        palette, playerCat, character, effectiveAc, armorNotes),
    ..._renderLevelUpTable(palette, character),
    const SizedBox(height: 8),
    EntityCardSectionHeading(
      title: L10n.of(context)!.dmNotesTitle,
      palette: palette,
      leadingIcon: Icons.lock,
    ),
    const SizedBox(height: 6),
    _dmNotesArea(palette),
    ];

    while (_rowKeys.length < rows.length) {
      _rowKeys.add(GlobalKey());
    }
    _navTargets = [
      for (var i = 0; i < rows.length; i++)
        if (rows[i] case EntityCardSectionHeading(:final title))
          (label: title, row: i)
        else if (rows[i] case EntityCardCollapsibleGroupCard(:final group))
          (label: group.name, row: i),
    ];

    return Theme(
      data: cardTheme,
      child: Container(
        color: palette.srdParchment,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: Stack(
              children: [
                SingleChildScrollView(
                  controller: _sheetScroll,
                  // Bottom room so the dice button never covers the last row.
                  padding: const EdgeInsets.fromLTRB(28, 24, 28, 96),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var i = 0; i < rows.length; i++)
                        RepaintBoundary(
                          key: _rowKeys[i],
                          child: rows[i],
                        ),
                    ],
                  ),
                ),
                Positioned(
                  top: 8,
                  right: 16,
                  child: SectionJumpPad(
                    palette: palette,
                    sections: [for (final t in _navTargets) t.label],
                    onSelect: (i) =>
                        _jumpToRow(_navTargets[i].row),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _descArea(DmToolColors palette) =>
              MarkdownTextArea(
                controller: _descController,
                focusNode: _descFocus,
                readOnly: _readOnly,
                minLines: _readOnly ? null : 3,
                textStyle: TextStyle(
                    fontSize: 16, color: palette.srdInk, height: 1.45),
                decoration: InputDecoration(
                  hintText: L10n.of(context)!.markdownMentionHint,
                  border: InputBorder.none,
                  isDense: true,
                  filled: false,
                  contentPadding: EdgeInsets.zero,
                  hintStyle: TextStyle(
                      color: palette.srdSubtitle,
                      fontStyle: FontStyle.italic),
                ),
                onChanged: (v) {
                  final cur = _working;
                  if (cur == null) return;
                  _mutate(cur.copyWith(
                      entity: cur.entity.copyWith(description: v)),
                      deferRebuild: true);
                },
              );

  Widget _dmNotesArea(DmToolColors palette) =>
    MarkdownTextArea(
      controller: _dmNotesController,
      focusNode: _dmNotesFocus,
      readOnly: _readOnly,
      minLines: _readOnly ? null : 3,
      textStyle: TextStyle(
          fontSize: palette.isBook ? 17 : (palette.isGallery ? 15 : 13),
          color: palette.srdInk,
          height: 1.4),
      decoration: InputDecoration(
        hintText: L10n.of(context)!.dmNotesPrivateHint,
        border: InputBorder.none,
        isDense: true,
        contentPadding: EdgeInsets.zero,
        filled: false,
        hintStyle:
            TextStyle(color: palette.sidebarLabelSecondary),
      ),
      onChanged: (v) {
        final c = _working;
        if (c == null) return;
        _mutate(c.copyWith(
            entity: c.entity.copyWith(dmNotes: v)), deferRebuild: true);
      },
    );

  /// Resolves the world label shown in headers/settings. Display canonical
  /// olarak `worldId` üzerinden `campaignInfoListProvider`'den ad çözer.
  String _displayWorldLabelFor(Character c, L10n l10n) {
    final infos = ref.read(campaignInfoListProvider).valueOrNull ?? const [];
    final label = c.resolvedWorldName(infos);
    return label.isEmpty ? l10n.charWorldOrphan : label;
  }

  /// EntityCard-style header — square portrait left, big serif red name +
  /// italic subtitle (template · world) + red rule + markdown description +
  /// tags row on the right.
  Widget _entityHeader(DmToolColors palette, Character c, WorldSchema template,
      int effectiveAc) {
    final entity = c.entity;
    // E2: drop synchronous `File.existsSync()` from the build path. The
    // ImageProvider stat-cache + `errorBuilder` already handle the
    // missing-file case without blocking the frame, and the `File`
    // allocation per rebuild is gone.
    final hasImagePath = entity.imagePath.isNotEmpty;
    final l10n = L10n.of(context)!;
    final subtitle =
        '${template.name} · ${_displayWorldLabelFor(c, l10n)}';

    Widget portraitPlaceholder() => Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.person,
                size: 56, color: palette.sidebarLabelSecondary),
            if (!_readOnly) ...[
              const SizedBox(height: 4),
              Text(L10n.of(context)!.charAddPhoto,
                  style: TextStyle(
                      fontSize: 11,
                      color: palette.sidebarLabelSecondary)),
            ],
          ],
        );

    const portraitSize = 200.0;
    final pendingCount = _buildPendingChoices.length;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Stack(
          clipBehavior: Clip.none,
          children: [
            InkWell(
              onTap: _readOnly ? null : _pickPortrait,
              child: Container(
                width: portraitSize,
                height: 260,
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  color: palette.featureCardBg,
                  borderRadius: context.dmRadius(4),
                  border: Border.all(color: palette.featureCardBorder),
                ),
                child: hasImagePath
                    // AssetRefImage: portre `dmt-public://` (ücretsiz Supabase)
                    // ref'i olabilir — ham `File()` bunu çözemez, ikinci
                    // cihazda kırık görünürdü. Resolver local/public/cloud
                    // hepsini çözer + SHA-cache'ler.
                    ? AssetRefImage(
                        ref: AssetRef(entity.imagePath),
                        fit: BoxFit.cover,
                        // Decode on a single axis only — passing both
                        // cacheWidth and cacheHeight stretches the bitmap to
                        // those exact dims, squishing the portrait before
                        // BoxFit.cover can crop it.
                        cacheHeight: cachePxFromLogical(context, 260),
                        placeholder: portraitPlaceholder(),
                        errorWidget: portraitPlaceholder(),
                      )
                    : portraitPlaceholder(),
              ),
            ),
            if (pendingCount > 0)
              Positioned(
                top: 6,
                right: 6,
                child: pendingChoicesBadge(context, pendingCount),
              ),
          ],
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (_readOnly)
                Text(
                  entity.name.isEmpty ? '(Unnamed)' : entity.name,
                  style: TextStyle(
                    fontFamily: palette.headingFont,
                    fontSize: 30,
                    fontWeight: FontWeight.bold,
                    color: palette.srdHeadingRed,
                    letterSpacing: palette.cardHeadingUppercase ? 1.2 : 0,
                    height: 1.1,
                  ),
                )
              else
                TextFormField(
                  key: ValueKey('hdr_name_${c.id}'),
                  initialValue: entity.name,
                  style: TextStyle(
                    fontFamily: palette.headingFont,
                    fontSize: 30,
                    fontWeight: FontWeight.bold,
                    color: palette.srdHeadingRed,
                    letterSpacing: palette.cardHeadingUppercase ? 1.2 : 0,
                    height: 1.1,
                  ),
                  decoration: InputDecoration(
                    hintText: L10n.of(context)!.charNameHint,
                    border: InputBorder.none,
                    isDense: true,
                    filled: false,
                    contentPadding: EdgeInsets.zero,
                  ),
                  onChanged: (v) {
                    // `c` build anındaki kopya; ertelenmiş rebuild'de
                    // eskimiş olabilir — güncel `_working`'den türet.
                    final cur = _working ?? c;
                    _mutate(cur.copyWith(entity: cur.entity.copyWith(name: v)),
                        deferRebuild: true);
                  },
                ),
              const SizedBox(height: 2),
              InkWell(
                onTap: c.worldId == null ? null : () => _openWorld(c),
                child: Text(
                  subtitle,
                  style: TextStyle(
                    fontFamily: palette.headingFont,
                    fontSize: 15,
                    fontStyle: FontStyle.italic,
                    color: palette.srdSubtitle,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              if (palette.cardShowRule)
                Container(height: 1, color: palette.srdRule),
              const SizedBox(height: 10),
              _descArea(palette),
              const SizedBox(height: 10),
              // E5/E6: avoid watching the full entity map for the header.
              // Resolve race/class names via `.select` so the strip only
              // rebuilds when those two specific names flip. RepaintBoundary
              // isolates the strip from descriptor edits above.
              _StatChipsHeader(
                  character: c, palette: palette, effectiveAc: effectiveAc),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _openWorld(Character c) async {
    final worldId = c.worldId;
    if (worldId == null) return;
    final infos = ref.read(campaignInfoListProvider).valueOrNull ?? const [];
    final worldName = c.resolvedWorldName(infos);
    if (worldName.isEmpty) return;
    await _save(silent: true);
    if (!mounted) return;
    final success = await withLoading(
      ref.read(globalLoadingProvider.notifier),
      'open-world-$worldId',
      L10n.of(context)!.loadingOpeningWorld(worldName),
      () => ref.read(activeCampaignProvider.notifier).load(worldId),
    );
    if (!success || !mounted) return;
    context.go('/main');
  }

  Future<void> _pickPortrait() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.image,
      allowMultiple: false,
    );
    final path = result?.files.firstOrNull?.path;
    if (path == null) return;
    final c = _working;
    if (c == null) return;
    final oldRef = c.entity.imagePath;

    // Bulut yüklemesi yok — portre yerel kalır. Dünya karakteriyse
    // `_pushCharacterToMirror` push sırasında bundle eder; paylaşılmayan
    // karakter hiç yüklenmez (media-storage-redesign).
    final newRef = path;
    _mutate(c.copyWith(entity: c.entity.copyWith(imagePath: newRef)));
    await _flushAndPush();

    // Portre değiştiyse eski cloud resmini best-effort sil.
    if (!mounted) return;
    if (ref.read(authProvider) != null) {
      final cleanup = ref.read(entityMediaCleanupServiceProvider);
      // ignore: discarded_futures
      cleanup
          ?.cleanupReplacedRef(oldRef: oldRef, newRef: newRef)
          .catchError(
            (Object e) => debugPrint('portrait cleanup error: $e'),
          );
      // Portre değiştiyse publish edilmiş listing banner'larını da tazele.
      final coverSync = ref.read(marketplaceCoverSyncServiceProvider);
      // ignore: discarded_futures
      coverSync
          ?.syncCover(
            itemType: 'character',
            localId: c.id,
            oldRef: oldRef,
            newRef: newRef,
          )
          .catchError(
            (Object e) => debugPrint('portrait cover sync error: $e'),
          );
    }
  }

  /// Drains the pending debounced write, persists, flushes the cloud
  /// snapshot, and forces the outbox push. Shared by [_saveAndClose] and
  /// [_pickPortrait] so a freshly picked portrait syncs immediately.
  Future<void> _flushAndPush() async {
    // Pending debounced write'ı önce drain et — buffer fire'ı zaten
    // characterListProvider.update() çağırıyor (disk + sync push).
    try {
      await ref
          .read(pendingWriteBufferProvider)
          .flushPrefix('character:${widget.characterId}');
    } catch (_) {/* best-effort */}
    await _save(silent: true);
  }


  static const _hiddenCharacterFieldKeys = <String>{
    'class_levels',
    'class_resources',
  };

  /// EntityCard-style schema render — ungrouped fields under a "Properties"
  /// heading, grouped fields wrapped in a collapsible card per group.
  List<Widget> _renderSchemaFields(DmToolColors palette,
      EntityCategorySchema cat, Character character,
      int effectiveAc, List<String> armorNotes) {
    final fieldsByGroup = <String?, List<FieldSchema>>{};
    for (final f in cat.fields) {
      if (_hiddenCharacterFieldKeys.contains(f.fieldKey)) continue;
      fieldsByGroup.putIfAbsent(f.groupId, () => []).add(f);
    }
    for (final list in fieldsByGroup.values) {
      list.sort((a, b) => a.orderIndex.compareTo(b.orderIndex));
    }
    final groupsInOrder = [...cat.fieldGroups]
      ..sort((a, b) => a.orderIndex.compareTo(b.orderIndex));

    final widgets = <Widget>[];
    final ungrouped = fieldsByGroup[null] ?? const <FieldSchema>[];
    if (ungrouped.isNotEmpty) {
      widgets.add(EntityCardSectionHeading(
          title: L10n.of(context)!.propertiesTitle, palette: palette));
      widgets.add(const SizedBox(height: 8));
      widgets.add(Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: ungrouped
            .map((f) => _fieldTile(f, character, effectiveAc, armorNotes))
            .toList(),
      ));
    }

    for (final g in groupsInOrder) {
      final list = fieldsByGroup[g.groupId] ?? const <FieldSchema>[];
      // "Class Resources" grubunun şema alanı yok; içeriği tamamen
      // resolver'dan türeyen havuz takipçisi. Boş diye atlanmamalı.
      final isClassResources = g.groupId == grpFeatures;
      if (list.isEmpty && !isClassResources) continue;
      if (widgets.isNotEmpty) widgets.add(const SizedBox(height: 16));
      // Identity group splices in the subspecies / ancestry picker right
      // after the species_ref tile so the lineage choice sits next to its
      // parent species (no schema field needed — the resolver already
      // reads `subspecies_id` from PC fields).
      final children = <Widget>[];
      for (final f in list) {
        children.add(_fieldTile(f, character, effectiveAc, armorNotes));
        if (f.fieldKey == 'species_ref') {
          children.add(_subspeciesPickerTile(character));
        }
      }
      if (isClassResources) {
        children.add(_classResourcesTracker(palette, character));
      }
      widgets.add(EntityCardCollapsibleGroupCard(
        group: g.copyWith(name: srdText(context, ContentTranslator.schemaScope, g.name)),
        palette: palette,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: children,
        ),
      ));
    }
    return widgets;
  }

  /// One-shot defensive backfill: if the PC's raw defense ref fields are
  /// empty but the resolver computed grants from race / class / subclass,
  /// copy those resolved ids onto the PC entity. Fixes the common case
  /// where a character was created before PR-A1 landed, or where the
  /// wizard's seed never wrote the fields for some reason. Runs once per
  /// editor lifecycle so manual edits aren't fought.
  void _backfillDefensesFromResolverIfNeeded() {
    if (_grantsBackfilled) return;
    final w = _working;
    if (w == null) return;
    final effective =
        ref.read(effectiveCharacterProvider(w.id));
    if (effective == null) return;
    final fields = w.entity.fields;

    bool isEmptyList(Object? raw) {
      if (raw == null) return true;
      if (raw is List) return raw.isEmpty;
      return false;
    }

    final pairs = <(String, List<String>)>[
      ('resistance_refs', effective.damageResistanceIds),
      ('damage_immunity_refs', effective.damageImmunityIds),
      ('vulnerability_refs', effective.damageVulnerabilityIds),
      ('condition_immunity_refs', effective.conditionImmunityIds),
      ('senses', effective.senseEntityIds),
    ];

    final updated = <String, dynamic>{};
    for (final pair in pairs) {
      final key = pair.$1;
      final resolvedIds = pair.$2;
      if (resolvedIds.isEmpty) continue;
      if (!isEmptyList(fields[key])) continue;
      updated[key] = List<String>.from(resolvedIds);
    }
    _grantsBackfilled = true;
    if (updated.isEmpty) return;
    final nextFields = {...fields, ...updated};
    _working = w.copyWith(entity: w.entity.copyWith(fields: nextFields));
    _scheduleAutoSave();
  }

  /// Render the resolver-derived grant summary (senses, resistances,
  /// immunities, condition immunities, vulnerabilities). Reads from the
  /// `effectiveCharacterProvider` so feat / class-feature auto-grants that
  /// don't land on raw PC ref fields still surface to the player.
  List<Widget> _renderResolvedGrants(
      DmToolColors palette, Character character) {
    final effective =
        ref.watch(effectiveCharacterProvider(character.id));
    if (effective == null) return const [];
    final entities = _readEntitiesFor(character);
    final level = _asInt(character.entity.fields['level'], 1);
    final (extraSkillProfIds, extraToolProfIds) =
        _extraResolvedProficiencies(character, effective, entities);
    return [
      ResolvedGrantsCard(
        effective: effective,
        entities: entities,
        palette: palette,
        characterLevel: level,
        extraSkillProfIds: extraSkillProfIds,
        extraToolProfIds: extraToolProfIds,
      ),
    ];
  }

  /// Sayılabilir sınıf kaynakları — "Class Resources" grubuna gömülür.
  /// Kapasite resolver'dan türetilir, saklanmaz; böylece wizard'la elde
  /// kurulan karakterle paketlenmiş dünyadan gelen karakter aynı satırları
  /// gösterir. Havuz yoksa `SizedBox.shrink()`.
  Widget _classResourcesTracker(DmToolColors palette, Character character) {
    final effective = ref.watch(effectiveCharacterProvider(character.id));
    if (effective == null) return const SizedBox.shrink();
    final (slotsMax, slotsRemaining) = _readSpellSlotsState(character);
    return ClassResourcesTracker(
      effective: effective,
      entities: _readEntitiesFor(character),
      palette: palette,
      poolRemaining: _readGrantedPoolRemaining(character),
      onPoolRemainingChanged: _writeGrantedPoolRemaining,
      spellSlotsMax: slotsMax,
      spellSlotsRemaining: slotsRemaining,
      onSpellSlotsRemainingChanged: _writeSpellSlotsRemaining,
    );
  }

  /// Resolver-granted skill / tool proficiencies that aren't already checked
  /// on the editable proficiency table — i.e. grants from a feat's direct
  /// `proficiency_grant` effect that never wrote back to `skills.rows` /
  /// `tool_proficiencies`. Diffing here keeps the ResolvedGrantsCard from
  /// re-listing the profs the player already sees in the table.
  (List<String>, List<String>) _extraResolvedProficiencies(
    Character character,
    EffectiveCharacter effective,
    Map<String, Entity> entities,
  ) {
    final fields = character.entity.fields;
    // Skill table stores proficiency by skill NAME on each row.
    final profSkillNames = <String>{};
    final skillsRaw = fields['skills'];
    if (skillsRaw is Map && skillsRaw['rows'] is List) {
      for (final row in skillsRaw['rows'] as List) {
        if (row is! Map) continue;
        if (row['proficient'] != true) continue;
        final name = row['name'];
        if (name is String && name.isNotEmpty) profSkillNames.add(name);
      }
    }
    final extraSkills = <String>[
      for (final id in effective.proficiencies.skillIds)
        if (entities[id]?.name case final n?
            when n.isNotEmpty && !profSkillNames.contains(n))
          id,
    ];
    // Tool proficiencies are stored as a flat id list.
    final toolRaw = fields['tool_proficiencies'];
    final profToolIds = toolRaw is List ? toolRaw.whereType<String>().toSet() : const <String>{};
    final extraTools = <String>[
      for (final id in effective.proficiencies.toolIds)
        if (!profToolIds.contains(id)) id,
    ];
    return (extraSkills, extraTools);
  }

  /// Reads the PC's `spell_slots` field into (max, remaining) maps. Returns
  /// `(null, null)` when the field is missing or malformed so the Font of
  /// Magic conversion button stays hidden for non-casters.
  (Map<int, int>?, Map<int, int>?) _readSpellSlotsState(Character character) {
    final raw = character.entity.fields['spell_slots'];
    if (raw is! Map) return (null, null);
    Map<int, int>? readSide(Object? side) {
      if (side is! Map) return null;
      final out = <int, int>{};
      side.forEach((k, v) {
        final ki = k is int ? k : int.tryParse('$k');
        if (ki == null) return;
        final vi = v is int ? v : int.tryParse('$v');
        if (vi == null) return;
        out[ki] = vi;
      });
      return out.isEmpty ? null : out;
    }

    return (readSide(raw['max']), readSide(raw['remaining']));
  }

  void _writeSpellSlotsRemaining(Map<int, int> nextRemaining) {
    final w = _working;
    if (w == null) return;
    final fields = Map<String, dynamic>.from(w.entity.fields);
    final raw = fields['spell_slots'];
    final maxOut = <String, int>{};
    if (raw is Map && raw['max'] is Map) {
      (raw['max'] as Map).forEach((k, v) {
        if (v is int) maxOut[k.toString()] = v;
      });
    }
    final remOut = <String, int>{
      for (final e in nextRemaining.entries) e.key.toString(): e.value,
    };
    fields['spell_slots'] = {'max': maxOut, 'remaining': remOut};
    setState(() {
      _working = w.copyWith(entity: w.entity.copyWith(fields: fields));
    });
    _scheduleAutoSave();
  }

  Map<String, int> _readGrantedPoolRemaining(Character character) {
    final raw = character.entity.fields['granted_pool_uses_remaining'];
    if (raw is! Map) return const {};
    final out = <String, int>{};
    raw.forEach((k, v) {
      if (k is! String) return;
      if (v is int) {
        out[k] = v;
      } else if (v is String) {
        final n = int.tryParse(v);
        if (n != null) out[k] = n;
      }
    });
    return out;
  }

  void _writeGrantedPoolRemaining(Map<String, int> next) {
    final w = _working;
    if (w == null) return;
    final fields = Map<String, dynamic>.from(w.entity.fields);
    if (next.isEmpty) {
      fields.remove('granted_pool_uses_remaining');
    } else {
      fields['granted_pool_uses_remaining'] = next;
    }
    setState(() {
      _working = w.copyWith(entity: w.entity.copyWith(fields: fields));
    });
    _scheduleAutoSave();
  }

  /// Pending level-up decisions that should attach a `!` badge to the
  /// given schema field's tile. Returns an empty list when the character
  /// has no pending decisions matching that field key.
  List<PendingChoice> _pendingChoicesForField(
      Character character, String fieldKey) {
    // Yalnız `_fieldTile` içinden, yani build sırasında çağrılıyor:
    // `_buildCardBody` aynı listeyi build başında bir kez parse ediyor.
    // Alan başına yeniden parse etmek ~20×/build boşa işti.
    final list = _buildPendingChoices;
    if (list.isEmpty) return const [];
    return list
        .where((p) =>
            !p.dismissed &&
            pendingChoiceFieldHints(p.kind).contains(fieldKey))
        .toList();
  }

  Future<void> _resolvePendingChoice(
      Character character, PendingChoice choice) async {
    final entities = _readEntitiesFor(character);

    final abilityScores = <String, int>{};
    final statBlock = character.entity.fields['stat_block'];
    final statBlockMap =
        statBlock is Map ? Map<String, dynamic>.from(statBlock) : null;
    for (final k in const ['STR', 'DEX', 'CON', 'INT', 'WIS', 'CHA']) {
      final lower = k.toLowerCase();
      final v = character.entity.fields[lower] ??
          character.entity.fields[k] ??
          statBlockMap?[k] ??
          statBlockMap?[lower];
      abilityScores[k] = _asInt(v, 10).clamp(1, 30);
    }

    final existingFeatIds = <String>{};
    final rawFeats = character.entity.fields['feat_ids'];
    if (rawFeats is List) {
      for (final id in rawFeats) {
        if (id is String && id.isNotEmpty) existingFeatIds.add(id);
      }
    }
    final existingSpellIds = <String>{};
    void collectSpells(Object? raw) {
      if (raw is List) {
        for (final id in raw) {
          if (id is String && id.isNotEmpty) existingSpellIds.add(id);
        }
      }
    }
    collectSpells(character.entity.fields['spells_known']);
    collectSpells(character.entity.fields['prepared_spells']);

    final existingSkillNames = <String>{};
    final expertiseSkillNames = <String>{};
    final rawSkills = character.entity.fields['skills'];
    if (rawSkills is Map) {
      final rows = rawSkills['rows'];
      if (rows is List) {
        for (final row in rows) {
          if (row is! Map) continue;
          final isExp = row['expertise'] == true;
          if (row['proficient'] == true || isExp) {
            final n = row['name'];
            if (n is String && n.isNotEmpty) {
              existingSkillNames.add(n);
              if (isExp) expertiseSkillNames.add(n);
            }
          }
        }
      }
    }

    final existingToolIds = <String>{};
    final rawTools = character.entity.fields['tool_proficiencies'];
    if (rawTools is List) {
      for (final id in rawTools) {
        if (id is String && id.isNotEmpty) existingToolIds.add(id);
      }
    }
    final existingLanguageIds = <String>{};
    for (final key in const ['language_refs', 'languages']) {
      final raw = character.entity.fields[key];
      if (raw is List) {
        for (final id in raw) {
          if (id is String && id.isNotEmpty) existingLanguageIds.add(id);
        }
      }
    }
    final featChoices = <String, String>{};
    final rawFeatChoices = character.entity.fields['feat_choices'];
    if (rawFeatChoices is Map) {
      for (final entry in rawFeatChoices.entries) {
        final k = entry.key.toString();
        final v = entry.value;
        if (v is String) featChoices[k] = v;
      }
    }

    // Typed feat-prerequisite context (B1: prereq_clauses). Resolve the live
    // working copy so feat eligibility reflects current proficiencies +
    // spellcasting, not just ability scores.
    final resolved = CharacterResolver.resolve(
      character,
      entities,
      config: ref.read(ruleConfigProvider),
    );
    String? lowerName(String id) => entities[id]?.name.toLowerCase();
    final proficientArmorCategories = resolved.proficiencies.armorCategoryIds
        .map(lowerName)
        .whereType<String>()
        .toSet();
    final proficientWeaponClasses = resolved.proficiencies.weaponCategoryIds
        .map(lowerName)
        .whereType<String>()
        .toSet();
    final hasSpellcasting = resolved.grantedSpellIds.isNotEmpty ||
        resolved.grantedCantripIds.isNotEmpty ||
        existingSpellIds.isNotEmpty ||
        resolved.classLevels.keys.any((cid) {
          final ck = entities[cid]?.fields['caster_kind'];
          return ck is String && ck.isNotEmpty && ck.toLowerCase() != 'none';
        });

    final resolution = await showPendingChoiceResolver(
      context,
      choice: choice,
      entities: entities,
      abilityScores: abilityScores,
      existingFeatIds: existingFeatIds,
      existingSpellIds: existingSpellIds,
      existingSkillNames: existingSkillNames,
      expertiseSkillNames: expertiseSkillNames,
      existingToolIds: existingToolIds,
      existingLanguageIds: existingLanguageIds,
      featChoices: featChoices,
      hasSpellcasting: hasSpellcasting,
      proficientArmorCategories: proficientArmorCategories,
      proficientWeaponClasses: proficientWeaponClasses,
    );
    if (!mounted || resolution == null) return;

    _applyPendingResolution(character, choice, resolution);
  }

  void _applyPendingResolution(
    Character character,
    PendingChoice choice,
    PendingChoiceResolution resolution,
  ) {
    final updated = Map<String, dynamic>.from(character.entity.fields);

    // Ability bumps — write to per-ability keys + stat_block (when present).
    final bumps = resolution.abilityBumps;
    if (bumps.isNotEmpty) {
      final statBlock = updated['stat_block'];
      final nextStat = statBlock is Map
          ? Map<String, dynamic>.from(statBlock)
          : null;
      for (final entry in bumps.entries) {
        final code = entry.key;
        final lower = code.toLowerCase();
        if (updated.containsKey(lower)) {
          updated[lower] = _asInt(updated[lower]) + entry.value;
        } else if (updated.containsKey(code)) {
          updated[code] = _asInt(updated[code]) + entry.value;
        } else {
          updated[lower] = (_asInt(updated[lower], 10)) + entry.value;
        }
        if (nextStat != null) {
          final at = nextStat[code] ?? nextStat[lower];
          if (at != null) {
            if (nextStat.containsKey(code)) {
              nextStat[code] = _asInt(at) + entry.value;
            } else {
              nextStat[lower] = _asInt(at) + entry.value;
            }
          }
        }
      }
      if (nextStat != null) updated['stat_block'] = nextStat;

      if (choice.kind == PendingChoiceKind.featAsi &&
          choice.sourceEntityId != null &&
          choice.sourceEntityId!.isNotEmpty) {
        // Record the exact feat-ASI pick (`{featId: {ABBR: amount}}`) so the
        // resolver applies it verbatim instead of its first-option heuristic.
        // Kept alongside the raw writes above, which remain the legacy-char
        // fallback; the two display paths are mutually exclusive on
        // `hasBaseAbilities`, so there is no double-count.
        final raw = updated['feat_asi_choices'];
        final map =
            raw is Map ? Map<String, dynamic>.from(raw) : <String, dynamic>{};
        final fid = choice.sourceEntityId!;
        final prev = map[fid];
        final rec =
            prev is Map ? Map<String, dynamic>.from(prev) : <String, dynamic>{};
        for (final entry in bumps.entries) {
          rec[entry.key.toUpperCase()] = entry.value;
        }
        map[fid] = rec;
        updated['feat_asi_choices'] = map;
      } else if (choice.kind != PendingChoiceKind.featAsi) {
        // Plain ASI (non-feat): fold into `base_abilities` too — the resolver's
        // sole ability base — but only when it is already populated, so we
        // never seed a partial map on a legacy character (which displays via
        // the raw stat_block fallback and would otherwise default the rest to
        // 10). Plain ASI is not a resolver effect, so this is applied once.
        final baseRaw = updated['base_abilities'];
        if (baseRaw is Map && baseRaw.isNotEmpty) {
          final base = Map<String, dynamic>.from(baseRaw);
          for (final entry in bumps.entries) {
            final abbr = entry.key.toUpperCase();
            base[abbr] = _asInt(base[abbr], 10) + entry.value;
          }
          updated['base_abilities'] = base;
        }
      }
    }

    // Feat — append to feat_ids + visible feats list, then queue the feat's
    // follow-on picks (skill / expertise / ASI / choice_group) via the shared
    // `seedFeatFollowOns` helper so level-up and manual-add never drift.
    final featId = resolution.featId;
    final featFollowOns = <PendingChoice>[];
    if (featId != null && featId.isNotEmpty) {
      final list = updated['feat_ids'];
      final next = list is List
          ? List<String>.from(list.whereType<String>())
          : <String>[];
      if (!next.contains(featId)) next.add(featId);
      updated['feat_ids'] = next;

      final featsRaw = updated['feats'];
      final featsList = featsRaw is List
          ? List<dynamic>.from(featsRaw)
          : <dynamic>[];
      final shown = featsList.any((row) {
        if (row is String) return row == featId;
        if (row is Map) return row['id'] == featId;
        return false;
      });
      if (!shown) featsList.add(featId);
      updated['feats'] = featsList;

      final featEntity = _readEntitiesFor(character)[featId];
      if (featEntity != null) {
        final existingFc = <String, String>{};
        final fcRaw = updated['feat_choices'];
        if (fcRaw is Map) {
          fcRaw.forEach((k, v) {
            if (k is String) existingFc[k] = v?.toString() ?? '';
          });
        }
        // Idempotency: don't re-queue a featChoice / featAsi pending that
        // already exists for this (feat, group).
        final existingKeys = _existingFollowOnKeys(updated['pending_choices']);
        for (final p in seedFeatFollowOns(
          feat: featEntity,
          level: choice.level,
          classId: choice.classId,
          classLabel: choice.classLabel,
          existingFeatChoices: existingFc,
        )) {
          final key = _followOnKey(p);
          if (key != null && existingKeys.contains(key)) continue;
          if (key != null) existingKeys.add(key);
          featFollowOns.add(p);
        }
      }
    }

    // Spell ids — append to spells_known. Existing rows may be either
    // plain ID strings or `{id, prepared, …}` maps (the spells field
    // widget round-trips the richer shape). Preserve every prior entry as
    // its original type, then append any new ids whose id isn't already
    // represented. Previously we did `List<String>.from(whereType<String>())`
    // which silently dropped all Map rows — the user's "level-up spells
    // wiped my prepared list" regression.
    if (resolution.spellIds.isNotEmpty) {
      final list = updated['spells_known'];
      final next = <dynamic>[];
      final existingIds = <String>{};
      if (list is List) {
        for (final row in list) {
          next.add(row);
          if (row is String) {
            existingIds.add(row);
          } else if (row is Map) {
            final id = row['id'];
            if (id is String) existingIds.add(id);
          }
        }
      }
      for (final id in resolution.spellIds) {
        if (id.isEmpty || existingIds.contains(id)) continue;
        next.add(id);
        existingIds.add(id);
      }
      updated['spells_known'] = next;
    }

    // Subclass id — append to subclass_refs (multiclass supports many
    // entries; pick keeps prior subclasses for other classes intact).
    final subId = resolution.subclassId;
    PendingChoice? followOnSkillPick;
    if (subId != null && subId.isNotEmpty) {
      final list = updated['subclass_refs'];
      final next = list is List
          ? List<String>.from(list.whereType<String>())
          : <String>[];
      if (!next.contains(subId)) next.add(subId);
      updated['subclass_refs'] = next;
      // Bonus Proficiencies surface: if the chosen subclass declares
      // `bonus_skill_pick_count`, queue a follow-on skillProficiency choice
      // so the player picks the N skills the feature promises (Lore L3).
      final ents = _readEntitiesFor(character);
      final subEntity = ents[subId];
      final pickCount = _asInt(subEntity?.fields['bonus_skill_pick_count']);
      if (pickCount > 0) {
        followOnSkillPick = newPendingChoice(
          kind: PendingChoiceKind.skillProficiency,
          level: choice.level,
          classId: choice.classId,
          classLabel: choice.classLabel,
          count: pickCount,
        );
      }
    }

    // Weapon mastery ids — append to weapon_masteries.
    if (resolution.weaponMasteryIds.isNotEmpty) {
      final list = updated['weapon_masteries'];
      final next = list is List
          ? List<String>.from(list.whereType<String>())
          : <String>[];
      for (final id in resolution.weaponMasteryIds) {
        if (id.isEmpty) continue;
        if (!next.contains(id)) next.add(id);
      }
      updated['weapon_masteries'] = next;
    }

    // Skill ids — flip `skills.rows[i].proficient` to true for each picked
    // skill, looked up by skill entity name against the row's `name`.
    if (resolution.skillIds.isNotEmpty ||
        resolution.expertiseSkillIds.isNotEmpty) {
      final ents = _readEntitiesFor(character);
      final profNames = <String>{
        for (final id in resolution.skillIds) ?ents[id]?.name,
      }..removeWhere((n) => n.isEmpty);
      final expNames = <String>{
        for (final id in resolution.expertiseSkillIds) ?ents[id]?.name,
      }..removeWhere((n) => n.isEmpty);
      if (profNames.isNotEmpty || expNames.isNotEmpty) {
        final skillsRaw = updated['skills'];
        final skills =
            skillsRaw is Map ? Map<String, dynamic>.from(skillsRaw) : <String, dynamic>{};
        final rowsRaw = skills['rows'];
        final rows = rowsRaw is List
            ? List<dynamic>.from(rowsRaw)
            : <dynamic>[];
        for (var i = 0; i < rows.length; i++) {
          final row = rows[i];
          if (row is! Map) continue;
          final name = row['name'];
          if (name is! String) continue;
          final hitProf = profNames.contains(name);
          final hitExp = expNames.contains(name);
          if (!hitProf && !hitExp) continue;
          final next = Map<String, dynamic>.from(row);
          if (hitProf) next['proficient'] = true;
          if (hitExp) {
            next['proficient'] = true;
            next['expertise'] = true;
          }
          rows[i] = next;
        }
        skills['rows'] = rows;
        updated['skills'] = skills;
      }
    }

    // Tool proficiency ids — append to tool_proficiencies.
    if (resolution.toolIds.isNotEmpty) {
      final list = updated['tool_proficiencies'];
      final next = list is List
          ? List<String>.from(list.whereType<String>())
          : <String>[];
      for (final id in resolution.toolIds) {
        if (id.isEmpty) continue;
        if (!next.contains(id)) next.add(id);
      }
      updated['tool_proficiencies'] = next;
    }

    // Language ids — append to language_refs / languages (whichever the
    // schema exposes; both are mirrored for the few templates that use the
    // legacy key).
    if (resolution.languageIds.isNotEmpty) {
      for (final key in const ['language_refs', 'languages']) {
        final list = updated[key];
        if (list == null && key == 'languages') continue;
        final next = list is List
            ? List<String>.from(list.whereType<String>())
            : <String>[];
        for (final id in resolution.languageIds) {
          if (id.isEmpty) continue;
          if (!next.contains(id)) next.add(id);
        }
        updated[key] = next;
      }
    }

    // Cantrip ids — write to spells_known (prepared=true, source=auto).
    // Mirrors the wizard's commit-time `add(... prepared: true)` path so the
    // editor renders the feat-granted cantrips alongside class cantrips.
    if (resolution.cantripIds.isNotEmpty) {
      final list = updated['spells_known'];
      final next = <dynamic>[];
      final seenIds = <String>{};
      if (list is List) {
        for (final row in list) {
          next.add(row);
          if (row is String) {
            seenIds.add(row);
          } else if (row is Map) {
            final id = row['id'];
            if (id is String) seenIds.add(id);
          }
        }
      }
      for (final id in resolution.cantripIds) {
        if (id.isEmpty || seenIds.contains(id)) continue;
        next.add({'id': id, 'equipped': true, 'source': 'auto'});
        seenIds.add(id);
      }
      updated['spells_known'] = next;
    }

    // feat_choices map — persist a feat sub-pick (Magic Initiate's class
    // list, cantrips, level-1 spell, etc.). Merge with any existing picks
    // since featChoice resolutions can fire on top of partial wizard state.
    final fcKey = resolution.featChoiceKey;
    if (fcKey != null && fcKey.isNotEmpty) {
      final raw = updated['feat_choices'];
      final map = raw is Map
          ? Map<String, dynamic>.from(raw)
          : <String, dynamic>{};
      map[fcKey] = resolution.featChoiceValue ?? '';
      updated['feat_choices'] = map;
    }

    // Save-throw ability picks (Resilient via featAsi). Match on row's
    // `ability` field (full name) — translate abbrevs to long names.
    if (resolution.saveProfAbilityAbbrevs.isNotEmpty) {
      const abbrevToName = <String, String>{
        'STR': 'Strength',
        'DEX': 'Dexterity',
        'CON': 'Constitution',
        'INT': 'Intelligence',
        'WIS': 'Wisdom',
        'CHA': 'Charisma',
      };
      final pickedNames = <String>{
        for (final a in resolution.saveProfAbilityAbbrevs)
          ?abbrevToName[a],
      };
      final savesRaw = updated['saving_throws'];
      final saves = savesRaw is Map
          ? Map<String, dynamic>.from(savesRaw)
          : <String, dynamic>{};
      final rowsRaw = saves['rows'];
      final rows = rowsRaw is List ? List<dynamic>.from(rowsRaw) : <dynamic>[];
      for (var i = 0; i < rows.length; i++) {
        final row = rows[i];
        if (row is! Map) continue;
        final ability = row['ability'];
        if (ability is! String) continue;
        if (!pickedNames.contains(ability)) continue;
        final next = Map<String, dynamic>.from(row);
        next['proficient'] = true;
        rows[i] = next;
      }
      saves['rows'] = rows;
      updated['saving_throws'] = saves;
    }

    _removePendingFromMap(updated, choice.id);
    final followOns = <PendingChoice>[
      ?followOnSkillPick,
      ...featFollowOns,
    ];
    if (followOns.isNotEmpty) {
      final raw = updated['pending_choices'];
      final next = raw is List
          ? List<Map<String, dynamic>>.from(
              raw.whereType<Map>().map((m) => Map<String, dynamic>.from(m)))
          : <Map<String, dynamic>>[];
      for (final p in followOns) {
        next.add(p.toMap());
      }
      updated['pending_choices'] = next;
    }
    _mutate(character.copyWith(
      entity: character.entity.copyWith(fields: updated),
    ));
  }

  /// Dedup keys for follow-on pendings that carry a `source_entity_id`
  /// (`featChoice`, `featAsi`). Skill / expertise pendings have no source and
  /// are intentionally excluded so distinct feats don't collide.
  Set<String> _existingFollowOnKeys(Object? pendingRaw) {
    final out = <String>{};
    if (pendingRaw is List) {
      for (final p in pendingRaw) {
        if (p is! Map) continue;
        final src = p['source_entity_id'];
        if (src is! String || src.isEmpty) continue;
        out.add('${p['kind']}|$src|${p['feature_name'] ?? ''}');
      }
    }
    return out;
  }

  String? _followOnKey(PendingChoice p) {
    final src = p.sourceEntityId;
    if (src == null || src.isEmpty) return null;
    return '${p.kind.wire}|$src|${p.featureName ?? ''}';
  }

  /// Manual edit of the Feats relation field. Mirrors `feats` → `feat_ids`
  /// (the resolver reads only `feat_ids`), seeds the same follow-on pendings a
  /// level-up feat pick would, and prunes recorded picks / pendings for any
  /// removed feat so no ghost bonuses linger.
  void _applyManualFeatsChange(
    Character character,
    Object? newValue,
    Map<String, Entity> entities,
  ) {
    final updated = Map<String, dynamic>.from(character.entity.fields);
    updated['feats'] = newValue;

    final newIds = <String>[];
    if (newValue is List) {
      for (final row in newValue) {
        if (row is String && row.isNotEmpty) {
          if (!newIds.contains(row)) newIds.add(row);
        } else if (row is Map) {
          final id = row['id'];
          if (id is String && id.isNotEmpty && !newIds.contains(id)) {
            newIds.add(id);
          }
        }
      }
    }
    final prevIds = <String>{};
    final prevRaw = character.entity.fields['feat_ids'];
    if (prevRaw is List) prevIds.addAll(prevRaw.whereType<String>());
    updated['feat_ids'] = newIds;

    final addedIds = newIds.where((id) => !prevIds.contains(id)).toList();
    final removedIds = prevIds.where((id) => !newIds.contains(id)).toList();

    if (removedIds.isNotEmpty) {
      final fac = updated['feat_asi_choices'];
      if (fac is Map) {
        final m = Map<String, dynamic>.from(fac);
        for (final id in removedIds) {
          m.remove(id);
        }
        if (m.isEmpty) {
          updated.remove('feat_asi_choices');
        } else {
          updated['feat_asi_choices'] = m;
        }
      }
      final fc = updated['feat_choices'];
      if (fc is Map) {
        final m = Map<String, dynamic>.from(fc);
        m.removeWhere((k, _) =>
            removedIds.any((id) => k == id || k.startsWith('$id:')));
        if (m.isEmpty) {
          updated.remove('feat_choices');
        } else {
          updated['feat_choices'] = m;
        }
      }
      final pcRaw = updated['pending_choices'];
      if (pcRaw is List) {
        final kept = <Map<String, dynamic>>[];
        for (final p in pcRaw) {
          if (p is! Map) continue;
          final src = p['source_entity_id'];
          if (src is String && removedIds.contains(src)) continue;
          kept.add(Map<String, dynamic>.from(p));
        }
        if (kept.isEmpty) {
          updated.remove('pending_choices');
        } else {
          updated['pending_choices'] = kept;
        }
      }
    }

    if (addedIds.isNotEmpty) {
      final level = _asInt(updated['level'], 1);
      final existingFc = <String, String>{};
      final fcRaw = updated['feat_choices'];
      if (fcRaw is Map) {
        fcRaw.forEach((k, v) {
          if (k is String) existingFc[k] = v?.toString() ?? '';
        });
      }
      final existingKeys = _existingFollowOnKeys(updated['pending_choices']);
      final seeded = <PendingChoice>[];
      for (final id in addedIds) {
        final feat = entities[id];
        if (feat == null) continue;
        for (final p in seedFeatFollowOns(
          feat: feat,
          level: level,
          existingFeatChoices: existingFc,
        )) {
          final key = _followOnKey(p);
          if (key != null && existingKeys.contains(key)) continue;
          if (key != null) existingKeys.add(key);
          seeded.add(p);
        }
      }
      if (seeded.isNotEmpty) {
        final pcRaw = updated['pending_choices'];
        final next = pcRaw is List
            ? List<Map<String, dynamic>>.from(
                pcRaw.whereType<Map>().map((m) => Map<String, dynamic>.from(m)))
            : <Map<String, dynamic>>[];
        for (final p in seeded) {
          next.add(p.toMap());
        }
        updated['pending_choices'] = next;
      }
    }

    _mutate(character.copyWith(
      entity: character.entity.copyWith(fields: updated),
    ));
  }

  void _removePendingChoice(Character character, String id) {
    // Soft-dismiss instead of removing entirely. The Upgrades panel still
    // surfaces dismissed pendings with a Restore action, per the user's
    // request that "if I dismiss an upgrade it should still continue to
    // appear in this section". `_dropPendingChoice` is the hard-delete
    // variant used by the resolver after a pick is committed.
    final updated = Map<String, dynamic>.from(character.entity.fields);
    _setPendingDismissedInMap(updated, id, true);
    _mutate(character.copyWith(
      entity: character.entity.copyWith(fields: updated),
    ));
  }

  void _setPendingDismissedInMap(
      Map<String, dynamic> fields, String id, bool dismissed) {
    final raw = fields['pending_choices'];
    if (raw is! List) return;
    final next = <Map<String, dynamic>>[];
    for (final entry in raw) {
      if (entry is! Map) continue;
      final m = Map<String, dynamic>.from(entry);
      if (m['id'] == id) {
        if (dismissed) {
          m['dismissed'] = true;
        } else {
          m.remove('dismissed');
        }
      }
      next.add(m);
    }
    fields['pending_choices'] = next;
  }

  void _removePendingFromMap(Map<String, dynamic> fields, String id) {
    final raw = fields['pending_choices'];
    if (raw is! List) return;
    final next = <Map<String, dynamic>>[];
    for (final entry in raw) {
      if (entry is! Map) continue;
      if (entry['id'] == id) continue;
      next.add(Map<String, dynamic>.from(entry));
    }
    if (next.isEmpty) {
      fields.remove('pending_choices');
    } else {
      fields['pending_choices'] = next;
    }
  }

  /// Render a level-up progression table when the character has both a
  /// class and a subclass resolved in the active campaign. Returns empty
  /// list otherwise (no header so the rest of the layout is unaffected).
  List<Widget> _renderLevelUpTable(DmToolColors palette, Character character) {
    final entities = _readEntitiesFor(character);
    if (entities.isEmpty) return const [];
    final fields = character.entity.fields;

    String? firstId(Iterable<String> keys) {
      for (final k in keys) {
        final v = fields[k];
        if (v is String && v.isNotEmpty) return v;
        if (v is List) {
          final s = v.whereType<String>().firstWhere(
                (e) => e.isNotEmpty,
                orElse: () => '',
              );
          if (s.isNotEmpty) return s;
        }
      }
      return null;
    }

    final classId = firstId(const ['class_refs', 'class_']);
    final subclassId = firstId(const ['subclass_refs', 'subclass_id']);
    final classEntity = classId == null ? null : entities[classId];
    final subclassEntity = subclassId == null ? null : entities[subclassId];
    if (classEntity == null || subclassEntity == null) return const [];

    final level = fields['level'] is int ? fields['level'] as int : null;
    return [
      const SizedBox(height: 16),
      EntityCardSectionHeading(title: L10n.of(context)!.levelUpTableTitle, palette: palette),
      const SizedBox(height: 8),
      // Collapsed by default — reference detail, kept consistent with the
      // wizard's subclass step.
      ExpandableSection(
        collapsedLabel: L10n.of(context)!.levelTableShow,
        expandedLabel: L10n.of(context)!.levelTableHide,
        child: Padding(
          padding: const EdgeInsets.only(top: 8),
          child: ClassLevelUpTable(
            classEntity: classEntity,
            subclassEntity: subclassEntity,
            currentLevel: level,
          ),
        ),
      ),
    ];
  }

  /// Inline picker rendered in the Identity group right after `species_ref`.
  /// Surfaces the chosen species's `subspecies_options` as a dropdown so
  /// the player can flip between lineages (Drow / High Elf / Wood Elf,
  /// Hill / Mountain Dwarf, …) without leaving the editor. Returns an
  /// empty box when no species is picked or the species ships no
  /// subspecies rows.
  Widget _subspeciesPickerTile(Character character) {
    final entities = _readEntitiesFor(character);
    final ids = characterRaceClassIds(character, entities);
    final raceId = ids.raceId;
    if (raceId == null) return const SizedBox.shrink();
    final species = entities[raceId];
    if (species == null) return const SizedBox.shrink();

    // Choices: first-class `subspecies` entities linked via parent_species_ref
    // (value = entity id), plus any legacy nested `subspecies_options` rows not
    // already represented (value = option name).
    final choices = <({String value, String label})>[];
    final seenNames = <String>{};
    for (final e in entities.values) {
      if (e.categorySlug != 'subspecies') continue;
      if (resolveEntityRef(e.fields['parent_species_ref'], entities) != raceId) {
        continue;
      }
      choices.add((value: e.id, label: srdName(context, e)));
      seenNames.add(e.name);
    }
    final raw = species.fields['subspecies_options'];
    if (raw is List) {
      for (final r in raw) {
        if (r is! Map) continue;
        final n = r['name'];
        if (n is String && n.isNotEmpty && !seenNames.contains(n)) {
          choices.add((value: n, label: srdText(context, 'species', n)));
          seenNames.add(n);
        }
      }
    }
    if (choices.isEmpty) return const SizedBox.shrink();
    choices.sort(
        (a, b) => a.label.toLowerCase().compareTo(b.label.toLowerCase()));

    final current = character.entity.fields['subspecies_id'];
    var currentStr = current is String && current.isNotEmpty ? current : null;
    // Migrate a legacy stored value (option / legacy name) to the matching
    // entity id so the dropdown preselects it.
    if (currentStr != null && !choices.any((c) => c.value == currentStr)) {
      for (final e in entities.values) {
        if (e.categorySlug != 'subspecies') continue;
        if (resolveEntityRef(e.fields['parent_species_ref'], entities) !=
            raceId) {
          continue;
        }
        if (e.name == currentStr ||
            e.fields['legacy_subspecies_key']?.toString() == currentStr) {
          currentStr = e.id;
          break;
        }
      }
    }
    String? currentLabel;
    if (currentStr != null) {
      currentLabel = currentStr;
      for (final c in choices) {
        if (c.value == currentStr) {
          currentLabel = c.label;
          break;
        }
      }
    }
    final palette = Theme.of(context).extension<DmToolColors>();
    // Seçili değer gerçek bir subspecies kartıysa satır tıklanabilir olsun —
    // legacy `subspecies_options` adları düz metin kalır (açılacak kart yok).
    final linkId = currentStr != null && entities.containsKey(currentStr)
        ? currentStr
        : null;

    final value = _readOnly
                ? EntityLink(
                    targetId: linkId,
                    ref: ref,
                    entities: entities,
                    child: Text(
                      currentLabel ?? '—',
                      style: TextStyle(
                        fontSize: 13,
                        color: palette?.srdInk ??
                            Theme.of(context).colorScheme.onSurface,
                        decoration:
                            linkId == null ? null : TextDecoration.underline,
                        decorationStyle: TextDecorationStyle.dotted,
                      ),
                    ),
                  )
                : DropdownButtonFormField<String?>(
                    initialValue: choices.any((c) => c.value == currentStr)
                        ? currentStr
                        : null,
                    isDense: true,
                    isExpanded: true,
                    iconSize: 18,
                    decoration: const InputDecoration(
                      isDense: true,
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 4,
                      ),
                    ),
                    items: <DropdownMenuItem<String?>>[
                      DropdownMenuItem<String?>(
                        value: null,
                        child:
                            Text(L10n.of(context)!.charNoneParen, overflow: TextOverflow.ellipsis),
                      ),
                      for (final c in choices)
                        DropdownMenuItem<String?>(
                          value: c.value,
                          child:
                              Text(c.label, overflow: TextOverflow.ellipsis),
                        ),
                    ],
                    onChanged: (v) {
                      final updatedFields = {
                        ...character.entity.fields,
                        'subspecies_id': v ?? '',
                      };
                      final next = character.copyWith(
                        entity: character.entity
                            .copyWith(fields: updatedFields),
                      );
                      _mutate(next);
                    },
                  );
    if (palette != null && palette.isStyled) {
      return LabeledFieldRow(
        label: L10n.of(context)!.charAncestryLabel,
        child: value,
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          SizedBox(
            width: 140,
            child: Padding(
              padding: const EdgeInsets.only(right: 8, top: 1),
              child: Text(
                L10n.of(context)!.charAncestryLabel,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: palette?.srdInk ??
                      Theme.of(context).colorScheme.onSurface,
                ),
              ),
            ),
          ),
          Expanded(child: value),
          if (!_readOnly && linkId != null)
            IconButton(
              icon: const Icon(Icons.open_in_new, size: 16),
              tooltip: currentLabel,
              visualDensity: VisualDensity.compact,
              onPressed: () => navigateToEntity(ref, linkId),
            ),
        ],
      ),
    );
  }

  Widget _fieldTile(FieldSchema f, Character character, int effectiveAc,
      List<String> armorNotes) {
    final value = character.entity.fields[f.fieldKey];
    // Resolve relation refs against the active campaign (world-bound
    // character) or the bundled SRD map (worldless character). Either
    // path returns a non-null map so feat / class / race chips render.
    final entities = _readEntitiesFor(character);

    // Combat-stats grid: feed the derived `level` (root field, kept current
    // by level-up) and `ac` (resolver: equipped armor + Dex + shield) so
    // those cells track live values instead of stale manual entries.
    // Resolve against the in-editor working copy directly — the
    // `effectiveCharacterProvider` only sees the persisted character, so it
    // lags behind unsaved inventory equip toggles.
    int? combatStatsLevel;
    int? combatStatsAc;
    List<String> combatStatsArmorNotes = const [];
    if (f.fieldType == FieldType.combatStats) {
      final rawLevel = character.entity.fields['level'];
      combatStatsLevel = rawLevel is int
          ? rawLevel
          : (rawLevel is String ? int.tryParse(rawLevel) : null);
      // UI-1: AC + armour notes resolved ONCE in _buildCardBody and passed in,
      // instead of re-running the full resolver here per build.
      combatStatsAc = effectiveAc;
      combatStatsArmorNotes = armorNotes;
    }

    final tile = FieldWidgetFactory.create(
      // SRD içerik çevirisi: yalnızca etiket; değer düzenlenebilir, İngilizce.
      schema: ref.read(contentTranslatorProvider).field(f),
      value: value,
      entityName: character.entity.name,
      readOnly: _readOnly,
      onChanged: (v) {
        // Manual edit of the Feats relation field needs the same mechanical
        // follow-up the level-up path does (mirror feat_ids + seed pendings),
        // else manually-added feats never reach the resolver.
        if (f.fieldKey == 'feats') {
          _applyManualFeatsChange(character, v, entities);
          return;
        }
        final updatedFields = {
          ...character.entity.fields,
          f.fieldKey: v,
        };
        // Manual hp/max_hp edit in the combat_stats grid: keep the top-level
        // mirror in step (see _writeHp) so stat chips and _readHp agree.
        // Empty (mid-typing) cells leave the mirror alone.
        if (f.fieldKey == 'combat_stats' && v is Map) {
          for (final k in const ['hp', 'max_hp']) {
            final n = int.tryParse('${v[k] ?? ''}');
            if (n != null) updatedFields[k] = n;
          }
        }
        final nextCharacter = character.copyWith(
          entity: character.entity.copyWith(fields: updatedFields),
        );
        _mutate(nextCharacter);
        if (f.fieldKey == 'level') {
          _maybeRunLevelUp(
            from: value,
            to: v,
            base: nextCharacter,
            entities: entities,
          );
        }
      },
      onPatchFields: (patch) {
        final updatedFields = {
          ...character.entity.fields,
          ...patch,
        };
        _mutate(character.copyWith(
          entity: character.entity.copyWith(fields: updatedFields),
        ));
      },
      entities: entities,
      entityFields: character.entity.fields,
      ref: ref,
      combatStatsLevel: combatStatsLevel,
      combatStatsAc: combatStatsAc,
      combatStatsArmorNotes: combatStatsArmorNotes,
    );

    // Inline `!` badges for any pending level-up decisions that map to
    // this schema field. Tap-to-resolve works in view mode too — the
    // resolver is the player's only entry point now that the post-level
    // panel is gone.
    final pending = _pendingChoicesForField(character, f.fieldKey);
    if (pending.isEmpty) return tile;
    return _PendingBadgeRow(
      tile: tile,
      pending: pending,
      onResolve: (p) => _resolvePendingChoice(character, p),
      onDiscard: (p) => _removePendingChoice(character, p.id),
    );
  }

  /// Open the level-up dialog when the level field grew. Looks up class
  /// + subclass via the active campaign so HP / PB / new-feature deltas
  /// reflect the SRD entity tables. No-op if [from]/[to] aren't ints or
  /// the new value is not strictly greater.
  Future<void> _maybeRunLevelUp({
    required Object? from,
    required Object? to,
    required Character base,
    required Map<String, Entity> entities,
    String? targetClassId,
    bool isNewClass = false,
    bool commitOnSkip = false,
  }) async {
    final fromLvl = from is int
        ? from
        : (from is String ? int.tryParse(from) : null);
    final toLvl = to is int
        ? to
        : (to is String ? int.tryParse(to) : null);
    if (fromLvl == null || toLvl == null) {
      if (commitOnSkip) _mutate(base);
      return;
    }
    if (toLvl <= fromLvl) {
      if (commitOnSkip) _mutate(base);
      return;
    }

    String? firstId(Iterable<String> keys) {
      for (final k in keys) {
        final v = base.entity.fields[k];
        if (v is String && v.isNotEmpty) return v;
        if (v is List) {
          final s = v.whereType<String>().firstWhere(
                (e) => e.isNotEmpty,
                orElse: () => '',
              );
          if (s.isNotEmpty) return s;
        }
      }
      return null;
    }

    // Multiclass: target class is the one the level-up button just bumped.
    // Fall back to the legacy "first class_refs" lookup so the bare `level`
    // field edit path still works for single-class characters.
    final classId =
        targetClassId ?? firstId(const ['class_refs', 'class_']);
    // SRD §1.10: pick the subclass whose parent_class_ref matches the
    // target class. Falls back to the first subclass_refs entry when
    // none match — preserves legacy single-class behaviour.
    final subclassId = _subclassForClass(
      base: base,
      entities: entities,
      classId: classId,
    );
    final classEntity = classId == null ? null : entities[classId];
    final subclassEntity =
        subclassId == null ? null : entities[subclassId];

    final plan = planLevelUp(
      fromLevel: fromLvl,
      toLevel: toLvl,
      classEntity: classEntity,
      subclassEntity: subclassEntity,
      entities: entities,
      abilities: _readAbilityScores(base),
      classLevels: _readClassLevels(base),
      config: ref.read(ruleConfigProvider),
    );
    if (!plan.isLevelUp) {
      if (commitOnSkip) _mutate(base);
      return;
    }

    // CON snapshot — needed so the dialog's auto HP delta folds in the
    // CON modifier consistently with SRD §1.5. We no longer need the full
    // ability map / feat list / spell list because the dialog dropped its
    // interactive pickers; everything else becomes a pending choice.
    final statBlock = base.entity.fields['stat_block'];
    final statBlockMap =
        statBlock is Map ? Map<String, dynamic>.from(statBlock) : null;
    int asInt(Object? raw) {
      if (raw is int) return raw;
      if (raw is String) return int.tryParse(raw) ?? 0;
      return 0;
    }

    final conRaw = base.entity.fields['con'] ??
        base.entity.fields['CON'] ??
        statBlockMap?['CON'] ??
        statBlockMap?['con'];
    final currentCon = asInt(conRaw).clamp(1, 30);

    final result = await LevelUpDialog.show(
      context,
      plan,
      classId: classId,
      classLabel: classEntity?.name,
      currentCon: currentCon,
      hasSubclass: subclassId != null,
      existingPending: readPendingChoices(
        base.entity.fields['pending_choices'],
      ),
    );
    if (!mounted || result == null || !result.applied) return;

    var updated = Map<String, dynamic>.from(base.entity.fields);

    if (result.hpDelta > 0) {
      final (currentHp, currentMaxHp) = _readHp(updated);
      updated = _writeHp(
        updated,
        hp: currentHp + result.hpDelta,
        maxHp: currentMaxHp + result.hpDelta,
      );
    }

    // SRD §1.6: gain one Hit Die per level. Max is derived from `level`
    // (no separate field), so we only carry forward `hit_dice_remaining`
    // and add the levels gained, clamped to the new max. When the field
    // was never written we assume the character was at full dice for
    // their old level — matches the fallback used by Short/Long Rest.
    final postClassLevels = _readClassLevels(base);
    final levelsGained = plan.levelsGained;
    if (levelsGained > 0) {
      // SRD §1.6: max hit dice = total character level (sum of class
      // levels). Multiclass adds the new class's hit die alongside the
      // existing pool — but until per-class hit-die tracking lands, we
      // keep a single combined pool keyed off the character total.
      final newMaxHd = totalCharacterLevel(postClassLevels);
      final prevTotal = newMaxHd - levelsGained;
      final prevHd = updated.containsKey('hit_dice_remaining')
          ? asInt(updated['hit_dice_remaining'])
          : (prevTotal < 0 ? 0 : prevTotal);
      updated['hit_dice_remaining'] =
          (prevHd + levelsGained).clamp(0, newMaxHd);
    }

    // SRD §1.5 / §1.10: writing the new slot pool. Max is rewritten outright
    // so pact-tier shifts (L2 → L3) discard the old entry. Remaining keeps
    // any spent slots the player carried over (so leveling up doesn't
    // restore slots), then adds the per-spell-level delta as fresh capacity
    // — clamped to the new max.
    //
    // Multi-caster override: when the character has two or more caster
    // classes, the planner's single-class slot map is wrong. Compute the
    // combined caster level table off `class_levels` (Warlock pact slots
    // stay separate — they ride on their own pool field).
    final blendedNow = multiclassSpellSlotsFor(
      classLevels: postClassLevels,
      entities: entities,
    );
    Map<int, int>? newSlots;
    Map<int, int>? prevSlotsOverride;
    if (blendedNow != null) {
      newSlots = blendedNow;
      // Recompute the previous blended map by reverting the target class
      // back to its from-level so the slot delta = blendedNow - prev.
      if (targetClassId != null) {
        final prevClassLevels = {
          ...postClassLevels,
          targetClassId: plan.fromLevel,
        };
        prevSlotsOverride = multiclassSpellSlotsFor(
              classLevels: prevClassLevels,
              entities: entities,
            ) ??
            const {};
      }
    } else {
      newSlots = plan.newSpellSlots;
    }
    if (newSlots != null && newSlots.isNotEmpty) {
      final prevSlots = prevSlotsOverride ??
          plan.prevSpellSlots ??
          const <int, int>{};
      // Source of truth is `spell_slots` field with shape
      // {max: {...}, remaining: {...}}. Read prev remaining from there.
      final prevSlotsField = updated['spell_slots'];
      final prevRemainingRaw =
          prevSlotsField is Map ? prevSlotsField['remaining'] : null;
      int prevRem(int spellLevel) {
        if (prevRemainingRaw is Map) {
          final v = prevRemainingRaw[spellLevel.toString()] ??
              prevRemainingRaw[spellLevel];
          if (v is int) return v;
          if (v is String) {
            return int.tryParse(v) ?? (prevSlots[spellLevel] ?? 0);
          }
        }
        return prevSlots[spellLevel] ?? 0;
      }

      final maxOut = <String, dynamic>{};
      final remainingOut = <String, dynamic>{};
      for (final entry in newSlots.entries) {
        final k = entry.key;
        final keyStr = k.toString();
        final newMax = entry.value;
        maxOut[keyStr] = newMax;
        final delta = newMax - (prevSlots[k] ?? 0);
        final base = prevRem(k);
        remainingOut[keyStr] = (base + delta).clamp(0, newMax);
      }
      updated['spell_slots'] = {'max': maxOut, 'remaining': remainingOut};
    }

    if (result.newProfBonus > 0) {
      updated['proficiency_bonus'] = result.newProfBonus;
    }

    // Interactive picks (ASI/Feat, Fighting Style, cantrip/spell selection)
    // are no longer applied here — they're queued onto `pending_choices`
    // and resolved later from the editor's pending-choices panel.
    if (result.pendingChoices.isNotEmpty) {
      final existing = updated['pending_choices'];
      final next = existing is List
          ? List<Map<String, dynamic>>.from(
              existing.whereType<Map>().map(Map<String, dynamic>.from),
            )
          : <Map<String, dynamic>>[];
      for (final p in result.pendingChoices) {
        next.add(p.toMap());
      }
      updated['pending_choices'] = next;
    }

    // Havuz maksimumları burada YAZILMAZ. Kapasite `CharacterResolver`'ın
    // türettiği bir değer (seviye tablosu / `cha_mod_min_1`); kopyasını
    // karaktere yazmak, aynı sınıfın wizard'la kurulan ve paketlenmiş
    // dünyadan gelen kopyalarını ayrıştırıyordu. Sayfadaki tek yer
    // `ClassResourcesTracker`, kalan kullanım `granted_pool_uses_remaining`.
    // (Eski `class_resource_pools` / `_remaining` alanlarını kimse okumuyordu.)

    // Per-level grant absorption — mirrors PR-A1 wizard logic for the
    // level-up path. Walk the class & subclass feature tables for rows
    // unlocked in the (fromLevel, toLevel] window and fold any ref-list
    // grants (resistances / immunities / senses / languages / feats) onto
    // the PC raw fields so they appear on the sheet immediately.
    //
    // `fullWindow=true` walks every row at `level <= toLvl` instead of the
    // delta-only slice. Used for the subclass entity so a first-time L3
    // (or class-defined gate) subclass pick absorbs every previously gated
    // row, not just the row whose level equals the new character level.
    // Idempotency (`existing.contains(id)`) keeps repeat absorption safe.
    void absorbFeatureRowsInRange(Entity? src, {bool fullWindow = false}) {
      if (src == null) return;
      final rows = src.fields['features'];
      if (rows is! List) return;
      for (final row in rows) {
        if (row is! Map) continue;
        final lvl = row['level'];
        if (lvl is! int) continue;
        if (lvl > toLvl) continue;
        if (!fullWindow && lvl <= fromLvl) continue;
        void copyRow(String fromKey, List<String> toKeys) {
          final raw = row[fromKey];
          if (raw is! List) return;
          // Grants arrive either as bare ids or as `{_ref|slug|_lookup, name}`
          // envelopes — blueprint-authored content never bakes ids in. Taking
          // only the String shape silently dropped every packaged subclass
          // grant (audit U1).
          final ids = resolveEntityRefList(raw, entities);
          if (ids.isEmpty) return;
          for (final to in toKeys) {
            final existing = (updated[to] is List)
                ? List<String>.from(updated[to] as List)
                : <String>[];
            for (final id in ids) {
              if (!existing.contains(id)) existing.add(id);
            }
            updated[to] = existing;
            return;
          }
        }

        copyRow('granted_damage_resistances',
            const ['resistance_refs', 'damage_resistances']);
        copyRow('granted_damage_immunities',
            const ['damage_immunity_refs', 'damage_immunities']);
        copyRow('granted_damage_vulnerabilities',
            const ['vulnerability_refs', 'damage_vulnerabilities']);
        copyRow('granted_condition_immunities',
            const ['condition_immunity_refs', 'condition_immunities']);
        copyRow('granted_senses', const ['senses']);
        copyRow('granted_languages', const ['language_refs', 'languages']);
        copyRow('granted_feat_refs', const ['feats']);
        copyRow('granted_trait_refs', const ['trait_refs']);
        copyRow('granted_action_refs', const ['action_refs']);
        copyRow('granted_bonus_action_refs', const ['bonus_action_refs']);
        copyRow('granted_reaction_refs', const ['reaction_refs']);
      }
    }

    absorbFeatureRowsInRange(classEntity);
    absorbFeatureRowsInRange(subclassEntity, fullWindow: true);

    // Top-level granted_* fields on the subclass entity (not per-feature
    // rows) are normally applied once at wizard finalize via absorbGrants.
    // When the subclass is picked AFTER creation — typical at L3 — those
    // grants never landed. Re-run them here; the contains-check guards
    // against duplicate adds on subsequent level-ups.
    void absorbTopLevelGrants(Entity? src) {
      if (src == null) return;
      void copy(String fromKey, List<String> toKeys) {
        final raw = src.fields[fromKey];
        if (raw is! List) return;
        final ids = resolveEntityRefList(raw, entities);
        if (ids.isEmpty) return;
        for (final to in toKeys) {
          final existing = (updated[to] is List)
              ? List<String>.from(updated[to] as List)
              : <String>[];
          for (final id in ids) {
            if (!existing.contains(id)) existing.add(id);
          }
          updated[to] = existing;
          return;
        }
      }

      copy('granted_damage_resistances',
          const ['resistance_refs', 'damage_resistances']);
      copy('granted_damage_immunities',
          const ['damage_immunity_refs', 'damage_immunities']);
      copy('granted_damage_vulnerabilities',
          const ['vulnerability_refs', 'damage_vulnerabilities']);
      copy('granted_condition_immunities',
          const ['condition_immunity_refs', 'condition_immunities']);
      copy('granted_senses', const ['senses']);
      copy('granted_languages', const ['language_refs', 'languages']);
      copy('granted_trait_refs', const ['trait_refs']);
      copy('granted_action_refs', const ['action_refs']);
      copy('granted_bonus_action_refs', const ['bonus_action_refs']);
      copy('granted_reaction_refs', const ['reaction_refs']);
    }

    absorbTopLevelGrants(subclassEntity);

    _mutate(base.copyWith(
      entity: base.entity.copyWith(fields: updated),
    ));
  }

  /// Action bar shown above the schema fields. Three quick verbs — Level
  /// Up, Short Rest, Long Rest — that wrap the longer-form dialogs so the
  /// player doesn't need to find the level field and bump it by hand.
  Widget _renderRestActions(DmToolColors palette, Character character) {
    // Player verbs — bypass edit-mode gate so mid-session level-up / rest
    // doesn't require flipping to edit. Pending upgrades surface in their
    // own panel below this row so the player has a single place to act on
    // them (the field-tile `!` badges still work; this panel is the
    // additive entry point requested by the user).
    // Pending upgrades surface inside the Level-Up class-picker dialog
    // (next dialog the user sees after pressing Level Up), not under
    // these buttons. Keeps the editor body short and gives the user one
    // place to act on past-level pendings before committing to a new
    // class advance.
    return Row(
      children: [
        Expanded(
          child: OutlinedButton.icon(
            onPressed: () => _levelUp(character),
            icon: const Icon(Icons.arrow_upward, size: 16),
            label: Text(L10n.of(context)!.charLevelUp),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: OutlinedButton.icon(
            onPressed: () => _shortRest(character),
            icon: const Icon(Icons.bedtime_outlined, size: 16),
            label: Text(L10n.of(context)!.charShortRest),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: OutlinedButton.icon(
            onPressed: () => _longRest(character),
            icon: const Icon(Icons.nightlight_round, size: 16),
            label: Text(L10n.of(context)!.charLongRest),
          ),
        ),
      ],
    );
  }

  int _asInt(Object? raw, [int fallback = 0]) {
    if (raw is int) return raw;
    if (raw is String) return int.tryParse(raw) ?? fallback;
    return fallback;
  }

  // HP canonical = combat_stats.{hp,max_hp} (schema-defined). Top-level
  // hp/max_hp keys aren't in the player schema, so applyTemplateUpdate drops
  // them — we still read them as a fallback for legacy chars that pre-date
  // wizard combat_stats seeding, and mirror writes to both so downstream
  // surfaces (character_stat_chips, combat_provider) keep working without
  // a separate migration.
  (int hp, int maxHp) _readHp(Map<String, dynamic> fields) {
    var hp = 0;
    var maxHp = 0;
    final combat = fields['combat_stats'];
    if (combat is Map) {
      hp = _asInt(combat['hp']);
      maxHp = _asInt(combat['max_hp']);
    }
    if (hp == 0) hp = _asInt(fields['hp']);
    if (maxHp == 0) maxHp = _asInt(fields['max_hp']);
    return (hp, maxHp);
  }

  Map<String, dynamic> _writeHp(
    Map<String, dynamic> fields, {
    int? hp,
    int? maxHp,
  }) {
    final out = Map<String, dynamic>.from(fields);
    final existing = out['combat_stats'];
    final combat = existing is Map
        ? Map<String, dynamic>.from(existing)
        : <String, dynamic>{};
    if (hp != null) {
      combat['hp'] = hp;
      out['hp'] = hp;
    }
    if (maxHp != null) {
      combat['max_hp'] = maxHp;
      out['max_hp'] = maxHp;
    }
    out['combat_stats'] = combat;
    return out;
  }

  /// Hit die max value parsed from class entity's `hit_die` field
  /// ('d8' → 8). Returns 0 when unknown.
  int _hitDieMax(Character character, Map<String, Entity> entities) {
    String? firstId(Iterable<String> keys) {
      for (final k in keys) {
        final v = character.entity.fields[k];
        if (v is String && v.isNotEmpty) return v;
        if (v is List) {
          final s = v.whereType<String>().firstWhere(
                (e) => e.isNotEmpty,
                orElse: () => '',
              );
          if (s.isNotEmpty) return s;
        }
      }
      return null;
    }

    final classId = firstId(const ['class_refs', 'class_']);
    if (classId == null) return 0;
    final classEntity = entities[classId];
    // Packs store hit_die as int (8); SRD as "d8". hitDieFaces handles both —
    // the old `die is! String` guard silently returned 0 HP for packaged classes.
    return hitDieFaces(classEntity?.fields['hit_die']);
  }

  int _conModifier(Character character) {
    final scores = _readAbilityScores(character);
    final score = scores['CON'] ?? 10;
    return ((score - 10) / 2).floor();
  }

  Map<String, Entity> _activeEntities(Character character) {
    return _readEntitiesFor(character);
  }

  /// Entity lookup for [character]. Characters created via the wizard
  /// without picking a world store `worldName == ''` and resolve against
  /// the bundled SRD map. World-bound characters get the active
  /// campaign's entities (merged with builtin so resolver lookups still
  /// find Tier-0 rows on a half-seeded world).
  ///
  /// E1: returns a lazy `CombinedMapView` instead of spreading both
  /// maps into a fresh `{}` per call. Reads are O(1); 20+ field tiles
  /// hitting this helper no longer allocate one 7 K-entry map each.
  EffectiveCharacter? _resolveCache;
  String? _resolveCacheId;
  Map<String, dynamic>? _resolveCacheFields;
  Map<String, Entity>? _resolveCacheEntities;

  /// PERF: memoized `CharacterResolver.resolve` for the editor.
  ///
  /// Every keystroke does `setState`, which used to re-run the ~1500-line
  /// resolver over the whole 7K-entity map. `CharacterResolver.resolve`
  /// reads exactly two things off the character — `pc.id` and
  /// `pc.entity.fields` — so those plus the entity map are a COMPLETE key
  /// (guarded by `character_resolver_inputs_test.dart`).
  ///
  /// The comparison is a shallow [mapEquals], not `identical`: Freezed's
  /// `fields` getter hands out a fresh `EqualUnmodifiableMapView` on every
  /// read, so identity never matches. Shallow is enough because every field
  /// edit rebuilds the map with a spread (`{...fields, key: v}`), replacing
  /// the changed value's reference. Typing in name / description / DM notes
  /// leaves `fields` untouched and now reuses the previous resolve.
  EffectiveCharacter _resolveMemo(Character character) {
    final entities = _readEntitiesFor(character);
    final fields = character.entity.fields;
    final cached = _resolveCache;
    if (cached != null &&
        _resolveCacheId == character.id &&
        identical(_resolveCacheEntities, entities) &&
        mapEquals(_resolveCacheFields, fields)) {
      return cached;
    }
    final out = CharacterResolver.resolve(
      character,
      entities,
      config: ref.read(ruleConfigProvider),
    );
    _resolveCache = out;
    _resolveCacheId = character.id;
    _resolveCacheFields = fields;
    _resolveCacheEntities = entities;
    return out;
  }

  void _invalidateEntitiesCache() {
    _entitiesCache = null;
    _entitiesCacheCampaign = null;
    _entitiesCacheBuiltin = null;
    _entitiesCachePackages = null;
  }

  Map<String, Entity> _readEntitiesFor(Character character) {
    final builtin = ref.watch(builtinSrdEntitiesProvider);
    Map<String, Entity>? campaign;
    if (character.worldId != null) {
      final activeWorldId = ref.watch(activeCampaignIdProvider).valueOrNull;
      if (activeWorldId == character.worldId) {
        // Subscribe only to add/remove (length changes). Per-keystroke field
        // edits mutate values in place without changing map.length, so this
        // helper no longer triggers a 20+ tile rebuild cascade. Linked-entity
        // value freshness handled at the specific tile level if needed.
        ref.watch(entityProvider.select((m) => m.length));
        final live = ref.read(entityProvider);
        if (live.isNotEmpty) campaign = live;
      }
    }
    final packages = sourcePackagesOf(character);

    // Build-pass memo. Bu helper tek bir build içinde 14 yerden — biri
    // `_fieldTile`, yani alan başına — çağrılıyor ve her çağrı yeni bir
    // `CombinedMapView` üretiyordu. `entity_ref.dart`'taki isim-indeksi
    // Expando'su map INSTANCE'ına göre cache'lediği için her yeni instance
    // 7K girdilik indeksin baştan kurulmasına yol açıyordu. Aynı kaynaklardan
    // türeyen sonucu paylaşmak o ıskaları build başına ~25'ten 1'e indirir.
    final cached = _entitiesCache;
    if (cached != null &&
        identical(_entitiesCacheCampaign, campaign) &&
        identical(_entitiesCacheBuiltin, builtin) &&
        _sameStrings(_entitiesCachePackages, packages)) {
      return cached;
    }

    final Map<String, Entity> base = campaign == null
        ? builtin
        : mergeCampaignOverBuiltin(campaign, builtin);

    // Layer standalone source packages so species/class/spell refs outside the
    // bundled pack still render. Packages still loading contribute nothing yet;
    // the watch re-runs when each future settles. Shared with the resolver and
    // header chips so all card surfaces resolve identically.
    final result = layerCharacterPackages(
      ref.watch,
      base,
      packages,
      (name) => ref.watch(packageEntitiesProvider(name)).valueOrNull,
    );

    _entitiesCache = result;
    _entitiesCacheCampaign = campaign;
    _entitiesCacheBuiltin = builtin;
    _entitiesCachePackages = packages;
    return result;
  }

  static bool _sameStrings(List<String>? a, List<String> b) {
    if (a == null || a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  Future<void> _levelUp(Character character) async {
    final totalLevel = _asInt(character.entity.fields['level'], 1);
    if (totalLevel >= 20) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(L10n.of(context)!.charMaxLevel)),
      );
      return;
    }
    final entities = _activeEntities(character);
    final classLevels = _readClassLevels(character);

    // Multiclass picker: existing classes + "Add new class". Single-class
    // characters (one entry) bypass the dialog when there's no scenario
    // to disambiguate — straight to the level-up flow.
    final pick = await _pickLevelUpClass(
      character: character,
      entities: entities,
      classLevels: classLevels,
    );
    if (pick == null || !mounted) return;
    final targetClassId = pick.classId;
    final isNewClass = pick.isNew;

    final prevClassLevel = classLevels[targetClassId] ?? 0;
    if (prevClassLevel >= 20) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(L10n.of(context)!.charClassMaxLevel(pick.classLabel))),
      );
      return;
    }
    final nextClassLevel = prevClassLevel + 1;
    final nextClassLevels = {
      ...classLevels,
      targetClassId: nextClassLevel,
    };
    final newTotal = totalCharacterLevel(nextClassLevels);

    final classRefs = <String>{
      ...?_readStringList(character.entity.fields['class_refs']),
      targetClassId,
    }.toList();

    final updated = {
      ...character.entity.fields,
      'class_levels': nextClassLevels.map((k, v) => MapEntry(k, v)),
      'class_refs': classRefs,
      'level': newTotal,
    };
    final nextCharacter = character.copyWith(
      entity: character.entity.copyWith(fields: updated),
    );
    await _maybeRunLevelUp(
      from: prevClassLevel,
      to: nextClassLevel,
      base: nextCharacter,
      entities: entities,
      targetClassId: targetClassId,
      isNewClass: isNewClass,
      commitOnSkip: true,
    );
  }

  Map<String, int> _readClassLevels(Character character) {
    final raw = character.entity.fields['class_levels'];
    final out = <String, int>{};
    if (raw is Map) {
      for (final e in raw.entries) {
        final k = e.key?.toString();
        if (k == null || k.isEmpty) continue;
        final v = e.value;
        final lvl = v is int ? v : int.tryParse('$v');
        if (lvl == null || lvl <= 0) continue;
        out[k] = lvl;
      }
    }
    // Back-compat: pre-multiclass characters set `class_refs` + flat `level`
    // and never wrote `class_levels`. Treat the primary class_ref + level
    // as the canonical single-class map so `_levelUp` works on legacy data.
    if (out.isEmpty) {
      final refs = character.entity.fields['class_refs'];
      String? primary;
      if (refs is List) {
        for (final r in refs) {
          if (r is String && r.isNotEmpty) {
            primary = r;
            break;
          }
        }
      } else if (refs is String && refs.isNotEmpty) {
        primary = refs;
      }
      final lvl = _asInt(character.entity.fields['level'], 1);
      if (primary != null && lvl > 0) {
        out[primary] = lvl;
      }
    }
    return out;
  }

  List<String>? _readStringList(Object? raw) {
    if (raw is List) {
      return raw.whereType<String>().where((e) => e.isNotEmpty).toList();
    }
    if (raw is String && raw.isNotEmpty) return [raw];
    return null;
  }

  /// Class picker for level-up. Single-class characters with no `class_refs`
  /// entries beyond the primary class auto-pick that one. Otherwise shows
  /// a dialog listing each current class (with its current level) plus an
  /// "Add new class" row that opens a secondary picker over every class
  /// entity not already taken. SRD §1.10 prereq is checked on entry to a
  /// new class; failure shows a warning banner but doesn't block.
  Future<_LevelUpPick?> _pickLevelUpClass({
    required Character character,
    required Map<String, Entity> entities,
    required Map<String, int> classLevels,
  }) async {
    if (classLevels.isEmpty) {
      return null;
    }
    final picked = await showDialog<_LevelUpPick>(
      context: context,
      builder: (ctx) => _LevelUpClassPicker(
        classLevels: classLevels,
        entities: entities,
        abilityScores: _readAbilityScores(character),
        character: character,
        onResolvePending: (p) {
          Navigator.of(ctx).pop();
          _resolvePendingChoice(character, p);
        },
      ),
    );
    return picked;
  }

  /// Pick the subclass id matching [classId] via its `parent_class_ref`.
  /// Single-subclass characters with a list-typed `subclass_refs` still work
  /// (returns the first / only entry) — only the rare multi-subclass case
  /// needs the parent-class match. Returns null when no match exists.
  String? _subclassForClass({
    required Character base,
    required Map<String, Entity> entities,
    required String? classId,
  }) {
    // `subclass_refs` defaults to `[]`, never null, so a plain `??` never
    // reached the wizard-written `subclass_id` fallback.
    var raw = base.entity.fields['subclass_refs'];
    if (raw == null || (raw is List && raw.isEmpty)) {
      raw = base.entity.fields['subclass_id'];
    }
    final ids = <String>[];
    if (raw is List) {
      for (final r in raw) {
        if (r is String && r.isNotEmpty) ids.add(r);
      }
    } else if (raw is String && raw.isNotEmpty) {
      ids.add(raw);
    }
    if (ids.isEmpty) return null;
    if (classId == null || ids.length == 1) return ids.first;
    for (final id in ids) {
      final sub = entities[id];
      if (sub == null) continue;
      final parentRef = sub.fields['parent_class_ref'];
      if (parentRef is Map) {
        final parentName = parentRef['name']?.toString();
        if (parentName != null && entities[classId]?.name == parentName) {
          return id;
        }
      }
    }
    return ids.first;
  }

  Map<String, int> _readAbilityScores(Character character) {
    // Prefer resolver-derived effective abilities so background ASI, species
    // ability_score_bonus, and feat bumps surface in level-up + rest flows.
    // The resolver only consults `base_abilities`, so for legacy characters
    // that only carry `stat_block` (or top-level STR/DEX/... fields) we keep
    // the original fallback chain to avoid regressing to all-10s.
    final hasBaseAbilities =
        character.entity.fields['base_abilities'] is Map &&
            (character.entity.fields['base_abilities'] as Map).isNotEmpty;
    final eff = hasBaseAbilities
        ? ref.read(effectiveCharacterProvider(character.id))
        : null;
    final resolved = eff?.effectiveAbilities ?? const <String, int>{};
    final out = <String, int>{};
    final stat = character.entity.fields['stat_block'];
    final statMap = stat is Map ? Map<String, dynamic>.from(stat) : null;
    for (final k in const ['STR', 'DEX', 'CON', 'INT', 'WIS', 'CHA']) {
      final lower = k.toLowerCase();
      final fallback = character.entity.fields[lower] ??
          character.entity.fields[k] ??
          statMap?[k] ??
          statMap?[lower];
      out[k] = resolved[k] ?? _asInt(fallback, 10);
    }
    return out;
  }

  /// Class Resources satırlarını dinlenmeye bağlar: `resource_pool_grants`
  /// satırındaki `recharge` alanı dinlenmeyle eşleşen havuzların kalan-kullanım
  /// kaydı silinir (eksik anahtar = dolu, [ClassResourcesTracker] ile aynı
  /// sözleşme). Uzun dinlenme kısa dinlenme havuzlarını da tazeler; `recharge`
  /// boş olan havuzlara (ör. yalnız level-up ile dolanlar) dokunulmaz.
  void _rechargePools(
    Character character,
    Map<String, dynamic> updated, {
    required bool long,
  }) {
    final remaining = Map<String, int>.from(
      _readGrantedPoolRemaining(character),
    );
    if (remaining.isEmpty) return;
    final effective = ref.read(effectiveCharacterProvider(character.id));
    if (effective == null) return;
    for (final p in effective.resourcePools) {
      final id = p['pool_ref'];
      if (id is! String) continue;
      final recharge = p['recharge']?.toString();
      if (recharge == 'short_rest' || (long && recharge == 'long_rest')) {
        remaining.remove(id);
      }
    }
    if (remaining.isEmpty) {
      updated.remove('granted_pool_uses_remaining');
    } else {
      updated['granted_pool_uses_remaining'] = remaining;
    }
  }

  Future<void> _shortRest(Character character) async {
    final entities = _activeEntities(character);
    final fields = character.entity.fields;
    final level = _asInt(fields['level'], 1);
    final (hp, maxHp) = _readHp(fields);
    final dieMax = _hitDieMax(character, entities);
    final conMod = _conModifier(character);
    final maxHd = level;
    final hdRemaining = fields.containsKey('hit_dice_remaining')
        ? _asInt(fields['hit_dice_remaining'], maxHd)
        : maxHd;

    if (hdRemaining <= 0 || dieMax <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(dieMax <= 0
              ? L10n.of(context)!.charNoHitDieData
              : L10n.of(context)!.charNoHitDiceLeft),
        ),
      );
      return;
    }

    final spent = await _ShortRestDialog.show(
      context,
      hdRemaining: hdRemaining,
      dieMax: dieMax,
      conMod: conMod,
    );
    if (spent == null || !mounted) return;
    final dice = spent.dice;
    final restored = spent.restored;

    final newHp = (hp + restored).clamp(0, maxHp);
    final newHdRemaining = (hdRemaining - dice).clamp(0, maxHd);
    final updated = _writeHp(fields, hp: newHp);
    updated['hit_dice_remaining'] = newHdRemaining;
    // Sıfır hit dice harcanan kısa dinlenme de geçerli bir dinlenmedir —
    // havuzlar yine tazelenir.
    _rechargePools(character, updated, long: false);
    _mutate(character.copyWith(
      entity: character.entity.copyWith(fields: updated),
    ));
  }

  Future<void> _longRest(Character character) async {
    final fields = character.entity.fields;
    final level = _asInt(fields['level'], 1);
    final (_, maxHp) = _readHp(fields);
    final maxHd = level;
    final hdRemaining = fields.containsKey('hit_dice_remaining')
        ? _asInt(fields['hit_dice_remaining'], maxHd)
        : maxHd;
    final regained = (maxHd ~/ 2).clamp(1, maxHd);
    final newHd = (hdRemaining + regained).clamp(0, maxHd);

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => ReadingText(child: AlertDialog(
        title: Text(L10n.of(context)!.charLongRest),
        content: Text(
          L10n.of(context)!.charLongRestBody('$maxHp', '$newHd', '$maxHd', regained),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(L10n.of(context)!.btnCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(L10n.of(context)!.charRest),
          ),
        ],
      )),
    );
    if (confirm != true || !mounted) return;

    final updated = maxHp > 0 ? _writeHp(fields, hp: maxHp) : {...fields};
    updated['hit_dice_remaining'] = newHd;
    _rechargePools(character, updated, long: true);
    _mutate(character.copyWith(
      entity: character.entity.copyWith(fields: updated),
    ));
  }

  Future<void> _save({bool silent = false}) async {
    final w = _working;
    if (w == null) return;
    if (_saving) return;
    // 039 edit permission gate: yetki yoksa save sessiz fail eder. RLS UPDATE
    // policy zaten server-side reddederdi, ama client-side fail-fast hem
    // network'ten kaçınır hem de yanlış uyarı snackbar'ı engeller.
    if (!_canEdit) return;
    setState(() => _saving = true);
    try {
      await ref.read(characterListProvider.notifier).update(w);
      if (!mounted) return;
      if (!silent) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(L10n.of(context)!.charSaved),
            duration: const Duration(seconds: 1),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _saveAndClose(BuildContext context) async {
    await withLoading(
      ref.read(globalLoadingProvider.notifier),
      'save-close-char-${widget.characterId}',
      L10n.of(context)!.savingEllipsis,
      _flushAndPush,
    );
    if (!context.mounted) return;
    final onClose = widget.onClose;
    if (onClose != null) {
      onClose();
    } else {
      context.pop();
    }
  }
}

/// Wraps a schema field tile with a row of orange `!` chips — one per
/// pending level-up decision attached to this field. Tapping a chip opens
/// the resolver; long-press discards without applying. The chips render
/// regardless of editor read-only mode so the player can resolve from the
/// view tab too.
class _PendingBadgeRow extends StatelessWidget {
  final Widget tile;
  final List<PendingChoice> pending;
  final void Function(PendingChoice) onResolve;
  final void Function(PendingChoice) onDiscard;

  const _PendingBadgeRow({
    required this.tile,
    required this.pending,
    required this.onResolve,
    required this.onDiscard,
  });

  @override
  Widget build(BuildContext context) {
    // Distinguish duplicate same-name pendings (Warlock L1 Eldritch
    // Invocations → 2 picks): suffix "(N/M)" when more than one chip
    // shares (kind, level, featureName). Without this the user sees two
    // identical chips and can't tell which one they just resolved.
    final groupCount = <String, int>{};
    for (final p in pending) {
      final key = '${p.kind}|${p.level}|${p.featureName ?? ''}';
      groupCount[key] = (groupCount[key] ?? 0) + 1;
    }
    final groupOrdinal = <String, int>{};
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 6, bottom: 4),
          child: Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              for (final p in pending)
                _PendingChip(
                  label: () {
                    final key =
                        '${p.kind}|${p.level}|${p.featureName ?? ''}';
                    final total = groupCount[key] ?? 1;
                    if (total <= 1) return pendingChoiceLabel(context, p);
                    final idx = (groupOrdinal[key] ?? 0) + 1;
                    groupOrdinal[key] = idx;
                    return '${pendingChoiceLabel(context, p)} ($idx/$total)';
                  }(),
                  onTap: () => onResolve(p),
                  onLongPress: () => onDiscard(p),
                ),
            ],
          ),
        ),
        tile,
      ],
    );
  }
}

class _PendingChip extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  const _PendingChip({
    required this.label,
    required this.onTap,
    required this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    final p = Theme.of(context).extension<DmToolColors>();
    if (p != null && p.isStyled) {
      return InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.auto_awesome, size: 17, color: p.accentInk),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  label,
                  style: TextStyle(
                    fontFamily: p.uiFont,
                    fontSize: p.isBook ? 16.5 : 14,
                    fontWeight: FontWeight.bold,
                    color: p.accentInk,
                    decoration: p.isBook ? TextDecoration.underline : null,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        borderRadius: context.dmRadius(14),
        child: Tooltip(
          message: L10n.of(context)!.charPendingTooltip,
          child: Container(
            padding:
                const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: Colors.orange.withValues(alpha: 0.12),
              border: Border.all(color: Colors.orange, width: 1.2),
              borderRadius: context.dmRadius(14),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.priority_high,
                    size: 14, color: Colors.orange),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                    label,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: Colors.orange,
                    ),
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

/// Outcome of [_LevelUpClassPicker]. [classId] names the class being
/// advanced; [isNew] is true when the user picked "Add new class" and
/// confirmed the SRD §1.10 prereq dialog. [classLabel] is the entity name
/// for snackbar/error messages.
class _LevelUpPick {
  final String classId;
  final String classLabel;
  final bool isNew;
  const _LevelUpPick({
    required this.classId,
    required this.classLabel,
    required this.isNew,
  });
}

/// First-step dialog of the multi-class level-up flow. Shows each existing
/// class with its current level + an "Add new class" row. The secondary
/// picker shows all class entities not already taken and validates SRD
/// §1.10 ability prereqs against [abilityScores] — failures show a
/// warning banner but the player can confirm anyway (rule-zero / homebrew).
class _LevelUpClassPicker extends StatelessWidget {
  final Map<String, int> classLevels;
  final Map<String, Entity> entities;
  final Map<String, int> abilityScores;
  /// Character whose pending upgrades render at the top of this dialog.
  /// Every pending choice — including dismissed ones — appears as an
  /// actionable Resolve chip. Dismiss only hides the field-tile `!`
  /// badge; it does not remove the upgrade from this list.
  final Character character;
  final void Function(PendingChoice) onResolvePending;

  const _LevelUpClassPicker({
    required this.classLevels,
    required this.entities,
    required this.abilityScores,
    required this.character,
    required this.onResolvePending,
  });

  @override
  Widget build(BuildContext context) {
    final palette = Theme.of(context).extension<DmToolColors>();
    final rows = <Widget>[];
    classLevels.forEach((classId, level) {
      final entity = entities[classId];
      final label = entity != null ? srdName(context, entity) : classId;
      rows.add(ListTile(
        dense: true,
        title: Text(label),
        subtitle: Text(L10n.of(context)!.charCurrentLevelLine('$level', '${level + 1}')),
        onTap: level >= 20
            ? null
            : () => Navigator.of(context).pop(
                  _LevelUpPick(
                      classId: classId, classLabel: label, isNew: false),
                ),
        enabled: level < 20,
      ));
    });
    rows.add(const Divider());
    rows.add(ListTile(
      dense: true,
      leading: const Icon(Icons.add_circle_outline),
      title: Text(L10n.of(context)!.charAddMulticlass),
      onTap: () async {
        final pick = await _showAddClassDialog(context);
        if (pick != null && context.mounted) {
          Navigator.of(context).pop(pick);
        }
      },
    ));

    return ReadingText(child: AlertDialog(
      title: Text(L10n.of(context)!.charLevelUpChooseClass),
      content: SizedBox(
        width: 380,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 480),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (palette != null)
                  _UpgradesPanel(
                    character: character,
                    palette: palette,
                    onResolve: onResolvePending,
                  ),
                ...rows,
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(L10n.of(context)!.btnCancel),
        ),
      ],
    ));
  }

  Future<_LevelUpPick?> _showAddClassDialog(BuildContext context) {
    final available = entities.values
        .where((e) => e.categorySlug == 'class')
        .where((e) => !classLevels.containsKey(e.id))
        .toList()
      ..sort((a, b) => srdName(context, a).compareTo(srdName(context, b)));
    if (available.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(L10n.of(context)!.charNoOtherClasses)),
      );
      return Future.value(null);
    }
    return showDialog<_LevelUpPick>(
      context: context,
      builder: (ctx) => ReadingText(child: SimpleDialog(
        title: Text(L10n.of(context)!.charMulticlassNew),
        children: [
          for (final cls in available)
            SimpleDialogOption(
              onPressed: () async {
                final check = checkMulticlassPrereq(
                  classEntity: cls,
                  entities: entities,
                  abilityScores: abilityScores,
                );
                if (!check.met) {
                  final ok = await showDialog<bool>(
                    context: ctx,
                    builder: (warn) => ReadingText(child: AlertDialog(
                      title: Text(L10n.of(context)!
                          .charPrereqNotMet(srdName(context, cls))),
                      content: Text(
                        L10n.of(context)!.charPrereqProceed(check.reason),
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(warn, false),
                          child: Text(L10n.of(context)!.btnCancel),
                        ),
                        FilledButton(
                          onPressed: () => Navigator.pop(warn, true),
                          child: Text(L10n.of(context)!.btnProceed),
                        ),
                      ],
                    )),
                  );
                  if (ok != true || !ctx.mounted) return;
                }
                if (!ctx.mounted) return;
                Navigator.of(ctx).pop(
                  _LevelUpPick(
                      classId: cls.id,
                      classLabel: srdName(context, cls),
                      isNew: true),
                );
              },
              child: Text(srdName(context, cls)),
            ),
        ],
      )),
    );
  }
}

class _ShortRestSpend {
  final int dice;
  final int restored;
  const _ShortRestSpend({required this.dice, required this.restored});
}

/// Modal for SRD short rest: pick N hit dice, sum die roll + Con modifier
/// per die, return total HP to restore. Returns null on cancel.
class _ShortRestDialog extends StatefulWidget {
  final int hdRemaining;
  final int dieMax;
  final int conMod;

  const _ShortRestDialog({
    required this.hdRemaining,
    required this.dieMax,
    required this.conMod,
  });

  static Future<_ShortRestSpend?> show(
    BuildContext context, {
    required int hdRemaining,
    required int dieMax,
    required int conMod,
  }) {
    return showDialog<_ShortRestSpend>(
      context: context,
      builder: (_) => _ShortRestDialog(
        hdRemaining: hdRemaining,
        dieMax: dieMax,
        conMod: conMod,
      ),
    );
  }

  @override
  State<_ShortRestDialog> createState() => _ShortRestDialogState();
}

class _ShortRestDialogState extends State<_ShortRestDialog> {
  int _dice = 1;
  List<int> _rolls = const [];
  final Random _rng = Random();

  @override
  Widget build(BuildContext context) {
    final palette = Theme.of(context).extension<DmToolColors>();
    final hint =
        palette?.sidebarLabelSecondary ?? Theme.of(context).hintColor;
    final restored = _rolls.fold<int>(0, (a, b) => a + b) +
        (_rolls.length * widget.conMod);
    return ReadingText(child: AlertDialog(
      title: Text(L10n.of(context)!.charShortRest),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              L10n.of(context)!.charHitDiceAvailable('${widget.hdRemaining}', '${widget.dieMax}',
                  '${widget.conMod >= 0 ? '+' : ''}${widget.conMod}'),
              style: TextStyle(fontSize: 12, color: hint),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Text(L10n.of(context)!.charDiceToSpend),
                const SizedBox(width: 12),
                IconButton(
                  icon: const Icon(Icons.remove_circle_outline),
                  onPressed: _dice <= 1
                      ? null
                      : () => setState(() {
                            _dice -= 1;
                            _rolls = const [];
                          }),
                ),
                Text('$_dice',
                    style: const TextStyle(fontWeight: FontWeight.w700)),
                IconButton(
                  icon: const Icon(Icons.add_circle_outline),
                  onPressed: _dice >= widget.hdRemaining
                      ? null
                      : () => setState(() {
                            _dice += 1;
                            _rolls = const [];
                          }),
                ),
              ],
            ),
            const SizedBox(height: 8),
            FilledButton.icon(
              icon: const Icon(Icons.casino, size: 16),
              label: Text(_rolls.isEmpty
                  ? 'Roll ${_dice}d${widget.dieMax}'
                  : 'Re-roll ${_dice}d${widget.dieMax}'),
              onPressed: () => setState(() {
                _rolls = [
                  for (var i = 0; i < _dice; i++)
                    1 + _rng.nextInt(widget.dieMax),
                ];
              }),
            ),
            if (_rolls.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(
                L10n.of(context)!.charRollsLine(_rolls.join(', '), '${_rolls.length}', '${widget.conMod}'),
                style: TextStyle(fontSize: 12, color: hint),
              ),
              const SizedBox(height: 4),
              Text(
                L10n.of(context)!.charHpRestored('$restored'),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(L10n.of(context)!.btnCancel),
        ),
        FilledButton(
          onPressed: _rolls.isEmpty
              ? null
              : () => Navigator.pop(
                    context,
                    _ShortRestSpend(dice: _dice, restored: restored),
                  ),
          child: Text(L10n.of(context)!.hubFilterApply),
        ),
      ],
    ));
  }
}

// ── Character-scoped Save & Sync button ────────────────────────────
//
// Mirrors the worlds' SaveSyncIndicator: state-aware cloud icon in the app
// bar, tap opens a dialog with Save Locally / Backup to Cloud / Sync from
// Cloud actions plus this character's save info and cloud storage usage.

class CharacterSaveSyncButton extends ConsumerWidget {
  final Character character;
  final bool saving;
  final Future<void> Function() flushLocal;

  const CharacterSaveSyncButton({
    super.key,
    required this.character,
    required this.saving,
    required this.flushLocal,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = Theme.of(context).extension<DmToolColors>()!;
    // O2: one read — `isConfigured` alone drew a cloud icon for a guest.
    final hasCloud = ref.watch(hasAccountProvider);
    // Faz 5g — karakterin kendi anahtarı; online dünyadaki karakter zorunlu
    // online.
    final worldId = character.worldId;
    final isOnline = hasCloud &&
        ((worldId != null && ref.watch(onlineWorldIdsProvider).contains(worldId)) ||
            (ref.watch(onlineCharacterIdsProvider).valueOrNull
                    ?.contains(character.id) ??
                false));

    final (icon, color) = _resolveIcon(palette, hasCloud, isOnline);

    return IconButton(
      icon: saving
          ? SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2, color: color),
            )
          : Icon(icon, size: 20, color: color),
      tooltip: saving
          ? L10n.of(context)!.savingEllipsis
          : (isOnline ? L10n.of(context)!.saveAndSyncOnline : L10n.of(context)!.saveAndSync),
      onPressed: () => showDialog<void>(
        context: context,
        builder: (ctx) => CharacterSaveSyncDialog(
          character: character,
          flushLocal: flushLocal,
        ),
      ),
    );
  }

  (IconData, Color) _resolveIcon(
    DmToolColors palette,
    bool hasCloud,
    bool isOnline,
  ) {
    if (!hasCloud) {
      return (Icons.save, palette.sidebarLabelSecondary);
    }
    if (isOnline) {
      return (Icons.cloud_done, palette.successBtnBg);
    }
    return (Icons.cloud_outlined, palette.sidebarLabelSecondary);
  }
}

class CharacterSaveSyncDialog extends ConsumerWidget {
  final Character character;
  final Future<void> Function() flushLocal;

  const CharacterSaveSyncDialog({
    super.key,
    required this.character,
    required this.flushLocal,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = Theme.of(context).extension<DmToolColors>()!;
    final hasCloud = ref.watch(hasAccountProvider);

    DateTime? updatedAt;
    try {
      updatedAt = DateTime.parse(character.updatedAt);
    } catch (_) {}

    return ReadingText(child: Dialog(
      shape: RoundedRectangleBorder(borderRadius: context.dmRadius(12)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420, maxHeight: 560),
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      hasCloud ? Icons.cloud_sync : Icons.save,
                      size: 20,
                      color: palette.tabActiveText,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      L10n.of(context)!.saveAndSync,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: palette.tabActiveText,
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      icon: const Icon(Icons.close, size: 18),
                      onPressed: () => Navigator.pop(context),
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.zero,
                      constraints:
                          const BoxConstraints(minWidth: 28, minHeight: 28),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // Active character info
                _sectionLabel(palette, character.entity.name.isEmpty
                    ? 'Character'
                    : character.entity.name),
                const SizedBox(height: 6),
                SaveInfoSection(
                  localUpdatedAt: updatedAt,
                ),
                if (hasCloud) ...[
                  const SizedBox(height: 12),
                  CharacterOnlineRow(
                      palette: palette, characterId: character.id),
                ],
              ],
            ),
          ),
        ),
      ),
    ));
  }

  Widget _sectionLabel(DmToolColors palette, String text) => Text(
        text,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: palette.sidebarLabelSecondary,
          letterSpacing: 0.5,
        ),
      );

}

/// E5/E6: header stat-chip strip with scoped name watches. Watches the
/// entity provider via `.select` so only the two resolved names trigger a
/// rebuild — the rest of the editor frame doesn't repaint this strip.
class _StatChipsHeader extends ConsumerWidget {
  final Character character;
  final DmToolColors palette;

  /// UI-1: AC resolved once by the editor and passed in, so this strip no
  /// longer re-runs the full resolver (UI-2: nor spreads the whole SRD map).
  final int effectiveAc;
  const _StatChipsHeader(
      {required this.character,
      required this.palette,
      required this.effectiveAc});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ids = characterRaceClassIds(character);
    final activeWorldId =
        ref.watch(activeCampaignIdProvider).valueOrNull;
    final useCampaign = character.worldId != null &&
        activeWorldId == character.worldId;

    // Non-builtin source packages the character was built from. Empty map (and
    // no extra watch) for builtin-only characters, so UI-2's scoped selects
    // still hold for the common case.
    final pkgEntities =
        withCharacterPackages(ref.watch, const <String, Entity>{}, character);

    // [fallback] = yumuşak ref zarfındaki ham ad; id çözülemezse çip onu
    // gösteriyor (paketlenmiş dünyadan gelen PC'lerde species/class id'ye
    // çözülmemiş olabiliyor).
    // SRD içerik çevirisi: çipler bu cihazın dilinde (yalnızca görüntü).
    final tx = ref.watch(contentTranslatorProvider);
    String resolve(String? id, [String? fallback]) {
      if (id == null) return fallback ?? '—';
      (String, String, bool)? key(Map<String, Entity> m) {
        final e = m[id];
        return e == null || e.name.isEmpty
            ? null
            : (e.categorySlug, e.name, isSrdCard(e.source));
      }

      if (useCampaign) {
        final hit = ref.watch(entityProvider.select(key));
        if (hit != null) return tx.forCard(hit.$3).tr(hit.$1, hit.$2);
      }
      final builtin = ref.watch(builtinSrdEntitiesProvider.select(key));
      if (builtin != null) return tx.forCard(builtin.$3).tr(builtin.$1, builtin.$2);
      final pkg = key(pkgEntities);
      if (pkg != null) return tx.forCard(pkg.$3).tr(pkg.$1, pkg.$2);
      return fallback ?? '—';
    }

    // On phone the header is squeezed by the 200-px portrait, so the chip
    // strip routinely overflowed when the full-size font wrapped onto extra
    // rows. Render the compact variant and allow horizontal scroll so chips
    // can extend off-screen instead of pushing layout around.
    final isPhone = getScreenType(context) == ScreenType.phone;
    // UI-1/UI-2: AC comes from the single resolve in _buildCardBody (against
    // the live working copy, so equip toggles stay fresh). This strip no longer
    // re-runs the ~1500-line resolver nor spreads the full builtin SRD map on
    // every editor `_mutate`.
    return RepaintBoundary(
      child: CharacterStatChips(
        lines: characterStatLinesWithNames(
          l10n: L10n.of(context)!,
          character,
          raceName: resolve(ids.raceId,
              ids.raceName == null ? null : tx.tr('species', ids.raceName!)),
          className: resolve(ids.classId,
              ids.className == null ? null : tx.tr('class', ids.className!)),
          subspeciesName: () {
            final raw = character.entity.fields['subspecies_id'];
            if (raw is! String || raw.isEmpty) return '';
            final n = resolve(raw);
            return n == '—' ? '' : n;
          }(),
          effectiveAc: effectiveAc,
          ownerLabel: resolveCharacterOwnerLabel(ref, character),
        ),
        palette: palette,
        compact: isPhone,
        scrollHorizontally: isPhone,
      ),
    );
  }
}

/// Pending upgrades panel shown at the top of the level-up class
/// picker dialog. Every pending choice (including dismissed ones) is
/// rendered as an actionable Resolve chip. Dismiss only hides the `!`
/// badge on card field tiles — it never removes an upgrade from this
/// list. Pendings disappear here only when actually resolved.
class _UpgradesPanel extends StatelessWidget {
  final Character character;
  final DmToolColors palette;
  final void Function(PendingChoice) onResolve;

  const _UpgradesPanel({
    required this.character,
    required this.palette,
    required this.onResolve,
  });

  @override
  Widget build(BuildContext context) {
    final raw = character.entity.fields['pending_choices'];
    final all = readPendingChoices(raw);
    if (all.isEmpty) return const SizedBox.shrink();
    final orange = palette.isStyled
        ? palette.legible(Colors.orange)
        : Colors.orange;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: Colors.orange.withValues(alpha: 0.06),
          border: Border.all(color: Colors.orange.withValues(alpha: 0.5)),
          borderRadius: context.dmRadius(8),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.upgrade, size: 14, color: orange),
                const SizedBox(width: 6),
                Text(
                  L10n.of(context)!.charUpgradesPending('${all.length}'),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: orange,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                for (final p in all)
                  if (paletteOf(context).isStyled)
                    InkWell(
                      onTap: () => onResolve(p),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                pendingChoiceLabel(context, p),
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            Icon(
                              Icons.chevron_right,
                              size: 18,
                              color: paletteOf(context).accentInk,
                            ),
                          ],
                        ),
                      ),
                    )
                  else
                  ActionChip(
                    label: Text(pendingChoiceLabel(context, p)),
                    avatar: const Icon(Icons.priority_high,
                        size: 14, color: Colors.orange),
                    onPressed: () => onResolve(p),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

