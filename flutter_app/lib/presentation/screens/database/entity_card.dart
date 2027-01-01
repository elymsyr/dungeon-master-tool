import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../widgets/styled_layouts.dart';
import '../../../core/utils/screen_type.dart';
import '../../../application/providers/builtin_package_provider.dart';
import '../../../application/providers/content_translator_provider.dart';
import '../../../application/providers/entity_provider.dart';
import '../../../application/providers/free_character_provider.dart'
    show freeReachedLevelsProvider;
import '../../../application/providers/shared_entity_provider.dart';
import '../../../application/providers/projection_provider.dart';
import '../../../application/providers/role_provider.dart';
import '../../../application/providers/pinned_entity_provider.dart';
import '../../../application/services/entity_image_upload.dart';
import '../../../application/services/entity_share_prepare.dart';
import '../../../domain/entities/online/world_role.dart';
import '../../../domain/entities/entity.dart';
import '../../../domain/entities/schema/entity_category_schema.dart';
import '../../../domain/entities/schema/field_group.dart';
import '../../../domain/entities/schema/field_schema.dart';
import '../../../domain/services/content_translator.dart';
import '../../../domain/services/free_grants.dart';
import '../../../domain/services/free_template.dart' show isFreeTemplate;
import '../../../domain/value_objects/asset_ref.dart';
import '../../theme/dm_tool_colors.dart';
import '../characters/free_level_dialogs.dart' show confirmRemoveGranted;
import '../../widgets/asset_ref_image.dart';
import '../../widgets/quota_snackbar.dart';
import '../../widgets/field_widgets/field_widget_factory.dart';
import '../../widgets/field_widgets/entity_link.dart' show navigateToEntity;
import '../../widgets/markdown_text_area.dart';
import '../../widgets/perf/image_cache_size.dart';
import '../../widgets/projection/projectable.dart';
import '../../l10n/app_localizations.dart';
import '../../../application/providers/combat_provider.dart';
import '../../widgets/dice/dice_fab.dart';
import '../../widgets/field_widgets/entity_link.dart' show entityPreviewHandler;
import '../../widgets/srd_text.dart';
import '../../widgets/styled/card_page.dart';
import '../map/world_map_screen.dart' show mapIconFromName;

/// Module-level cache: sorted/filtered field schema lists per category.
/// Key: identity of EntityCategorySchema. Cleared automatically when category
/// instance is replaced (template reload, schema edit) since the new instance
/// never matches an old key. Avoids re-sorting N fields on every build.
class _SchemaFieldCache {
  final List<FieldSchema> visibleSorted;
  final List<FieldSchema> ungrouped;
  final Map<String, List<FieldSchema>> grouped;
  final List<FieldGroup> sortedGroups;
  _SchemaFieldCache({
    required this.visibleSorted,
    required this.ungrouped,
    required this.grouped,
    required this.sortedGroups,
  });
}

final Expando<_SchemaFieldCache> _schemaCache = Expando();

/// Module cache for the row-split layout of grouped multi-column fields.
/// Key: identity of the field-list (stable from _SchemaFieldCache).
final Expando<List<List<FieldSchema>>> _gridRowsCache = Expando();

List<List<FieldSchema>> splitFieldRows(
  List<FieldSchema> fields,
  int gridColumns, {
  bool useCache = true,
}) {
  if (useCache) {
    final cached = _gridRowsCache[fields];
    if (cached != null) return cached;
  }
  final rows = <List<FieldSchema>>[];
  var colsUsed = 0;
  var currentRow = <FieldSchema>[];
  for (final field in fields) {
    final span = field.gridColumnSpan.clamp(1, gridColumns);
    if (colsUsed + span > gridColumns && currentRow.isNotEmpty) {
      rows.add(currentRow);
      currentRow = [];
      colsUsed = 0;
    }
    currentRow.add(field);
    colsUsed += span;
  }
  if (currentRow.isNotEmpty) rows.add(currentRow);
  if (useCache) _gridRowsCache[fields] = rows;
  return rows;
}

/// Read-only visibility test — empty fields are skipped so cards render
/// only the data the entity actually has. Edit mode shows everything so
/// users can fill blanks in.
bool _isFieldVisibleInReadOnly(FieldSchema f, dynamic v) {
  if (v == null) return false;
  if (v is bool) return v;
  if (v is num) return true;
  if (v is String) return v.isNotEmpty;
  if (v is List) return v.isNotEmpty;
  if (v is Map) {
    if (v.isEmpty) return false;
    if (v.containsKey('count')) {
      final c = v['count'];
      return c is num && c > 0;
    }
    if (v.containsKey('rows')) {
      final r = v['rows'];
      return r is List && r.isNotEmpty;
    }
    return v.values.any((vv) {
      if (vv == null) return false;
      if (vv is String) return vv.isNotEmpty;
      if (vv is List) return vv.isNotEmpty;
      if (vv is Map) return vv.isNotEmpty;
      if (vv is bool) return vv;
      return true;
    });
  }
  return true;
}

_SchemaFieldCache _getSchemaCache(EntityCategorySchema cat) {
  final cached = _schemaCache[cat];
  if (cached != null) return cached;
  final visible =
      cat.fields.where((f) => f.visibility != FieldVisibility.private_).toList()
        ..sort((a, b) => a.orderIndex.compareTo(b.orderIndex));
  final ungrouped = visible.where((f) => f.groupId == null).toList();
  final grouped = <String, List<FieldSchema>>{};
  for (final f in visible) {
    if (f.groupId != null) {
      (grouped[f.groupId!] ??= []).add(f);
    }
  }
  final sortedGroups = cat.fieldGroups.toList()
    ..sort((a, b) => a.orderIndex.compareTo(b.orderIndex));
  final result = _SchemaFieldCache(
    visibleSorted: visible,
    ungrouped: ungrouped,
    grouped: grouped,
    sortedGroups: sortedGroups,
  );
  _schemaCache[cat] = result;
  return result;
}

/// Schema-driven entity card — Python ui/widgets/npc_sheet.py karşılığı.
/// Sol kenarlık kategori renginde, tüm alanlar tema-uyumlu.
class EntityCard extends ConsumerStatefulWidget {
  final String entityId;
  final EntityCategorySchema? categorySchema;
  final bool readOnly;

  /// Hint passed down to relation widgets so a tap on a referenced entity
  /// opens it in the OPPOSITE panel rather than replacing the current
  /// card. Null = no hint, navigation goes to the default panel.
  final String? panelId;

  /// Called after this entity is successfully deleted. Lets a tabbed host
  /// (DatabaseScreen) close the tab instead of leaving a dangling
  /// "Entity not found" page behind the delete dialog.
  final VoidCallback? onDeleted;

  const EntityCard({
    required this.entityId,
    this.categorySchema,
    this.readOnly = true,
    this.panelId,
    this.onDeleted,
    super.key,
  });

  @override
  ConsumerState<EntityCard> createState() => _EntityCardState();
}

class _EntityCardState extends ConsumerState<EntityCard> {
  late TextEditingController _nameController;
  late TextEditingController _descController;
  late TextEditingController _sourceController;
  late TextEditingController _tagsController;
  late TextEditingController _dmNotesController;

  /// Okuma modunda açıklamanın gösterilen (çevrilmiş) hali. Kayıt yolu
  /// (açıklamanın `onChanged`'i) yalnızca [_descController]'ı okur — çeviri
  /// veriye sızmaz (srd-tr K3).
  late TextEditingController _descViewController;

  /// Cached scoped theme — invalidated only when palette flag flips.
  ThemeData? _cachedCardTheme;
  ThemeData? _cachedBaseTheme;
  bool? _cachedBorderlessFlag;

  /// Subtitle memo — invalidated when entity reference changes.
  /// Entity is immutable (Freezed) ⇒ identity check suffices for staleness.
  Entity? _subtitleEntity;
  EntityCategorySchema? _subtitleCat;
  ContentTranslator? _subtitleTx;
  String? _cachedSubtitle;

  /// Portrait gallery's currently-shown image index — surfaced by
  /// [_PortraitGallery] so the world menu's "Project image" projects the
  /// image the user is actually looking at.
  int _currentImageIndex = 0;

  final FocusNode _nameFocus = FocusNode();
  final FocusNode _descFocus = FocusNode();
  final FocusNode _sourceFocus = FocusNode();
  final FocusNode _tagsFocus = FocusNode();
  final FocusNode _dmNotesFocus = FocusNode();

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController();
    _descController = TextEditingController();
    _sourceController = TextEditingController();
    _tagsController = TextEditingController();
    _dmNotesController = TextEditingController();
    _descViewController = TextEditingController();
  }

  Timer? _updateTimer;
  Entity Function(Entity)? _pendingBuild;

  /// Debounced provider update — avoids rebuilding the entire widget tree
  /// on every keystroke. The TextEditingController holds the current value
  /// so the UI stays responsive while the provider update is delayed.
  ///
  /// Edits made inside one window compose: each applies on top of the
  /// previous one, so editing two fields within 300 ms keeps both.
  void _debouncedProviderUpdate(Entity Function(Entity) edit) {
    _updateTimer?.cancel();
    final prev = _pendingBuild;
    _pendingBuild = prev == null ? edit : (e) => edit(prev(e));
    _updateTimer = Timer(const Duration(milliseconds: 300), () {
      if (!mounted) return;
      final entity = _takePendingUpdate();
      if (entity != null) ref.read(entityProvider.notifier).update(entity);
    });
  }

  /// Cancels the debounce and builds the pending edit — name/description
  /// fields and schema fields (`_updateField`) alike.
  Entity? _takePendingUpdate() {
    _updateTimer?.cancel();
    final build = _pendingBuild;
    _pendingBuild = null;
    final entity = ref.read(entityProvider)[widget.entityId];
    return build == null || entity == null ? null : build(entity);
  }

  /// Flushes a pending edit when the card closes. Not in [dispose]: Riverpod
  /// forbids `ref` there, which used to drop the last edit. The write itself
  /// waits for a microtask — the tree is mid-build during deactivate.
  @override
  void deactivate() {
    final entity = _takePendingUpdate();
    if (entity != null) {
      final notifier = ref.read(entityProvider.notifier);
      scheduleMicrotask(() => notifier.update(entity));
    }
    super.deactivate();
  }

  @override
  void dispose() {
    _updateTimer?.cancel();
    _nameController.dispose();
    _descController.dispose();
    _sourceController.dispose();
    _tagsController.dispose();
    _dmNotesController.dispose();
    _descViewController.dispose();
    _nameFocus.dispose();
    _descFocus.dispose();
    _sourceFocus.dispose();
    _tagsFocus.dispose();
    _dmNotesFocus.dispose();
    super.dispose();
  }

  /// Sync controller text only when the field is not focused (to avoid
  /// overwriting user input mid-keystroke).
  void _syncIfNotFocused(
    TextEditingController ctrl,
    FocusNode focus,
    String newValue,
  ) {
    if (!focus.hasFocus && ctrl.text != newValue) {
      ctrl.text = newValue;
    }
  }

  /// The level system's context when this card lives in a free world and
  /// may carry cards (DESIGN §8.7, V30); null elsewhere.
  GrantContext? _grantContext(Entity entity) {
    final schema = ref.read(worldSchemaProvider);
    if (!isFreeTemplate(schema)) return null;
    final cat = schema.categories
        .where((c) => c.slug == entity.categorySlug)
        .firstOrNull;
    if (cat == null) return null;
    return GrantContext(
      carrier: cat,
      categories: schema.categories,
      entities: ref.read(entityProvider),
    );
  }

  /// A card carrying cards: a change to its lists applies their Grants (no
  /// summary, V30) and offers to take back labelled cards nothing grants
  /// any more (V12).
  Future<void> _settleCarried(
    GrantContext ctx,
    Map<String, dynamic> Function(Map<String, dynamic>) change,
  ) async {
    final current =
        _takePendingUpdate() ?? ref.read(entityProvider)[widget.entityId];
    if (current == null) return;
    final result = settleGrants(current.fields, change(current.fields), ctx);
    ref
        .read(entityProvider.notifier)
        .update(current.copyWith(fields: result.fields));
    if (result.stale.isEmpty || !mounted) return;
    if (await confirmRemoveGranted(
          context,
          ids: result.stale,
          entities: ctx.entities,
        ) &&
        mounted) {
      await _settleCarried(ctx, (f) => withoutCards(f, result.stale, ctx));
    }
  }

  void _updateField(String fieldKey, dynamic value) {
    _debouncedProviderUpdate((entity) {
      final newFields = Map<String, dynamic>.from(entity.fields);
      newFields[fieldKey] = value;
      return entity.copyWith(fields: newFields);
    });
  }

  @override
  Widget build(BuildContext context) {
    // Watch only this specific entity — not the entire map
    final entity = ref.watch(
      entityProvider.select((map) => map[widget.entityId]),
    );
    if (entity == null) {
      return Center(child: Text(L10n.of(context)!.sessionEntityNotFound));
    }

    final palette = Theme.of(context).extension<DmToolColors>()!;

    // Oyuncu görünümü: dmOnly alanlar ve DM Notes render EDİLMEZ. Veri
    // cihaza gelmiş olabilir (paket kartları tam gövdeyle kurulu) — burası
    // görüntülenmeyi kesen kapı.
    final isPlayer = ref.watch(isPlayerViewProvider);

    // Re-resolve category from the live entity.categorySlug so a sync that
    // rewrites an entity's slug (e.g., package re-install with a renamed
    // category) doesn't strand the open card with a stale schema lookup
    // and render an empty body.
    final widgetCat = widget.categorySchema;
    final cat = widgetCat != null && widgetCat.slug == entity.categorySlug
        ? widgetCat
        : ref
              .read(worldSchemaProvider)
              .categories
              .where((c) => c.slug == entity.categorySlug)
              .firstOrNull;

    // Controller sync — only update when the field is not focused
    _syncIfNotFocused(_nameController, _nameFocus, entity.name);
    _syncIfNotFocused(_descController, _descFocus, entity.description);
    _syncIfNotFocused(_dmNotesController, _dmNotesFocus, entity.dmNotes);
    _syncIfNotFocused(_sourceController, _sourceFocus, entity.source);
    final tagsStr = entity.tags.join(', ');
    _syncIfNotFocused(_tagsController, _tagsFocus, tagsStr);

    // SRD içerik çevirisi (docs/srd-tr): okuma modunda ad + açıklama.
    final tx = ref.watch(contentTranslatorProvider).forCard(isSrdCard(entity.source));
    final scope = entity.categorySlug;
    if (widget.readOnly) {
      final d = tx.tr(scope, entity.description);
      if (_descViewController.text != d) _descViewController.text = d;
    }

    final String subtitle;
    if (cat == null) {
      subtitle = '';
    } else if (identical(_subtitleEntity, entity) &&
        identical(_subtitleCat, cat) &&
        identical(_subtitleTx, tx) &&
        _cachedSubtitle != null) {
      subtitle = _cachedSubtitle!;
    } else {
      subtitle = _buildSubtitle(entity, cat);
      _subtitleEntity = entity;
      _subtitleCat = cat;
      _subtitleTx = tx;
      _cachedSubtitle = subtitle;
    }
    final hasPortrait = entity.imagePath.isNotEmpty || entity.images.isNotEmpty;

    final baseTheme = Theme.of(context);
    if (!identical(_cachedBaseTheme, baseTheme) ||
        _cachedBorderlessFlag != palette.cardBorderlessInputs) {
      _cachedBaseTheme = baseTheme;
      _cachedBorderlessFlag = palette.cardBorderlessInputs;
      _cachedCardTheme = palette.cardBorderlessInputs
          ? baseTheme.copyWith(
              inputDecorationTheme: baseTheme.inputDecorationTheme.copyWith(
                filled: false,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 4,
                  vertical: 6,
                ),
              ),
            )
          : baseTheme;
    }
    final cardTheme = _cachedCardTheme!;

    if (palette.isStyled && widget.readOnly) {
      return Theme(
        data: cardTheme,
        child: _styledPage(entity, cat, palette, tx, subtitle, isPlayer),
      );
    }

    final showPortraitSlot = hasPortrait || !widget.readOnly;
    final portrait = showPortraitSlot
        ? _PortraitGallery(
            images: [
              if (entity.imagePath.isNotEmpty) entity.imagePath,
              ...entity.images,
            ],
            entityName: entity.name,
            readOnly: widget.readOnly,
            palette: palette,
            onImagesChanged: (newImages) {
              ref
                  .read(entityProvider.notifier)
                  .update(entity.copyWith(imagePath: '', images: newImages));
            },
            onIndexChanged: (i) => setState(() => _currentImageIndex = i),
          )
        : null;
    // On phones, stacking image-on-top frees up horizontal room for the name
    // field, which otherwise gets crushed next to the 200px portrait.
    final stackHeaderVertical = isPhone(context) && portrait != null;
    final infoColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
                // Name + project button row
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: widget.readOnly
                          ? Text(
                              entity.name.isEmpty
                                  ? '(Unnamed)'
                                  : tx.tr(scope, entity.name),
                              style: TextStyle(
                                fontFamily: palette.headingFont,
                                fontSize: 30,
                                fontWeight: FontWeight.bold,
                                color: palette.srdHeadingRed,
                                height: 1.1,
                                letterSpacing: palette.cardHeadingUppercase
                                    ? 1.2
                                    : 0,
                              ),
                            )
                          : TextFormField(
                              controller: _nameController,
                              focusNode: _nameFocus,
                              style: TextStyle(
                                fontFamily: palette.headingFont,
                                fontSize: 30,
                                fontWeight: FontWeight.bold,
                                color: palette.srdHeadingRed,
                                letterSpacing: palette.cardHeadingUppercase
                                    ? 1.2
                                    : 0,
                              ),
                              decoration: InputDecoration(
                                hintText: L10n.of(context)!.entityNameHint,
                                border: InputBorder.none,
                                isDense: true,
                                filled: false,
                                contentPadding: EdgeInsets.zero,
                              ),
                              onChanged: (v) => _debouncedProviderUpdate(
                                (e) => e.copyWith(name: v),
                              ),
                            ),
                    ),
                    // Pin + world menu share one centre-aligned Row so the
                    // two buttons line up whatever their intrinsic heights.
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        // Pin to the top of the database list. World-level
                        // (rides along on share/download) — see
                        // `pinnedEntityIdsProvider`.
                        Builder(builder: (_) {
                          final pinned = ref
                              .watch(pinnedEntityIdsProvider)
                              .contains(widget.entityId);
                          // Standard density: the theme's compact default
                          // shrinks the hit box below the world menu's 32 px.
                          return SizedBox.square(
                            dimension: 32,
                            child: IconButton(
                            visualDensity: VisualDensity.standard,
                            icon: Icon(
                              pinned
                                  ? Icons.push_pin
                                  : Icons.push_pin_outlined,
                              size: 18,
                              color: palette.srdHeadingRed,
                            ),
                            tooltip: pinned ? L10n.of(context)!.btnUnpin : L10n.of(context)!.pinToTop,
                            iconSize: 18,
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(
                              minWidth: 32,
                              minHeight: 32,
                            ),
                            onPressed: () => ref
                                .read(pinnedEntityIdsProvider.notifier)
                                .toggle(widget.entityId),
                            ),
                          );
                        }),
                        // All projection / share controls live in one menu.
                        _EntityWorldMenu(
                          entityId: widget.entityId,
                          entity: entity,
                          currentImageIndex: _currentImageIndex,
                        ),
                      ],
                    ),
                  ],
                ),
                // Subtitle (italic muted) — e.g. "Level 2 Evocation (Wizard)"
                if (subtitle.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontFamily: palette.headingFont,
                      fontSize: 15,
                      fontStyle: FontStyle.italic,
                      color: palette.srdSubtitle,
                    ),
                  ),
                ],
                const SizedBox(height: 6),
                if (palette.cardShowRule)
                  Container(height: 1, color: palette.srdRule),
                const SizedBox(height: 10),
                // Description (bigger ink)
                MarkdownTextArea(
                  controller:
                      widget.readOnly ? _descViewController : _descController,
                  focusNode: _descFocus,
                  readOnly: widget.readOnly,
                  minLines: widget.readOnly ? null : 3,
                  textStyle: TextStyle(
                    fontSize: 16,
                    color: palette.srdInk,
                    height: 1.45,
                  ),
                  decoration: InputDecoration(
                    hintText: L10n.of(context)!.markdownMentionHint,
                    border: InputBorder.none,
                    isDense: true,
                    filled: false,
                    contentPadding: EdgeInsets.zero,
                    hintStyle: TextStyle(
                      color: palette.srdSubtitle,
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                  onChanged: (v) => _debouncedProviderUpdate(
                    (e) => e.copyWith(description: v),
                  ),
                ),
                const SizedBox(height: 10),
                // Source + Tags (link icon prefix when entity is
                // linked to a package)
                _SourceTagsRow(
                  sourceController: _sourceController,
                  sourceFocus: _sourceFocus,
                  tagsController: _tagsController,
                  tagsFocus: _tagsFocus,
                  readOnly: widget.readOnly,
                  palette: palette,
                  linked: entity.linked,
                  onSourceChanged: (v) => _debouncedProviderUpdate(
                    (e) => e.copyWith(source: v),
                  ),
                  onTagsChanged: (v) {
                    final tags = v
                        .split(',')
                        .map((t) => t.trim())
                        .where((t) => t.isNotEmpty)
                        .toList();
                    _debouncedProviderUpdate(
                      (e) => e.copyWith(tags: tags),
                    );
          },
        ),
      ],
    );

    // Gallery: the picture leads, full width. Rulebook: a small plate beside
    // the title. Classic keeps the stacked portrait.
    final artPath = entity.imagePath.isNotEmpty
        ? entity.imagePath
        : (entity.images.isEmpty ? '' : entity.images.first);
    final styledHeader =
        isPhone(context) &&
        widget.readOnly &&
        artPath.isNotEmpty &&
        palette.layout != LayoutStyle.klasik;
    final heroArt = styledHeader && palette.layout == LayoutStyle.vitrin;
    final plate = styledHeader && palette.layout == LayoutStyle.kitap;

    final children = <Widget>[
      // === HEADER: portrait + name/subtitle/desc/source. Row on tablet+,
      // image-on-top Column on phone so the name field has room to breathe.
      if (heroArt)
        infoColumn
      else if (plate)
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: infoColumn),
            const SizedBox(width: 12),
            ClipRRect(
              borderRadius: palette.r(6),
              child: SizedBox(
                width: 112,
                height: 150,
                child: styledArt(artPath, palette, icon: Icons.person),
              ),
            ),
          ],
        )
      else if (stackHeaderVertical)
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(child: portrait),
            const SizedBox(height: 12),
            infoColumn,
          ],
        )
      else
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (portrait != null) ...[
              portrait,
              const SizedBox(width: 16),
            ],
            Expanded(child: infoColumn),
          ],
        ),

      const SizedBox(height: 16),

      // === SCHEMA-DRIVEN FIELDS ===
      if (cat != null) ..._buildSchemaFields(entity, cat, palette, isPlayer),

      // === DM NOTES — heading + rule, no boxed border. Oyuncuda yok. ===
      if (!isPlayer) ...[
        const SizedBox(height: 8),
        EntityCardSectionHeading(
          title: L10n.of(context)!.dmNotesTitle,
          palette: palette,
          leadingIcon: Icons.lock,
        ),
        const SizedBox(height: 6),
        MarkdownTextArea(
          controller: _dmNotesController,
          focusNode: _dmNotesFocus,
          readOnly: widget.readOnly,
          maxLines: widget.readOnly ? null : 4,
          textStyle: TextStyle(fontSize: 13, color: palette.srdInk, height: 1.4),
          decoration: InputDecoration(
            hintText: L10n.of(context)!.dmNotesPrivateHint,
            border: InputBorder.none,
            isDense: true,
            contentPadding: EdgeInsets.zero,
            filled: false,
            hintStyle: TextStyle(color: palette.sidebarLabelSecondary),
          ),
          onChanged: (v) => _debouncedProviderUpdate(
            (e) => e.copyWith(dmNotes: v),
          ),
        ),
      ],

      // === DELETE BUTTON ===
      if (!widget.readOnly) ...[
        const SizedBox(height: 24),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            OutlinedButton.icon(
              onPressed: () {
                final notifier = ref.read(entityProvider.notifier);
                final pending = _takePendingUpdate();
                if (pending != null) notifier.update(pending);
                final id = notifier.duplicate(entity.id);
                if (id != null) navigateToEntity(ref, id, context: context);
              },
              icon: const Icon(Icons.copy_outlined, size: 16),
              label: Text(L10n.of(context)!.btnDuplicate),
            ),
            const SizedBox(width: 8),
            FilledButton.icon(
              onPressed: () {
                showDialog(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: Text(L10n.of(context)!.entityDeleteTitle),
                    content: Text(
                      L10n.of(context)!.entityDeleteConfirm(entity.name),
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: Text(L10n.of(context)!.btnCancel),
                      ),
                      FilledButton(
                        onPressed: () {
                          final ok = ref
                              .read(entityProvider.notifier)
                              .delete(entity.id);
                          Navigator.pop(ctx);
                          if (ok) {
                            widget.onDeleted?.call();
                          } else {
                            ScaffoldMessenger.of(context)
                              ..hideCurrentSnackBar()
                              ..showSnackBar(SnackBar(
                                content: Text(
                                  L10n.of(context)!.entityBuiltinNoDelete,
                                ),
                              ));
                          }
                        },
                        style: FilledButton.styleFrom(
                          backgroundColor: palette.dangerBtnBg,
                          foregroundColor: palette.dangerBtnText,
                        ),
                        child: Text(L10n.of(context)!.btnDelete),
                      ),
                    ],
                  ),
                );
              },
              icon: const Icon(Icons.delete_outline, size: 16),
              label: Text(L10n.of(context)!.btnDelete),
              style: FilledButton.styleFrom(
                backgroundColor: palette.dangerBtnBg,
                foregroundColor: palette.dangerBtnText,
              ),
            ),
          ],
        ),
      ],
    ];

    return Theme(
      data: cardTheme,
      child: Container(
        color: palette.srdParchment,
        // Not a lazy ListView: see the note in character_editor_screen.
        child: SingleChildScrollView(
          padding: heroArt
              ? EdgeInsets.zero
              : const EdgeInsets.fromLTRB(28, 24, 28, 24),
          child: heroArt
              ? Stack(
                  children: [
                    SizedBox(
                      height: 360,
                      width: double.infinity,
                      child: styledArt(artPath, palette),
                    ),
                    Container(
                      margin: const EdgeInsets.only(top: 320),
                      padding: const EdgeInsets.fromLTRB(22, 22, 22, 24),
                      decoration: BoxDecoration(
                        color: palette.srdParchment,
                        borderRadius: BorderRadius.vertical(
                          top: Radius.circular(palette.rad(16)),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final c in children) RepaintBoundary(child: c),
                        ],
                      ),
                    ),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final c in children) RepaintBoundary(child: c),
                  ],
                ),
        ),
      ),
    );
  }

  /// Read mode in the Rulebook and the Gallery: fields sorted into short
  /// facts and parts that draw themselves, laid out by [StyledCardPage].
  Widget _styledPage(
    Entity entity,
    EntityCategorySchema? cat,
    DmToolColors palette,
    ContentTranslator tx,
    String subtitle,
    bool isPlayer,
  ) {
    final l10n = L10n.of(context)!;
    final labels = ref.read(contentTranslatorProvider);
    final free = isFreeTemplate(ref.read(worldSchemaProvider));
    final sections = <CardSection>[];
    if (cat != null) {
      final cache = _getSchemaCache(cat);
      void add(String title, List<FieldSchema> fields) {
        final facts = <CardFact>[];
        final blocks = <CardBlock>[];
        for (final f in fieldsVisibleToRole(fields, isPlayer: isPlayer)) {
          if (!_shownInReadMode(f, entity, free)) continue;
          // Some packs repeat the description in a field of its own.
          final text = entity.fields[f.fieldKey];
          if (text is String &&
              text.length > 40 &&
              text.trim() == entity.description.trim()) {
            continue;
          }
          final fact = _factOf(f, entity, tx, free);
          if (fact != null) {
            facts.add(fact);
            continue;
          }
          final reading = _isReading(f, entity);
          blocks.add(
            CardBlock(
              tx.field(f).label,
              _buildFieldWidget(
                reading ? f.copyWith(label: '') : f,
                entity,
                palette,
              ),
              reading: reading,
            ),
          );
        }
        if (facts.isNotEmpty || blocks.isNotEmpty) {
          sections.add(CardSection(title, facts, blocks));
        }
      }

      add('', cache.ungrouped);
      for (final g in cache.sortedGroups) {
        add(
          labels.tr(ContentTranslator.schemaScope, g.name),
          cache.grouped[g.groupId] ?? const [],
        );
      }
    }

    // What the line under the name already says is not said twice.
    final said = subtitle.toLowerCase();
    bool isSaid(CardFact f) =>
        f.values.isNotEmpty &&
        !f.numeric &&
        said.isNotEmpty &&
        f.values.every(
          (v) => v.text.length > 2 && said.contains(v.text.toLowerCase()),
        );
    final pool = [
      for (final s in sections) ...s.facts.where((f) => !isSaid(f)),
    ];
    // Key values come from the template: its first numbers, or, where a card
    // has none, its first short values.
    bool short(CardFact f, int n) =>
        f.values.length == 1 && f.text.length <= n && f.label.length <= 18;
    final numbers = pool.where((f) => f.numeric && short(f, 7)).toList();
    final List<CardFact> highlights = numbers.length >= 2
        ? numbers.take(4).toList()
        : pool.where((f) => short(f, 26)).take(4).toList();

    final combat = ref.read(combatProvider.notifier);
    final canFight = !isPlayer && combat.canAddToEncounter(entity.id);

    return StyledCardPage(
      kind: entity.categorySlug,
      name: entity.name.isEmpty
          ? l10n.lblUnknown
          : tx.tr(entity.categorySlug, entity.name),
      subtitle: subtitle,
      icon: cat == null ? Icons.article_outlined : mapIconFromName(cat.icon),
      images: [
        if (entity.imagePath.isNotEmpty) entity.imagePath,
        ...entity.images,
      ],
      onImage: (i) => setState(() => _currentImageIndex = i),
      highlights: highlights,
      description: entity.description.isEmpty
          ? null
          : CardText(tx.tr(entity.categorySlug, entity.description)),
      sections: [
        for (final s in sections)
          CardSection(
            s.title,
            [
              for (final f in s.facts)
                if (!highlights.contains(f) && !isSaid(f)) f,
            ],
            s.blocks,
          ),
      ],
      notes: isPlayer || entity.dmNotes.isEmpty
          ? null
          : CardText(entity.dmNotes),
      colophon: [
        if (entity.source.isNotEmpty) l10n.cardSourceLine(entity.source),
        if (entity.tags.isNotEmpty) entity.tags.join(', '),
        if (entity.linked) l10n.cardFromPackage,
      ].join(' · '),
      marks: [
        Builder(
          builder: (_) {
            final pinned = ref
                .watch(pinnedEntityIdsProvider)
                .contains(widget.entityId);
            return IconButton(
              icon: Icon(
                pinned ? Icons.push_pin : Icons.push_pin_outlined,
                color: pinned ? palette.headInk : palette.tabActiveText,
              ),
              iconSize: 20,
              tooltip: pinned ? l10n.btnUnpin : l10n.pinToTop,
              onPressed: () => ref
                  .read(pinnedEntityIdsProvider.notifier)
                  .toggle(widget.entityId),
            );
          },
        ),
        _EntityWorldMenu(
          entityId: widget.entityId,
          entity: entity,
          currentImageIndex: _currentImageIndex,
        ),
      ],
      onFight: !canFight
          ? null
          : () {
              final ready = ref.read(combatProvider).activeEncounter != null;
              if (ready) combat.addCombatantFromEntity(entity.id);
              ScaffoldMessenger.of(context)
                ..hideCurrentSnackBar()
                ..showSnackBar(
                  SnackBar(
                    duration: const Duration(seconds: 2),
                    content: Text(
                      ready
                          ? l10n.cardAddedToBattle(entity.name)
                          : l10n.cardNoBattle,
                    ),
                  ),
                );
            },
    );
  }

  bool _shownInReadMode(FieldSchema f, Entity entity, bool free) {
    // The Pool stores only spent values; what fills it is granted.
    if (f.fieldType == FieldType.autoResources) {
      final ctx = _grantContext(entity);
      if (ctx == null) return false;
      final g = computeGrants(entity.fields, ctx);
      return g.resources.isNotEmpty || g.entries.isNotEmpty;
    }
    // Unchecked, it is still there to tick.
    if (free && f.fieldType == FieldType.boolean_) return true;
    return _isFieldVisibleInReadOnly(f, entity.fields[f.fieldKey]);
  }

  List<String> _refIds(dynamic v) {
    final entities = ref.read(entityProvider);
    return [
      if (v is List)
        for (final e in v)
          e is Map && e['id'] is String
              ? e['id'] as String
              : resolveRelationId(e, entities),
    ].where((id) => entities.containsKey(id)).toList();
  }

  /// Parts worth a heading: long text and linked cards that bring their text.
  bool _isReading(FieldSchema f, Entity entity) {
    final v = entity.fields[f.fieldKey];
    if (f.fieldType == FieldType.markdown || f.fieldType == FieldType.textarea) {
      return true;
    }
    return f.isList && f.fieldType == FieldType.relation && !f.hasEquip &&
        _refIds(v).isNotEmpty;
  }

  /// [f] as a short fact, or null when it has to draw itself.
  CardFact? _factOf(
    FieldSchema f,
    Entity entity,
    ContentTranslator tx,
    bool free,
  ) {
    final raw = entity.fields[f.fieldKey];
    final value = tx.value(entity.categorySlug, f, raw);
    final label = tx.field(f).label;
    final entities = ref.read(entityProvider);
    CardValue link(String id) => CardValue(
      srdName(context, entities[id]!),
      onTap: () => navigateToEntity(
        ref,
        id,
        sourcePanel: widget.panelId,
        context: context,
      ),
      onLongPress: entityPreviewHandler(context, ref, id, entities),
    );

    if (f.isList) {
      if (f.fieldType == FieldType.relation && !f.hasEquip) {
        final ids = _refIds(raw);
        // Linked cards with text of their own are read, not listed. Classes
        // and the like carry a whole chapter: their name is enough.
        if (ids.isEmpty ||
            ids.any(
              (id) =>
                  entities[id]!.description.isNotEmpty &&
                  (free ||
                      !noInlineDescCats.contains(entities[id]!.categorySlug)),
            )) {
          return null;
        }
        return CardFact(label, [for (final id in ids.toSet()) link(id)]);
      }
      if (f.fieldType == FieldType.enum_ && value is List) {
        return CardFact(label, [for (final v in value) CardValue('$v')]);
      }
      return null;
    }
    switch (f.fieldType) {
      case FieldType.integer:
      case FieldType.float_:
      case FieldType.characterLevel:
        return CardFact(label, [CardValue('$value')], numeric: true);
      case FieldType.text:
      case FieldType.enum_:
      case FieldType.date:
        final t = '$value';
        if (t.length > 80) return null;
        return CardFact(label, [
          CardValue(t),
        ], numeric: num.tryParse(t) != null);
      case FieldType.dice:
        final t = '$value';
        return CardFact(label, [
          CardValue(
            t,
            onTap: parseDiceNotation(t) == null
                ? null
                : () => rollDiceNotation(context, ref, t, label: label),
          ),
        ]);
      case FieldType.boolean_:
        // In a free world the box stays live outside edit mode.
        return free ? null : CardFact(label, const []);
      case FieldType.tagList:
        if (value is! List) return null;
        return CardFact(label, [for (final v in value) CardValue('$v')]);
      case FieldType.relation:
        final id = resolveRelationId(raw, entities);
        return entities.containsKey(id) ? CardFact(label, [link(id)]) : null;
      case FieldType.rangedSenseList:
        if (value is! List || value.isEmpty) return null;
        final out = <CardValue>[];
        for (final row in value) {
          if (row is! Map) return null;
          final id = resolveRelationId(row['sense_ref'], entities);
          if (!entities.containsKey(id)) return null;
          final sense = link(id);
          out.add(
            CardValue(
              row['range_ft'] == null
                  ? sense.text
                  : '${sense.text} ${row['range_ft']} ft',
              onTap: sense.onTap,
              onLongPress: sense.onLongPress,
            ),
          );
        }
        return CardFact(label, out);
      default:
        return null;
    }
  }

  /// Build the SRD-style italic subtitle line for known categories.
  /// e.g. spell → "Level 2 Evocation (Wizard)", monster → "Large Aberration, Lawful Evil",
  /// magic item → "Wondrous Item, Rare (Requires Attunement)".
  String _buildSubtitle(Entity entity, EntityCategorySchema cat) {
    // Free template: no built-in slug/key subtitles — a field the user
    // deleted must not resurface here (D17). Just the category name.
    if (isFreeTemplate(ref.read(worldSchemaProvider))) {
      return ref
          .read(contentTranslatorProvider)
          .tr(ContentTranslator.schemaScope, cat.name);
    }
    final f = entity.fields;
    final slug = entity.categorySlug.toLowerCase();
    String relName(String key) {
      final entities = ref.read(entityProvider);
      final id = resolveRelationId(f[key], entities);
      if (id.isEmpty) return '';
      return entities[id]?.name ?? '';
    }

    List<String> relNames(String key) {
      final v = f[key];
      if (v is! List) return const [];
      final entities = ref.read(entityProvider);
      return v
          .map((e) => resolveRelationId(e, entities))
          .where((id) => id.isNotEmpty)
          .map((id) => entities[id]?.name ?? '')
          .where((s) => s.isNotEmpty)
          .toList();
    }

    if (slug == 'spells' || slug == 'spell') {
      final level = f['level'];
      final school = relName('school_ref');
      final classes = relNames('class_refs');
      final ritual = f['is_ritual'] == true;
      final lvlText = level == 0 ? 'Cantrip' : 'Level ${level ?? '?'}';
      final base = school.isEmpty ? lvlText : '$lvlText $school';
      final cls = classes.isEmpty ? '' : ' (${classes.join(', ')})';
      return '$base$cls${ritual ? ' (Ritual)' : ''}';
    }
    if (slug == 'monsters' ||
        slug == 'monster' ||
        slug == 'npcs' ||
        slug == 'npc') {
      final size = relName('size_ref');
      final type = relName('creature_type_ref');
      final align = relName('alignment_ref');
      final parts = <String>[];
      if (size.isNotEmpty || type.isNotEmpty) {
        parts.add([size, type].where((s) => s.isNotEmpty).join(' '));
      }
      if (align.isNotEmpty) parts.add(align);
      return parts.join(', ');
    }
    if (slug == 'items' ||
        slug == 'magic_items' ||
        slug == 'magic_item' ||
        slug == 'item') {
      final magicCat = relName('magic_category_ref');
      final rarity = relName('rarity_ref');
      final attune = f['requires_attunement'] == true;
      final parts = [magicCat, rarity].where((s) => s.isNotEmpty).join(', ');
      return '$parts${attune ? ' (Requires Attunement)' : ''}';
    }
    if (slug == 'feats' || slug == 'feat') {
      final fcat = relName('category_ref');
      final repeatable = f['repeatable'] == true;
      return repeatable ? '$fcat Feat (Repeatable)' : '$fcat Feat';
    }
    return ref
        .read(contentTranslatorProvider)
        .tr(ContentTranslator.schemaScope, cat.name);
  }

  Widget _buildFieldWidget(
    FieldSchema field,
    Entity entity,
    DmToolColors palette, {
    bool compact = false,
  }) {
    final fieldValue = entity.fields[field.fieldKey];
    // SRD içerik çevirisi: etiket her modda, değer yalnızca okuma modunda.
    // Çevrilmiş bir değer asla geri yazılmaz (srd-tr K3).
    final tx = ref.read(contentTranslatorProvider).forCard(isSrdCard(entity.source));
    final shown = widget.readOnly
        ? tx.value(entity.categorySlug, field, fieldValue)
        : fieldValue;

    // Inline relation lists in multi-column groups — keep equip-tracked lists
    // (inventory/spells/etc.) in their full Card form regardless of compact.
    final useCompact =
        compact &&
        field.isList &&
        field.fieldType == FieldType.relation &&
        !field.hasEquip;

    // Free world: the card may carry cards (DESIGN §8.5, §8.7).
    final link = field.fieldType == FieldType.relation;
    final list = link && field.isList;
    final grantCtx =
        link ||
            field.fieldType == FieldType.autoResources ||
            field.fieldType == FieldType.progressionTable
        ? _grantContext(entity)
        : null;

    return FieldWidgetFactory.create(
      schema: tx.field(field),
      value: shown,
      readOnly: widget.readOnly,
      // Free world: checkboxes, resources and HP change outside edit mode.
      play: isFreeTemplate(ref.read(worldSchemaProvider)),
      onChanged: !identical(shown, fieldValue)
          ? (_) {}
          : link && grantCtx != null
          ? (v) => _settleCarried(grantCtx, (f) => {...f, field.fieldKey: v})
          : (v) => _updateField(field.fieldKey, v),
      grants: grantCtx != null && field.fieldType == FieldType.autoResources
          ? computeGrants(entity.fields, grantCtx)
          : null,
      reachedLevel:
          grantCtx != null && field.fieldType == FieldType.progressionTable
          ? ref.watch(freeReachedLevelsProvider)[entity.id]
          : null,
      itemCaptions: list && grantCtx != null
          ? {
              for (final MapEntry(key: id, value: l)
                  in grantLabelsOf(entity.fields).entries)
                id: L10n.of(context)!.freeGrantedFromCard(
                  grantCtx.entities[l.from]?.name ?? l.from,
                ),
            }
          : null,
      entities: ref.read(entityProvider),
      ref: ref,
      entityFields: entity.fields,
      entityName: entity.name,
      compact: useCompact,
      panelId: widget.panelId,
      // A free template's skill table reads its stat table from the category.
      categoryFields: field.fieldType == FieldType.skillTable
          ? ref
                    .read(worldSchemaProvider)
                    .categories
                    .where((c) => c.slug == entity.categorySlug)
                    .firstOrNull
                    ?.fields ??
                const []
          : const [],
    );
  }

  Widget _buildGroupGrid(
    List<FieldSchema> fields,
    int gridColumns,
    Entity entity,
    DmToolColors palette, {
    bool cached = true,
  }) {
    // Telefonda 2+ sütun, dar genişlikte field'ları sıkıştırıp edit modunda
    // RenderFlex overflow'a yol açıyor — telefonda her zaman tek sütun.
    final cols = isPhone(context) ? 1 : gridColumns;
    final compactRow = cols > 1;

    if (cols <= 1) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: fields
            .map((f) => _buildFieldWidget(f, entity, palette))
            .toList(),
      );
    }

    // Satır satır böl — her satırdaki field'lar IntrinsicHeight ile eşit yükseklikte.
    // Cached path uses the stable list identity from _SchemaFieldCache.
    // Filtered (read-only) path skips cache since the list is rebuilt per build.
    final rows = splitFieldRows(fields, cols, useCache: cached);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: rows.map((rowFields) {
        final children = <Widget>[];
        var totalSpan = 0;
        for (var i = 0; i < rowFields.length; i++) {
          if (i > 0) children.add(const SizedBox(width: 8));
          final span = rowFields[i].gridColumnSpan.clamp(1, cols);
          totalSpan += span;
          children.add(
            Expanded(
              flex: span,
              child: _buildFieldWidget(
                rowFields[i],
                entity,
                palette,
                compact: compactRow,
              ),
            ),
          );
        }
        // Pad short rows with a flex spacer so a partially-filled row keeps
        // each cell at the column width it would occupy if the row were full.
        // Without this, an Expanded(flex: 1) in a 2-col row stretches across
        // the whole width and breaks vertical alignment with neighbouring rows.
        if (totalSpan < cols) {
          children.add(const SizedBox(width: 8));
          children.add(
            Expanded(
              flex: cols - totalSpan,
              child: const SizedBox.shrink(),
            ),
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: children,
        );
      }).toList(),
    );
  }

  List<Widget> _buildSchemaFields(
    Entity entity,
    EntityCategorySchema cat,
    DmToolColors palette,
    bool isPlayer,
  ) {
    final cache = _getSchemaCache(cat);
    final readOnly = widget.readOnly;
    final free = isFreeTemplate(ref.read(worldSchemaProvider));
    final fullUngrouped = cache.ungrouped;
    final grouped = cache.grouped;
    final sortedGroups = cache.sortedGroups;

    List<FieldSchema> filterVisible(List<FieldSchema> fields) {
      // dmOnly ("Secrets", "Tactics", …) oyuncuda hiç çizilmez — boşalan
      // grup kartı da aşağıdaki `groupFields.isEmpty` ile tamamen düşer.
      final base = fieldsVisibleToRole(fields, isPlayer: isPlayer);
      if (!readOnly) return base;
      return base.where((f) {
        // The Pool stores only spent values; what fills it is granted.
        if (f.fieldType == FieldType.autoResources) {
          final ctx = _grantContext(entity);
          if (ctx == null) return false;
          final g = computeGrants(entity.fields, ctx);
          return g.resources.isNotEmpty || g.entries.isNotEmpty;
        }
        // Unchecked, it is still there to tick.
        if (free && f.fieldType == FieldType.boolean_) return true;
        return _isFieldVisibleInReadOnly(
          f,
          entity.fields[f.fieldKey],
        );
      }).toList();
    }

    final ungrouped = filterVisible(fullUngrouped);
    final widgets = <Widget>[];

    // Ungrouped fields — render under "Properties" heading, no boxed chrome.
    if (ungrouped.isNotEmpty) {
      widgets.add(
        EntityCardSectionHeading(title: L10n.of(context)!.propertiesTitle, palette: palette),
      );
      widgets.add(const SizedBox(height: 8));
      widgets.add(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: ungrouped
              .map((f) => _buildFieldWidget(f, entity, palette))
              .toList(),
        ),
      );
    }

    // Grouped fields — collapsible, no boxed chrome, optional centered.
    for (final group in sortedGroups) {
      final fullGroupFields = grouped[group.groupId];
      if (fullGroupFields == null || fullGroupFields.isEmpty) continue;
      final groupFields = filterVisible(fullGroupFields);
      if (groupFields.isEmpty) continue;

      if (widgets.isNotEmpty) widgets.add(const SizedBox(height: 16));

      // Built-in group names only; a free template's groups are the user's.
      final centered = !free && _shouldCenterGroup(group.name);
      // Cache row-split only when rendering the unfiltered list (edit mode).
      final useCache = identical(groupFields, fullGroupFields);

      widgets.add(
        EntityCardCollapsibleGroupCard(
          group: group.copyWith(
            name: ref
                .read(contentTranslatorProvider)
                .tr(ContentTranslator.schemaScope, group.name),
          ),
          palette: palette,
          centered: centered,
          child: _buildGroupGrid(
            groupFields,
            group.gridColumns,
            entity,
            palette,
            cached: useCache,
          ),
        ),
      );
    }

    return widgets;
  }

  /// Group-name match for SRD-style centered stat blocks.
  bool _shouldCenterGroup(String name) {
    final n = name.toLowerCase();
    return n == 'stats' ||
        n == 'ability scores' ||
        n == 'combat' ||
        n == 'combat stats' ||
        n == 'saves' ||
        n == 'saving throws';
  }
}

/// Section heading: theme-aware title + optional red rule. SRD source-book pattern
/// when palette.cardShowRule, modern flat when not. Uppercase per palette.cardHeadingUppercase.
class EntityCardSectionHeading extends StatelessWidget {
  final String title;
  final DmToolColors palette;
  final IconData? leadingIcon;

  const EntityCardSectionHeading({
    super.key,
    required this.title,
    required this.palette,
    this.leadingIcon,
  });

  @override
  Widget build(BuildContext context) {
    final upper = palette.cardHeadingUppercase;
    final display = upper ? _headingUpper(context, title) : title;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            if (leadingIcon != null) ...[
              Icon(leadingIcon, size: 14, color: palette.srdHeadingRed),
              const SizedBox(width: 6),
            ],
            Expanded(
              child: Text(
                display,
                style: TextStyle(
                  fontFamily: palette.headingFont,
                  fontSize: upper ? 13 : 16,
                  fontWeight: FontWeight.w700,
                  color: palette.srdHeadingRed,
                  letterSpacing: upper ? 1.5 : 0.3,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 2),
        if (palette.cardShowRule)
          Container(height: 1, color: palette.srdRule)
        else
          const SizedBox(height: 4),
      ],
    );
  }
}

/// Source + Tags row — italic small text in read mode, plain text fields in edit mode.
class _SourceTagsRow extends StatelessWidget {
  final TextEditingController sourceController;
  final FocusNode sourceFocus;
  final TextEditingController tagsController;
  final FocusNode tagsFocus;
  final bool readOnly;
  final DmToolColors palette;
  final bool linked;
  final ValueChanged<String> onSourceChanged;
  final ValueChanged<String> onTagsChanged;

  const _SourceTagsRow({
    required this.sourceController,
    required this.sourceFocus,
    required this.tagsController,
    required this.tagsFocus,
    required this.readOnly,
    required this.palette,
    required this.onSourceChanged,
    required this.onTagsChanged,
    this.linked = false,
  });

  @override
  Widget build(BuildContext context) {
    final linkBadge = linked
        ? Tooltip(
            message:
                L10n.of(context)!.entityLinkedToPackage,
            child: Padding(
              padding: const EdgeInsets.only(right: 4),
              child: Icon(Icons.link, size: 14, color: palette.tabActiveText),
            ),
          )
        : null;

    if (readOnly) {
      final src = sourceController.text;
      final tags = tagsController.text;
      if (src.isEmpty && tags.isEmpty && !linked)
        return const SizedBox.shrink();
      final parts = <String>[
        if (src.isNotEmpty) 'Source: $src',
        if (tags.isNotEmpty) 'Tags: $tags',
      ];
      final text = Text(
        parts.join('   •   '),
        style: TextStyle(
          fontSize: 14,
          fontStyle: FontStyle.italic,
          color: palette.srdSubtitle,
        ),
      );
      if (linkBadge == null) return text;
      return Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          linkBadge,
          Flexible(child: text),
        ],
      );
    }
    return Row(
      children: [
        ?linkBadge,
        Expanded(
          child: TextFormField(
            controller: sourceController,
            focusNode: sourceFocus,
            style: TextStyle(fontSize: 14, color: palette.srdInk),
            decoration: InputDecoration(
              labelText: L10n.of(context)!.lblSource,
              hintText: L10n.of(context)!.entitySourceHint,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 10,
                vertical: 10,
              ),
            ),
            onChanged: onSourceChanged,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: TextFormField(
            controller: tagsController,
            focusNode: tagsFocus,
            style: TextStyle(fontSize: 14, color: palette.srdInk),
            decoration: InputDecoration(
              labelText: L10n.of(context)!.listingTagsLabel,
              hintText: L10n.of(context)!.tagsCommaHint,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 10,
                vertical: 10,
              ),
            ),
            onChanged: onTagsChanged,
          ),
        ),
      ],
    );
  }
}

/// Portre resim galerisi — 200x260 sabit, hover'da sol/sağ nav, edit modda üstte ekle / altta sil.
class _PortraitGallery extends ConsumerStatefulWidget {
  final List<String> images;
  final String entityName;
  final bool readOnly;
  final DmToolColors palette;
  final ValueChanged<List<String>> onImagesChanged;

  /// Reports the currently-shown image index up to the entity card so the
  /// world menu's "Project image" targets the visible image.
  final ValueChanged<int>? onIndexChanged;

  const _PortraitGallery({
    required this.images,
    required this.entityName,
    required this.readOnly,
    required this.palette,
    required this.onImagesChanged,
    this.onIndexChanged,
  });

  @override
  ConsumerState<_PortraitGallery> createState() => _PortraitGalleryState();
}

class _PortraitGalleryState extends ConsumerState<_PortraitGallery> {
  int _currentIndex = 0;
  bool _hovered = false;

  bool get _showControls => _hovered || Platform.isAndroid || Platform.isIOS;

  void _setIndex(int i) {
    if (i == _currentIndex) return;
    setState(() => _currentIndex = i);
    widget.onIndexChanged?.call(i);
  }

  Future<void> _pickImage() async {
    // Per-entity image cap — bail early when already full.
    final remaining = kMaxEntityImages - widget.images.length;
    if (remaining <= 0) {
      showImageLimitSnackbar(context, kMaxEntityImages);
      return;
    }
    final result = await FilePicker.platform.pickFiles(
      type: FileType.image,
      allowMultiple: true,
    );
    if (result == null || result.files.isEmpty) return;
    var picked = result.files
        .where((f) => f.path != null)
        .map((f) => f.path!)
        .toList();
    if (picked.isEmpty) return;
    // Trim selection to the free slots; warn if extras were dropped.
    final overflow = picked.length > remaining;
    if (overflow) picked = picked.sublist(0, remaining);

    // Buluta yükleme yok: dosyalar içeriğin `media/` klasörüne kopyalanır ve
    // ref olarak o yol saklanır. Görsel buluta ancak kart paylaşıldığında ve
    // bir oyuncu eksik bildirdiğinde çıkar (`SharedMediaCourier`).
    final refs = await localizeEntityImages(ref, picked);
    if (!mounted) return;
    widget.onImagesChanged([...widget.images, ...refs]);
    if (overflow) showImageLimitSnackbar(context, kMaxEntityImages);
  }

  void _removeCurrentImage() {
    if (widget.images.isEmpty) return;
    final removedRef = widget.images[_currentIndex];
    final updated = List<String>.from(widget.images)..removeAt(_currentIndex);
    if (_currentIndex >= updated.length && updated.isNotEmpty) {
      _currentIndex = updated.length - 1;
    }
    widget.onImagesChanged(updated);
    // Orphan cloud temizliği — best-effort, fire-and-forget.
    unawaited(_cleanupRemovedCloudRef(removedRef, updated));
  }

  /// [removedRef] artık başka bir entity'ce referanslanmıyorsa cloud objesini
  /// (R2 + `community_assets`) siler. Lokal kopya KORUNUR. Best-effort —
  /// paylaşılan [cleanupRemovedEntityImageRef]'e devreder.
  Future<void> _cleanupRemovedCloudRef(
    String removedRef,
    List<String> updated,
  ) =>
      cleanupRemovedEntityImageRef(ref, removedRef,
          readOnly: widget.readOnly, remaining: updated);

  @override
  Widget build(BuildContext context) {
    // Index clamp
    if (_currentIndex >= widget.images.length)
      _currentIndex = widget.images.length - 1;
    if (_currentIndex < 0) _currentIndex = 0;

    final br = BorderRadius.circular(widget.palette.cardBorderRadius);

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.images.isEmpty
            ? null
            : () => showAssetRefFullScreen(
                context, widget.images[_currentIndex]),
        child: Container(
          width: 200,
          height: 260,
          decoration: BoxDecoration(
            borderRadius: br,
            border: Border.all(color: widget.palette.featureCardBorder),
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Resim veya placeholder
              widget.images.isNotEmpty
                  ? _buildImage(widget.images[_currentIndex])
                  : _buildPlaceholder(),

              // Hover: hafif overlay (desktop only)
              if (_hovered &&
                  !(Platform.isAndroid || Platform.isIOS) &&
                  widget.images.isNotEmpty)
                Container(color: Colors.black.withValues(alpha: 0.08)),

              // Nav: Sol ok
              if (_showControls &&
                  widget.images.length > 1 &&
                  _currentIndex > 0)
                Positioned(
                  left: 4,
                  top: 0,
                  bottom: 0,
                  child: Center(
                    child: GestureDetector(
                      onTap: () => _setIndex(_currentIndex - 1),
                      child: Container(
                        width: 26,
                        height: 26,
                        decoration: BoxDecoration(
                          color: Colors.black26,
                          borderRadius: widget.palette.chr,
                        ),
                        child: const Icon(
                          Icons.chevron_left,
                          color: Colors.white,
                          size: 18,
                        ),
                      ),
                    ),
                  ),
                ),

              // Nav: Sağ ok
              if (_showControls &&
                  widget.images.length > 1 &&
                  _currentIndex < widget.images.length - 1)
                Positioned(
                  right: 4,
                  top: 0,
                  bottom: 0,
                  child: Center(
                    child: GestureDetector(
                      onTap: () => _setIndex(_currentIndex + 1),
                      child: Container(
                        width: 26,
                        height: 26,
                        decoration: BoxDecoration(
                          color: Colors.black26,
                          borderRadius: widget.palette.chr,
                        ),
                        child: const Icon(
                          Icons.chevron_right,
                          color: Colors.white,
                          size: 18,
                        ),
                      ),
                    ),
                  ),
                ),

              // Sayaç
              if (widget.images.length > 1)
                Positioned(
                  bottom: 6,
                  left: 0,
                  right: 0,
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black38,
                        borderRadius: widget.palette.chr,
                      ),
                      child: Text(
                        '${_currentIndex + 1}/${widget.images.length}',
                        style: const TextStyle(
                          fontSize: 9,
                          color: Colors.white70,
                        ),
                      ),
                    ),
                  ),
                ),

              // Edit: üstte ekle (kMaxEntityImages'e ulaşınca gizle)
              if (!widget.readOnly &&
                  _showControls &&
                  widget.images.length < kMaxEntityImages)
                Positioned(
                  top: 4,
                  right: 4,
                  child: GestureDetector(
                    onTap: _pickImage,
                    child: Container(
                      width: 26,
                      height: 26,
                      decoration: BoxDecoration(
                        color: Colors.black26,
                        borderRadius: widget.palette.chr,
                      ),
                      child: const Icon(
                        Icons.add_photo_alternate,
                        color: Colors.white,
                        size: 14,
                      ),
                    ),
                  ),
                ),

              // Edit: altta sil
              if (!widget.readOnly && _showControls && widget.images.isNotEmpty)
                Positioned(
                  top: 4,
                  left: 4,
                  child: GestureDetector(
                    onTap: _removeCurrentImage,
                    child: Container(
                      width: 26,
                      height: 26,
                      decoration: BoxDecoration(
                        color: Colors.black26,
                        borderRadius: widget.palette.chr,
                      ),
                      child: Icon(
                        Icons.close,
                        color: widget.palette.dangerBtnBg,
                        size: 14,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildImage(String path) {
    // Entity.images[] may hold either a legacy absolute path or a
    // `dmt-asset://` cloud URI — both flow through AssetRefImage.
    // No width/height/cacheWidth here: the 200x260 Container + StackFit.expand
    // already constrains the box. Passing both cacheWidth and cacheHeight
    // stretches the bitmap to those exact dims, squishing the portrait before
    // BoxFit.cover can crop it. Decode on the larger (height) axis only.
    return AssetRefImage(
      ref: AssetRef(path),
      fit: BoxFit.cover,
      cacheHeight: cachePxFromLogical(context, 260),
      placeholder: _buildPlaceholder(),
      errorWidget: _buildPlaceholder(),
    );
  }

  Widget _buildPlaceholder() {
    return Container(
      width: 200,
      height: 260,
      color: widget.palette.featureCardBg,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.person_outline,
            size: 48,
            color: widget.palette.srdSubtitle.withValues(alpha: 0.4),
          ),
          const SizedBox(height: 4),
          Text(
            L10n.of(context)!.noImage,
            style: TextStyle(fontSize: 10, color: widget.palette.srdSubtitle),
          ),
        ],
      ),
    );
  }
}

/// Collapsible group — SRD heading + red rule, no boxed chrome. Optional centered content.
/// Dart'ın `toUpperCase`'i dilden bağımsızdır: Türkçede "i" → "İ" olmalı.
String _headingUpper(BuildContext context, String s) =>
    Localizations.localeOf(context).languageCode == 'tr'
        ? s.replaceAll('i', 'İ').toUpperCase()
        : s.toUpperCase();

class EntityCardCollapsibleGroupCard extends StatefulWidget {
  final FieldGroup group;
  final DmToolColors palette;
  final Widget child;
  final bool centered;

  const EntityCardCollapsibleGroupCard({
    super.key,
    required this.group,
    required this.palette,
    required this.child,
    this.centered = false,
  });

  @override
  State<EntityCardCollapsibleGroupCard> createState() =>
      EntityCardCollapsibleGroupCardState();
}

class EntityCardCollapsibleGroupCardState
    extends State<EntityCardCollapsibleGroupCard> {
  late bool _collapsed;

  @override
  void initState() {
    super.initState();
    _collapsed = widget.group.isCollapsed;
  }

  /// Opens the group (the free sheet's guide shows a field inside it).
  void expand() {
    if (_collapsed) setState(() => _collapsed = false);
  }

  @override
  Widget build(BuildContext context) {
    final hasName = widget.group.name.isNotEmpty;
    final palette = widget.palette;
    final upper = palette.cardHeadingUppercase;
    final display =
        upper ? _headingUpper(context, widget.group.name) : widget.group.name;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (hasName)
          InkWell(
            onTap: () => setState(() => _collapsed = !_collapsed),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        _collapsed ? Icons.chevron_right : Icons.expand_more,
                        size: 16,
                        color: palette.srdHeadingRed,
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          display,
                          style: TextStyle(
                            fontFamily: palette.headingFont,
                            fontSize: upper ? 13 : 16,
                            fontWeight: FontWeight.w700,
                            color: palette.srdHeadingRed,
                            letterSpacing: upper ? 1.5 : 0.3,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  if (palette.cardShowRule)
                    Container(height: 1, color: palette.srdRule)
                  else
                    const SizedBox(height: 4),
                ],
              ),
            ),
          ),
        if (!_collapsed)
          Padding(
            padding: EdgeInsets.symmetric(vertical: hasName ? 8 : 0),
            child: widget.centered ? Center(child: widget.child) : widget.child,
          ),
      ],
    );
  }
}

/// DM-only quick share toggle. Built-in pack entity'leri için static
/// "always visible" badge gösterir; custom entity'ler için world-wide
/// share state'i tek tıkla on/off.
enum _WorldMenuAction { projectImage, projectCard, share }

/// Single consolidated player-screen control for an entity card. One world
/// icon whose dropdown projects the visible image, projects the card, and
/// toggles world-wide sharing — replacing the old scattered project button,
/// share toggle, and image long-press menu.
class _EntityWorldMenu extends ConsumerStatefulWidget {
  final String entityId;
  final Entity entity;

  /// Portrait gallery's currently-shown image index — "Project image"
  /// projects this one.
  final int currentImageIndex;

  const _EntityWorldMenu({
    required this.entityId,
    required this.entity,
    required this.currentImageIndex,
  });

  @override
  ConsumerState<_EntityWorldMenu> createState() => _EntityWorldMenuState();
}

class _EntityWorldMenuState extends ConsumerState<_EntityWorldMenu> {
  bool _busy = false;

  List<String> get _images => [
        if (widget.entity.imagePath.isNotEmpty) widget.entity.imagePath,
        ...widget.entity.images,
      ];

  @override
  Widget build(BuildContext context) {
    final palette = Theme.of(context).extension<DmToolColors>()!;
    final role = ref.watch(currentWorldRoleProvider).valueOrNull;
    final worldId = ref.watch(activeCampaignIdProvider).valueOrNull;

    // Project ve Share: DM + offline (none); ikisi de oyuncuda gizli.
    // Paylaşım işareti dünya offline'ken de konulabiliyor — orada hiçbir şey
    // yapmaz, dünya online'a alındığında publish tohumu onu taşır.
    final canProject = role != WorldRole.player;
    final canShare = canProject;
    if (!canProject) return const SizedBox.shrink();

    final builtinPackId = ref.watch(builtinPackageIdProvider).valueOrNull;
    final isBuiltin = builtinPackId != null &&
        widget.entity.linked &&
        widget.entity.packageId == builtinPackId;

    final isShared =
        ref.watch(sharedEntityIdsProvider).contains(widget.entityId);

    final hasImage = _images.isNotEmpty;

    // Tight 32x32 — the pin button beside it is boxed the same so the two
    // hit areas match.
    return SizedBox.square(
      dimension: 32,
      child: PopupMenuButton<_WorldMenuAction>(
      tooltip: L10n.of(context)!.sessionPlayerScreen,
      enabled: !_busy,
      iconSize: 18,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
      icon: _busy
          ? SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: palette.srdHeadingRed,
              ),
            )
          : Icon(
              Icons.public,
              size: palette.isStyled ? 20 : 18,
              color: !palette.isStyled
                  ? palette.srdHeadingRed
                  : isShared
                  ? palette.accentInk
                  : palette.tabActiveText,
            ),
      itemBuilder: (context) => [
        if (canProject) ...[
          PopupMenuItem(
            value: _WorldMenuAction.projectImage,
            enabled: hasImage,
            child: ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.image),
              title: Text(L10n.of(context)!.projectImage),
            ),
          ),
          PopupMenuItem(
            value: _WorldMenuAction.projectCard,
            child: ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.cast),
              title: Text(L10n.of(context)!.projectCard),
            ),
          ),
        ],
        if (canProject && canShare) const PopupMenuDivider(),
        if (canShare)
          CheckedPopupMenuItem(
            value: _WorldMenuAction.share,
            checked: isBuiltin || isShared,
            enabled: !isBuiltin,
            child: Text(isBuiltin ? L10n.of(context)!.shareBuiltinAlways : L10n.of(context)!.btnShare),
          ),
      ],
      onSelected: (action) => _onSelected(action, worldId, isShared),
      ),
    );
  }

  Future<void> _onSelected(
    _WorldMenuAction action,
    String? worldId,
    bool isShared,
  ) async {
    switch (action) {
      case _WorldMenuAction.projectImage:
        await _projectImage();
      case _WorldMenuAction.projectCard:
        await _projectCard();
      case _WorldMenuAction.share:
        await _toggleShare(worldId, isShared);
    }
  }

  /// Projects the currently-shown image. Still-local images are put into the
  /// world's cloud media first so online players resolve a content ref
  /// instead of a local path; the remap applies to the projection snapshot
  /// only.
  Future<void> _projectImage() async {
    setState(() => _busy = true);
    try {
      final remap = await prepareEntityImagesForProjection(
        ref,
        entityId: widget.entityId,
      );
      if (!mounted) return;
      final entity = ref.read(entityProvider)[widget.entityId];
      if (entity == null) return;
      final images = [
        if (entity.imagePath.isNotEmpty) entity.imagePath,
        ...entity.images,
      ];
      if (images.isEmpty) return;
      final idx = widget.currentImageIndex.clamp(0, images.length - 1);
      final chosen = remap[images[idx]] ?? images[idx];
      ref.read(projectionControllerProvider.notifier).addItem(
            ProjectionItemBuilders.image(
              label: entity.name.isEmpty ? L10n.of(context)!.lblImage : entity.name,
              filePaths: [chosen],
            ),
            setActive: true,
          );
      showProjectedSnack(context, ref);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Projects the entity card. Uploads still-local images first; the
  /// returned content-ref remap is applied to the card snapshot only.
  Future<void> _projectCard() async {
    setState(() => _busy = true);
    try {
      final remap = await prepareEntityImagesForProjection(
        ref,
        entityId: widget.entityId,
      );
      if (!mounted) return;
      ref.read(projectionControllerProvider.notifier).addEntityCard(
            entityId: widget.entityId,
            imageRemap: remap,
          );
      showProjectedSnack(context, ref);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Paylaşım işaretini çevirir. İşaret her zaman yerele yazılır; bulut
  /// satırı yalnızca dünya online + rol DM ise gider — kararı
  /// `EntitySharer.setShared` verir ve mesaj ona göre kurulur.
  Future<void> _toggleShare(String? worldId, bool isShared) async {
    setState(() => _busy = true);
    try {
      final pushed = await ref.read(entitySharerProvider).setShared(
            entityId: widget.entityId,
            shared: !isShared,
            worldId: worldId,
          );
      if (!mounted) return;
      final String msg;
      if (isShared) {
        msg = pushed ? L10n.of(context)!.shareStopped : L10n.of(context)!.shareUnmarked;
      } else {
        msg = pushed
            ? L10n.of(context)!.shareStarted
            : L10n.of(context)!.shareMarked;
      }
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(duration: const Duration(seconds: 2), content: Text(msg)),
        );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(L10n.of(context)!.shareFailed('$e'))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }
}
