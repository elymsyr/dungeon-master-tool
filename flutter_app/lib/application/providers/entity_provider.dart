import 'dart:async';

import 'package:collection/collection.dart';
import 'package:flutter/foundation.dart';

import '../../core/utils/deep_copy.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../domain/entities/entity.dart';
import '../../domain/entities/events/event_envelope.dart';
import '../../domain/entities/events/event_types.dart';
import '../../domain/entities/schema/default_dnd5e_schema.dart';
import '../../domain/entities/schema/entity_category_schema.dart';
import '../../domain/entities/schema/field_group.dart';
import '../../domain/entities/schema/field_schema.dart';
import '../../domain/entities/schema/world_schema.dart';
import '../../domain/services/free_template.dart' show isFreeTemplate;
import '../../domain/value_objects/media_kind.dart';
import '../services/entity_media_cleanup_service.dart';
import '../services/reference_indexer.dart';
import '../services/event_bus.dart';
import '../services/pending_write_buffer.dart';
import '../services/undo_redo_mixin.dart';
import 'campaign_provider.dart';
import 'character_provider.dart';
import 'event_bus_provider.dart';
import 'package_link_provider.dart' show packageReferenceOverlayProvider;
import 'role_provider.dart';
import 'auth_provider.dart';
import 'ui_state_provider.dart';

const _uuid = Uuid();

/// Module-level memo for [worldSchemaProvider] — keyed on the identity
/// of the source `world_schema` map inside the active campaign's
/// `_data`. Reparsing WorldSchema on every downstream rebuild is
/// expensive (deep Freezed tree), and until the source map is actually
/// replaced the parse result is stable, so identity equality is safe.
WorldSchema? _cachedWorldSchema;
Object? _cachedWorldSchemaSource;

/// WorldSchema provider — aktif kampanyadan schema okur, yoksa default üretir.
///
/// Rebuilds when either the active campaign changes or the revision
/// counter is bumped (in-place data replace / template update). The
/// parse result is memoized by source-map identity, so a rebuild with
/// an unchanged underlying map returns the cached WorldSchema instance
/// — preserving Riverpod equality and preventing cascade rebuilds.
final worldSchemaProvider = Provider<WorldSchema>((ref) {
  ref.watch(activeCampaignProvider);
  ref.watch(campaignRevisionProvider);
  final campaign = ref.read(activeCampaignProvider.notifier);
  final data = campaign.data;

  final rawSource = data?['world_schema'];
  if (rawSource != null && identical(rawSource, _cachedWorldSchemaSource)) {
    return _cachedWorldSchema!;
  }

  if (rawSource is Map) {
    try {
      var schema = WorldSchema.fromJson(
        Map<String, dynamic>.from(rawSource),
      );
      var dirty = false;
      // Free templates skip the legacy built-in patches: they would undo the
      // user's own edits (e.g. tick "World map" back on a category).
      final free = isFreeTemplate(schema);
      final migrated = free ? null : _migrateStaleEnumRelations(schema);
      if (migrated != null) {
        schema = migrated;
        dirty = true;
      }
      final mapPatched = free ? null : _migrateLocationMapFields(schema);
      if (mapPatched != null) {
        schema = mapPatched;
        dirty = true;
      }
      final worldmapPatched =
          free ? null : _migrateWorldmapAllowedSections(schema);
      if (worldmapPatched != null) {
        schema = worldmapPatched;
        dirty = true;
      }
      final appliedDropped = free
          ? null
          : migrateDropAppliedCondition(schema, data?['entities']);
      if (appliedDropped != null) {
        schema = appliedDropped;
        dirty = true;
      }
      if (dirty) {
        if (data != null) {
          final serialized = deepCopyJson(schema.toJson());
          data['world_schema'] = serialized;
          _cachedWorldSchemaSource = serialized;
        }
      } else {
        _cachedWorldSchemaSource = rawSource;
      }
      _cachedWorldSchema = schema;
      return schema;
    } catch (e) {
      debugPrint('WorldSchema parse error: $e');
    }
  }

  // Fallback: default schema üret ve kampanyaya kaydet
  final schema = generateDefaultDnd5eSchema();
  if (data != null) {
    final serialized = deepCopyJson(schema.toJson());
    data['world_schema'] = serialized;
    _cachedWorldSchemaSource = serialized;
    _cachedWorldSchema = schema;
  } else {
    _cachedWorldSchemaSource = null;
    _cachedWorldSchema = schema;
  }
  return schema;
});

/// Fix legacy campaigns whose stored `world_schema` left these keys as
/// `FieldType.enum_` after the code migrated them to `relation`. The
/// stored entity values are already real Tier-0 UUIDs (resolved at SRD
/// import time), so flipping the schema type makes the relation widget
/// render names instead of raw UUIDs. Returns a new schema if any field
/// was patched, otherwise null.
const Map<String, List<String>> _staleEnumToRelation = {
  'weapon_proficiency_categories': ['weapon-category'],
  'armor_training_refs': ['armor-category'],
  'armor_trainings': ['armor-category'],
  'weapon_proficiency_specifics': ['weapon'],
};

/// Adds `map`, `map_per_era`, `battlemaps` fields + `grp-maps` group to the
/// location category for legacy worlds whose cached `world_schema` predates
/// the location-maps feature. Idempotent.
WorldSchema? _migrateLocationMapFields(WorldSchema schema) {
  const grpMaps = 'grp-maps';
  var dirty = false;
  final newCats = <EntityCategorySchema>[];
  for (final cat in schema.categories) {
    if (cat.slug != 'location') {
      newCats.add(cat);
      continue;
    }
    final keys = {for (final f in cat.fields) f.fieldKey};
    final hasMap = keys.contains('map');
    final hasPerEra = keys.contains('map_per_era');
    final hasBattlemaps = keys.contains('battlemaps');
    final hasGroup = cat.fieldGroups.any((g) => g.groupId == grpMaps);
    if (hasMap && hasPerEra && hasBattlemaps && hasGroup) {
      newCats.add(cat);
      continue;
    }
    final now = DateTime.now().toUtc().toIso8601String();
    var nextOrder = cat.fields.fold<int>(
      -1,
      (m, f) => f.orderIndex > m ? f.orderIndex : m,
    );
    final newFields = List<FieldSchema>.from(cat.fields);
    FieldSchema mk({
      required String key,
      required String label,
      required FieldType type,
      bool isList = false,
      int gridSpan = 1,
    }) {
      nextOrder += 1;
      return FieldSchema(
        fieldId: _uuid.v4(),
        categoryId: cat.categoryId,
        fieldKey: key,
        label: label,
        fieldType: type,
        isBuiltin: true,
        groupId: grpMaps,
        gridColumnSpan: gridSpan,
        isList: isList,
        mediaKindWire: MediaKind.battleMap.wireName,
        orderIndex: nextOrder,
        createdAt: now,
        updatedAt: now,
      );
    }

    if (!hasMap) {
      newFields.add(mk(key: 'map', label: 'Map', type: FieldType.image));
    }
    if (!hasPerEra) {
      newFields.add(mk(
        key: 'map_per_era',
        label: 'Map per Era',
        type: FieldType.imagePerEra,
        gridSpan: 2,
      ));
    }
    if (!hasBattlemaps) {
      newFields.add(mk(
        key: 'battlemaps',
        label: 'Battlemaps',
        type: FieldType.image,
        isList: true,
        gridSpan: 2,
      ));
    }
    final newGroups = List<FieldGroup>.from(cat.fieldGroups);
    if (!hasGroup) {
      newGroups.add(FieldGroup(
        groupId: grpMaps,
        name: 'Maps',
        gridColumns: 1,
        orderIndex: newGroups.isEmpty
            ? 0
            : newGroups.map((g) => g.orderIndex).reduce(
                  (a, b) => a > b ? a : b,
                ) +
                1,
      ));
    }
    newCats.add(cat.copyWith(fields: newFields, fieldGroups: newGroups));
    dirty = true;
  }
  if (!dirty) return null;
  return schema.copyWith(categories: newCats);
}

WorldSchema? _migrateStaleEnumRelations(WorldSchema schema) {
  var dirty = false;
  final newCats = <EntityCategorySchema>[];
  for (final cat in schema.categories) {
    var catDirty = false;
    final newFields = <FieldSchema>[];
    for (final f in cat.fields) {
      final expectedTypes = _staleEnumToRelation[f.fieldKey];
      if (expectedTypes != null && f.fieldType == FieldType.enum_) {
        newFields.add(f.copyWith(
          fieldType: FieldType.relation,
          isList: true,
          validation: f.validation.copyWith(
            allowedTypes: List<String>.from(expectedTypes),
            allowedValues: null,
          ),
        ));
        catDirty = true;
        dirty = true;
      } else {
        newFields.add(f);
      }
    }
    newCats.add(catDirty ? cat.copyWith(fields: newFields) : cat);
  }
  if (!dirty) return null;
  return schema.copyWith(categories: newCats);
}

/// Patch legacy stored schemas whose `allowedInSections` used the old default
/// `['mindmap']`. Adds `'worldmap'` so all Tier-1/Tier-2 categories (except
/// the handful intentionally restricted) become pinnable on the world map.
/// Idempotent — categories already containing `'worldmap'` are left untouched.
const _noWorldmapSlugs = {
  'applied-condition', 'quest', 'lore', 'campaign', 'session',
};

WorldSchema? _migrateWorldmapAllowedSections(WorldSchema schema) {
  var dirty = false;
  final newCats = <EntityCategorySchema>[];
  for (final cat in schema.categories) {
    if (cat.allowedInSections.contains('worldmap') ||
        _noWorldmapSlugs.contains(cat.slug)) {
      newCats.add(cat);
      continue;
    }
    newCats.add(cat.copyWith(
      allowedInSections: [...cat.allowedInSections, 'worldmap'],
    ));
    dirty = true;
  }
  if (!dirty) return null;
  return schema.copyWith(categories: newCats);
}

/// Built-in template 2.10.0 retired `applied-condition` (`condition` covers
/// it). Drops it from a stored schema and repoints relations that targeted it
/// (PC `current_conditions`) at `condition` — but only while no entity in
/// [entities] (the world's `entities` map, `type` = slug) still uses it, so a
/// world that authored one keeps its cards. Null when nothing changes.
@visibleForTesting
WorldSchema? migrateDropAppliedCondition(WorldSchema schema, Object? entities) {
  const retired = 'applied-condition';
  if (!schema.categories.any((c) => c.slug == retired)) return null;
  if (entities is Map &&
      entities.values.any((e) => e is Map && e['type'] == retired)) {
    return null;
  }
  return schema.copyWith(categories: [
    for (final cat in schema.categories)
      if (cat.slug != retired)
        cat.copyWith(fields: [
          for (final f in cat.fields)
            (f.validation.allowedTypes?.contains(retired) ?? false)
                ? f.copyWith(
                    validation: f.validation.copyWith(allowedTypes: {
                      for (final t in f.validation.allowedTypes!)
                        t == retired ? 'condition' : t,
                    }.toList()),
                  )
                : f,
        ]),
  ]);
}

/// Aktif kampanyadaki entity'lerin reactive state'i.
class EntityNotifier extends StateNotifier<Map<String, Entity>>
    with UndoRedoMixin<Map<String, Entity>> {
  final ActiveCampaignNotifier _campaign;
  final Ref _ref;
  final AppEventBus _eventBus;
  final PendingWriteBuffer _buffer;

  @override
  int get maxUndoDepth => 30;

  /// Aktif kampanyaya link edilmiş (kopya değil) karakterlerin id'leri.
  /// `_loadFromCampaign` içinde doldurulur; yazım yolları bunları
  /// disk'e `entities`'e yazmaz — karakterler hub'da kalır, world sadece
  /// referansı (`linked_character_ids`) tutar.
  final Set<String> _linkedCharacterIds = {};

  /// Yüklemede satırı olmayan yerleşik kartlar (`_synth`). Düzenleme aynı
  /// id'ye satır yazar; geri alma onu siler, kart sentezden yine gelir.
  final Set<String> _synthIds = {};

  /// Yeni fork edilmiş referans kartı id → homebrew kopya id. Fork sonrası
  /// eski kartın dispose-flush'ı gibi gecikmeli edit'lerin İKİNCİ bir kopya
  /// üretmesini engeller — bunun yerine edit kopyaya yönlendirilir. Her
  /// kayıt kısa süre sonra temizlenir, böylece kullanıcı referans kartını
  /// tekrar açarsa yeni bir kopya forklayabilir.
  final Map<String, String> _recentForks = {};

  /// Package name whose reference overlay to apply (package-screen scope
  /// only), or null for no overlay. The overlay is the built-in SRD pack PLUS
  /// every package this one links, injected as read-only reference rows. See
  /// [_applyReferenceOverlay].
  final String? _referenceOverlayFor;

  /// Ids of the reference-overlay entities currently injected into [state].
  /// These never persist — every write path skips them.
  final Set<String> _referenceEntityIds = {};

  EntityNotifier(
      this._campaign, this._ref, this._eventBus, this._buffer,
      {String? referenceOverlayFor})
      : _referenceOverlayFor = referenceOverlayFor,
        super({}) {
    _loadFromCampaign();
    // Reload when the active campaign's data is mutated in-place
    // (cloud restore, template update). Not triggered on initial
    // mount — the `_loadFromCampaign()` above covers that.
    _ref.listen<int>(campaignRevisionProvider, (_, _) {
      _loadFromCampaign();
    });
    // Linked karakter edit'leri hub'dan geldiğinde world görünümünü
    // otomatik tazele — kopya olmadığı için güncellemeler anında
    // yansımalı. Sadece linked karakter entity'lerinin diff'ini enjekte
    // et; tüm map'i yeniden parse etme — aksi halde aktif kart Open'ken
    // entity referansı her hub güncellemesinde değişir ve UI flicker'lar.
    _ref.listen(characterListProvider, (_, next) {
      if (_linkedCharacterIds.isEmpty) return;
      final list = next.valueOrNull;
      if (list == null) return;
      var changed = false;
      final patched = Map<String, Entity>.from(state);
      for (final c in list) {
        if (!_linkedCharacterIds.contains(c.entity.id)) continue;
        final existing = patched[c.entity.id];
        if (!identical(existing, c.entity)) {
          patched[c.entity.id] = c.entity;
          changed = true;
        }
      }
      if (changed) state = patched;
    });
    // Package-screen reference overlay: inject the read-only built-in SRD
    // entities plus every linked package's entities, so the package's category
    // lists (conditions, damage types, spells, ...) render even when the
    // package itself carries none. Loaded async; the listen re-applies once the
    // future resolves. `_loadFromCampaign` above already applied a first pass
    // (a no-op until the provider resolves), and re-applies on every reload.
    final overlayFor = _referenceOverlayFor;
    if (overlayFor != null) {
      _ref.listen(packageReferenceOverlayProvider(overlayFor), (_, next) {
        if (next.hasValue) _applyReferenceOverlay();
      });
    }
  }

  /// Merges the read-only reference entities (built-in SRD + linked packages)
  /// on top of the package-own [state]. Package-own rows win on id collision
  /// (overlay is skipped for ids already present). Records injected ids in
  /// [_referenceEntityIds] so persistence paths never write them back into the
  /// package. No-op until [packageReferenceOverlayProvider] resolves.
  void _applyReferenceOverlay() {
    final overlayFor = _referenceOverlayFor;
    if (overlayFor == null) return;
    final overlay =
        _ref.read(packageReferenceOverlayProvider(overlayFor)).valueOrNull;
    if (overlay == null || overlay.isEmpty) return;
    final next = Map<String, Entity>.from(state);
    _referenceEntityIds.clear();
    for (final entry in overlay.entries) {
      if (next.containsKey(entry.key)) continue;
      next[entry.key] = entry.value;
      _referenceEntityIds.add(entry.key);
    }
    state = next;
  }

  String? get _campaignId => _campaign.data?['world_id'] as String?;

  void _loadFromCampaign() {
    final data = _campaign.data;
    if (data == null) return;

    final raw = data['entities'] as Map<String, dynamic>? ?? {};
    final entities = <String, Entity>{};

    _synthIds.clear();
    for (final entry in raw.entries) {
      try {
        final map = Map<String, dynamic>.from(entry.value as Map);
        if (map['_synth'] == true) _synthIds.add(entry.key);
        entities[entry.key] = entityFromRaw(entry.key, map);
      } catch (e) {
        debugPrint('Entity parse error for ${entry.key}: $e');
      }
    }

    // 039 model: hub-level karakterlerin entity'sini world'e enjekte et.
    // Kanon link `Character.worldId == activeWorldId`. Eski `linked_character_ids`
    // side-band list 039 ile birlikte retire edildi.
    _linkedCharacterIds.clear();
    final activeWorldId =
        _ref.read(activeCampaignIdProvider).valueOrNull;
    final chars = _ref.read(characterListProvider).valueOrNull ?? const [];
    if (activeWorldId != null) {
      for (final c in chars) {
        if (c.worldId == activeWorldId) {
          entities[c.entity.id] = c.entity;
          _linkedCharacterIds.add(c.entity.id);
        }
      }
    }

    // Preserve identity of unchanged entities so widgets like EntityCard
    // that watch via `.select((map) => map[id])` don't rebuild when a
    // background reload (e.g. PackageSync auto-trigger) re-parses the
    // exact same content. New instances would otherwise propagate to
    // every open card and discard their cached subtitle / schema layout.
    final prev = state;
    if (prev.isNotEmpty) {
      for (final entry in entities.entries) {
        final existing = prev[entry.key];
        if (existing != null && existing == entry.value) {
          entities[entry.key] = existing;
        }
      }
    }

    state = entities;
    // Geri alma artık diske yazıyor: yüklemeden önceki bir anlık görüntü
    // buluttan / dosyadan gelen yeni veriyi ezmesin.
    clearUndoRedo();

    // `_loadFromCampaign` replaces `state` wholesale, so the read-only
    // reference overlay must be re-applied after every reload (initial mount,
    // cloud restore, template update).
    if (_referenceOverlayFor != null) _applyReferenceOverlay();
  }

  void undo() {
    final restored = popUndo(state);
    if (restored != null) _restore(restored);
  }

  void redo() {
    final restored = popRedo(state);
    if (restored != null) _restore(restored);
  }

  /// Geri al / yinele: [restored] yerine geçer ve değiştirdiği her kart bir
  /// düzenleme gibi satır satır yazılır, düşürdüğü kart silinir. Düzenlenmemiş
  /// hâline dönen yerleşik kart, düzenlemenin yazdığı satırı siler (sentez onu
  /// yine gösterir). Dokunulmayan kartların ham hâli, `_synth` işareti dahil,
  /// kalır: toplu bir kayıt onları satır yapmasın.
  void _restore(Map<String, Entity> restored) {
    final before = state;
    state = restored;
    for (final MapEntry(key: id, value: e) in restored.entries) {
      if (identical(before[id], e)) continue;
      if (e.linked && _synthIds.contains(id)) {
        _removeEntityFromCampaign(id);
        (_campaign.data?['entities'] as Map?)?[id] = {
          ..._entityToMap(e),
          '_synth': true,
        };
      } else {
        _writeEntityToCampaign(e, kind: WriteKind.immediate);
      }
    }
    for (final id in before.keys) {
      if (restored.containsKey(id) ||
          _linkedCharacterIds.contains(id) ||
          _referenceEntityIds.contains(id)) {
        continue;
      }
      _removeEntityFromCampaign(id);
    }
  }

  /// Yeni entity oluştur — schema'dan default field değerleri ile.
  String create(String categorySlug, {String name = 'New Record'}) {
    pushUndo(state);
    final id = _uuid.v4();

    // Schema'dan default field değerlerini al — lazy read so the
    // notifier isn't coupled to worldSchemaProvider rebuilds.
    final schema = _ref.read(worldSchemaProvider);
    final cats = schema.categories.where((c) => c.slug == categorySlug);
    final cat = cats.isEmpty ? null : cats.first;

    final defaultFields = <String, dynamic>{};
    if (cat != null) {
      for (final field in cat.fields) {
        if (field.defaultValue != null) {
          defaultFields[field.fieldKey] = field.defaultValue;
        } else {
          // isList → boş liste, değilse tip bazlı tek değer
          if (field.isList) {
            defaultFields[field.fieldKey] = <dynamic>[];
          } else {
            defaultFields[field.fieldKey] = switch (field.fieldType) {
              FieldType.text || FieldType.textarea || FieldType.markdown => '',
              FieldType.integer => 0,
              FieldType.float_ => 0.0,
              FieldType.boolean_ => false,
              FieldType.enum_ => '',
              FieldType.relation => '',
              FieldType.tagList => <String>[],
              FieldType.statBlock => {'STR': 10, 'DEX': 10, 'CON': 10, 'INT': 10, 'WIS': 10, 'CHA': 10},
              FieldType.combatStats => {'hp': '', 'max_hp': '', 'ac': '', 'speed': '', 'cr': '', 'xp': '', 'initiative': ''},
              FieldType.dice => '',
              FieldType.proficiencyTable => const {'rows': <dynamic>[]},
              FieldType.classFeatures => const <Map<String, dynamic>>[],
              FieldType.spellEffectList => const <Map<String, dynamic>>[],
              FieldType.rangedSenseList => const <Map<String, dynamic>>[],
              FieldType.equipmentChoiceGroups => const <Map<String, dynamic>>[],
              FieldType.resourcePoolGrants => const <Map<String, dynamic>>[],
              FieldType.playerChoices => const <Map<String, dynamic>>[],
      FieldType.spellsAtLevel => const <Map<String, dynamic>>[],
              _ => null,
            };
          }
        }
      }
    }

    final entity = Entity(
      id: id,
      name: name,
      categorySlug: categorySlug,
      fields: defaultFields,
      source: 'Homebrew',
    );
    state = {...state, id: entity};
    // Yeni entity: hemen yaz (debounce yok), kullanıcı list'te göremezse
    // kafa karışır.
    _writeEntityToCampaign(entity, kind: WriteKind.immediate);
    _eventBus.emit(EventEnvelope.now(
      EventTypes.entityCreated,
      {'entity_id': id, 'entity_type': categorySlug, 'name': name},
      campaignId: _campaignId,
    ));
    return id;
  }

  /// [id]'nin homebrew kopyasını oluşturur: yeni id, paket bağı yok,
  /// kaynak 'Homebrew'. Kopyanın id'sini döner; kart yoksa null.
  String? duplicate(String id) {
    final src = state[id];
    if (src == null) return null;
    pushUndo(state);
    final copy = src.copyWith(
      id: _uuid.v4(),
      linked: false,
      packageId: null,
      packageEntityId: null,
      source: 'Homebrew',
    );
    state = {...state, copy.id: copy};
    _writeEntityToCampaign(copy, kind: WriteKind.immediate);
    _eventBus.emit(EventEnvelope.now(
      EventTypes.entityCreated,
      {'entity_id': copy.id, 'entity_type': copy.categorySlug, 'name': copy.name},
      campaignId: _campaignId,
    ));
    return copy.id;
  }

  void update(Entity entity) {
    if (identical(state[entity.id], entity)) return;

    // Bu built-in az önce forklandıysa, gecikmeli edit'i (eski kartın
    // dispose-flush'ı vb.) yeni kopya daha üretmek yerine kopyaya yönlendir.
    // Edit orijinalin üstüne kurulu: kopyanın yerine konursa kopyadaki ilk
    // düzenleme ve 'Homebrew' kaynağı kaybolurdu — yalnızca farkı taşı.
    final redirectId = _recentForks[entity.id];
    final fork = redirectId == null ? null : state[redirectId];
    if (fork != null) {
      update(_rebaseOnFork(state[entity.id] ?? fork, entity, fork));
      return;
    }

    final prev = state[entity.id];

    // Paket ekranının referans katmanındaki kart başka bir paketin kartı,
    // buraya hiç yazılmaz: düzenlemek YENİ bir homebrew kopya forklar. UI,
    // fork redirect sinyaliyle açık kartı/sekmeyi kopyaya geçirir.
    if (prev != null &&
        prev.linked &&
        _referenceEntityIds.contains(prev.id) &&
        _isContentChanged(prev, entity)) {
      pushUndo(state);
      final newId = _uuid.v4();
      final userEditedSource =
          entity.source != prev.source && entity.source.isNotEmpty;
      final forked = entity.copyWith(
        id: newId,
        linked: false,
        packageId: null,
        packageEntityId: null,
        source: userEditedSource ? entity.source : 'Homebrew',
      );
      state = {...state, prev.id: prev, forked.id: forked};
      _recentForks[prev.id] = newId;
      Timer(const Duration(seconds: 3), () => _recentForks.remove(prev.id));
      _writeEntityToCampaign(forked, kind: WriteKind.immediate);
      _eventBus.emit(EventEnvelope.now(
        EventTypes.entityCreated,
        {
          'entity_id': newId,
          'entity_type': forked.categorySlug,
          'name': forked.name,
        },
        campaignId: _campaignId,
      ));
      _ref.read(entityForkRedirectProvider.notifier).state =
          EntityForkRedirect(oldId: prev.id, newId: newId);
      return;
    }

    // Öteki paket kartı (yerleşik SRD, kurulu paketin satırı) yerinde
    // düzenlenir: aynı id ve kaynak, her ref düzenlemeyi görür. `linked`
    // düşer: paket eşitlemesi ve yerleşik sentez `package_entity_id`'si
    // tutulan satıra dokunmaz, bulut ve paylaşım onu homebrew gibi taşır —
    // dünya başka cihazda açılınca düzenleme paketin kartını yine örter.
    // ponytail: düzenlenen kart artık paket güncellemesi almaz; gerekirse
    // paket satırının üstüne alan bazında bindirme.
    if (prev != null && prev.linked && _isContentChanged(prev, entity)) {
      entity = entity.copyWith(linked: false);
    }

    pushUndo(state);
    state = {...state, entity.id: entity};
    final kind = _inferWriteKind(prev, entity);
    _writeEntityToCampaign(entity, kind: kind);
    _eventBus.emit(EventEnvelope.now(
      EventTypes.entityUpdated,
      {'entity_id': entity.id, 'changed_fields': const <String>[]},
      campaignId: _campaignId,
    ));
  }

  /// [edited]'in [orig]'den farklı olduğu yüzeyleri [fork]'a uygular;
  /// kalanı (önceki düzenlemeler, kaynak) [fork]'ta olduğu gibi kalır.
  Entity _rebaseOnFork(Entity orig, Entity edited, Entity fork) {
    T pick<T>(T o, T e, T f) => o == e ? f : e;
    List<String> pickList(List<String> o, List<String> e, List<String> f) =>
        _listEquals(o, e) ? f : e;
    final fields = Map<String, dynamic>.from(fork.fields);
    for (final k in {...orig.fields.keys, ...edited.fields.keys}) {
      if (_kFieldEquality.equals(orig.fields[k], edited.fields[k])) continue;
      if (edited.fields.containsKey(k)) {
        fields[k] = edited.fields[k];
      } else {
        fields.remove(k);
      }
    }
    return fork.copyWith(
      name: pick(orig.name, edited.name, fork.name),
      source: pick(orig.source, edited.source, fork.source),
      description: pick(orig.description, edited.description, fork.description),
      imagePath: pick(orig.imagePath, edited.imagePath, fork.imagePath),
      dmNotes: pick(orig.dmNotes, edited.dmNotes, fork.dmNotes),
      locationId: pick(orig.locationId, edited.locationId, fork.locationId),
      images: pickList(orig.images, edited.images, fork.images),
      tags: pickList(orig.tags, edited.tags, fork.tags),
      pdfs: pickList(orig.pdfs, edited.pdfs, fork.pdfs),
      fields: fields,
    );
  }

  /// Diff'lenmiş alanlara göre debounce penceresi seç. En geniş window
  /// kazanır (kullanıcı eğer hem isim hem description değiştiriyorsa
  /// description'un 1500ms'i geçerli).
  WriteKind _inferWriteKind(Entity? prev, Entity next) {
    if (prev == null) return WriteKind.shortText;
    if (prev.description != next.description ||
        prev.dmNotes != next.dmNotes) {
      return WriteKind.longText;
    }
    if (!_listEquals(prev.tags, next.tags) ||
        !_listEquals(prev.images, next.images) ||
        !_listEquals(prev.pdfs, next.pdfs)) {
      return WriteKind.listEdit;
    }
    return WriteKind.shortText;
  }

  /// True when [next] differs from [prev] in any user-editable surface.
  /// Pack-link metadata changes alone don't trigger detach.
  bool _isContentChanged(Entity prev, Entity next) {
    return prev.name != next.name ||
        prev.description != next.description ||
        prev.imagePath != next.imagePath ||
        prev.dmNotes != next.dmNotes ||
        prev.locationId != next.locationId ||
        !_listEquals(prev.images, next.images) ||
        !_listEquals(prev.tags, next.tags) ||
        !_listEquals(prev.pdfs, next.pdfs) ||
        !_mapEquals(prev.fields, next.fields);
  }

  bool _listEquals(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  // E4 / F1: deep-equality via `DeepCollectionEquality` from
  // package:collection. Replaces the previous per-key `jsonEncode`
  // pairwise comparison — that was allocating two JSON strings for every
  // field on every update. With 50-field characters this dominated CPU
  // during description editing.
  static const _kFieldEquality = DeepCollectionEquality();

  bool _mapEquals(Map<String, dynamic> a, Map<String, dynamic> b) =>
      _kFieldEquality.equals(a, b);

  /// Birden fazla entity'yi tek seferde ekle (paket import için).
  /// Çağıran taraf önceden pushUndo() yapmalıdır.
  ///
  /// F2: each entity persists as its own Drift row.
  /// F4: each entity also enqueues a `world_entities` upsert outbox row
  /// when the world is online. Delegating per-row to [_writeEntityToCampaign]
  /// keeps local + cloud paths consistent.
  void addEntities(Map<String, Entity> entities) {
    state = {...state, ...entities};
    for (final entity in entities.values) {
      _writeEntityToCampaign(entity, kind: WriteKind.immediate);
    }
  }

  /// Mevcut entity map'inin bir kopyasını döndürür (import service için).
  Map<String, Entity> get currentEntities => Map.unmodifiable(state);

  /// Returns false when the deletion was rejected (pristine synth built-in
  /// entry). UI layer should surface a snackbar.
  bool delete(String entityId) {
    // Read-only SRD reference overlay isn't deletable — it has no package row
    // and would just resurrect on the next reload from the overlay.
    if (_referenceEntityIds.contains(entityId)) return false;
    // F2 reject-on-synth: built-in synth entries have no DB row; deleting
    // would resurrect on next load from the synthesizer. An edit persists
    // a real `world_entities` row at the same id; deleting that row brings
    // the pristine card back on the next load.
    final raw = _campaign.data?['entities'];
    if (raw is Map) {
      final entry = raw[entityId];
      if (entry is Map && entry['_synth'] == true) {
        return false;
      }
    }
    final removed = state[entityId];
    pushUndo(state);
    state = Map.from(state)..remove(entityId);
    // F2: row-level delete. Drops in-memory key + persists `world_entities`
    // delete + bumps `worlds.updated_at` in a single Drift transaction.
    _removeEntityFromCampaign(entityId);
    // Best-effort: silinen entity'ye ait cloud medyayı (R2 + community_assets)
    // temizle. Hayatta kalan entity/paket paylaşıyorsa korunur. Bkz.
    // [EntityMediaCleanupService].
    if (removed != null) {
      // ignore: discarded_futures
      _cleanupEntityMedia(removed);
    }
    _eventBus.emit(EventEnvelope.now(
      EventTypes.entityDeleted,
      {
        'entity_id': entityId,
        'entity_type': removed?.categorySlug ?? '',
      },
      campaignId: _campaignId,
    ));
    return true;
  }

  /// Best-effort: silinen [removed] entity'nin cloud medyasını temizler.
  /// `_isReferencedElsewhere` ref-scan'i entity'nin kendi bayat satırını
  /// görmesin diye önce Drift satırının kesin silinmesini bekler
  /// (`deleteEntity` id ile siler → idempotent, buffer'la yarışsa da güvenli).
  Future<void> _cleanupEntityMedia(Entity removed) async {
    if (_ref.read(authProvider) == null) return;
    final svc = _ref.read(entityMediaCleanupServiceProvider);
    if (svc == null) return;
    try {
      await _campaign.deleteEntity(removed.id);
      await svc.cleanupEntity(_entityToMap(removed));
    } catch (e) {
      debugPrint('entity media cleanup error: $e');
    }
  }

  /// F2: row-level write. Patches the in-memory `entities` map so other
  /// readers see the change immediately, then fires a single-row Drift
  /// write via [ActiveCampaignNotifier.saveEntity]. Linked characters
  /// live on the hub side and are skipped entirely.
  ///
  /// F4 row-level cloud: also enqueue a `world_entities` upsert outbox
  /// row when the world is online + the user is authenticated. The
  /// outbox coalesces by `(target_table, target_pk, op_type)` so rapid
  /// keystrokes collapse to one push.
  void _writeEntityToCampaign(Entity entity,
      {WriteKind kind = WriteKind.shortText}) {
    final data = _campaign.data;
    if (data == null) return;
    if (_linkedCharacterIds.contains(entity.id)) return;
    // Read-only SRD reference overlay never persists into the package.
    if (_referenceEntityIds.contains(entity.id)) return;
    final raw = data['entities'];
    final Map<String, dynamic> entities;
    if (raw is Map<String, dynamic>) {
      entities = raw;
    } else {
      entities = <String, dynamic>{};
      data['entities'] = entities;
    }
    final row = _entityToMap(entity);
    // In-memory map hemen güncellenir (UI watcher'lar latest'i görür);
    // Drift write buffer'a delegate edilir.
    entities[entity.id] = row;

    final worldId = _campaignId;
    _buffer.schedule(
      key: 'entity:${worldId ?? "local"}:${entity.id}',
      kind: kind,
      action: () async {
        await _campaign.saveEntity(entity.id, row);
        // F3: AssetRef grafını DAO write commit sonrası güncelle.
        _ref.read(referenceIndexerProvider).scheduleReindex(
              table: 'world_entities',
              id: entity.id,
              json: row,
              worldId: worldId,
            );
        // Paylaşılan kartın düzenlemesi oyuncuya bulut aynasından gidiyor
        // (push turu + `world_revisions` sinyali, Faz 5.5b); paylaşım
        // satırına dokunmak gerekmiyor.
      },
    );
  }

  /// F2: row-level delete. Drops the id from the in-memory blob then
  /// fires a single-row Drift delete via [ActiveCampaignNotifier.deleteEntity].
  /// Delete debounce yok — immediate flush.
  void _removeEntityFromCampaign(String entityId) {
    final data = _campaign.data;
    if (data == null) return;
    final raw = data['entities'];
    if (raw is Map<String, dynamic>) {
      raw.remove(entityId);
    }
    final worldId = _campaignId;
    // Aynı id için pending entity yazımını iptal et (silinmek üzere).
    _buffer.schedule(
      key: 'entity:${worldId ?? "local"}:$entityId',
      kind: WriteKind.immediate,
      action: () async {
        await _campaign.deleteEntity(entityId);
        // F3: grafdan owner ref'lerini düşür → F4 sweeper orphan'ları siler.
        _ref.read(referenceIndexerProvider).scheduleRemove(
              'world_entities',
              entityId,
            );
      },
    );
  }

  Map<String, dynamic> _entityToMap(Entity e) => entityToRaw(e);
}

/// Serializes an [Entity] back to the raw `{type, attributes, ...}` wire shape
/// held in the campaign blob's `entities` map — the exact inverse of
/// [entityFromRaw].
///
/// Oyuncunun paylaşılan kartı da blob'a aynı şekille girer
/// (`sharedEntityRowToRaw`, Faz 5.5b).
Map<String, dynamic> entityToRaw(Entity e) {
  return {
    'name': e.name,
    'type': e.categorySlug,
    'source': e.source,
    'description': e.description,
    'images': e.images,
    'image_path': e.imagePath,
    'tags': e.tags,
    'dm_notes': e.dmNotes,
    'pdfs': e.pdfs,
    'location_id': e.locationId,
    'attributes': e.fields,
    if (e.packageId != null) 'package_id': e.packageId,
    if (e.packageEntityId != null) 'package_entity_id': e.packageEntityId,
    if (e.linked) 'linked': true,
  };
}

/// Parses a raw campaign/package entity map (the `{type, attributes, ...}` wire
/// shape persisted in `entities`) into a typed [Entity]. Shared by
/// [EntityNotifier._loadFromCampaign] and the SRD reference overlay
/// ([srdReferenceEntitiesProvider]) so both produce identical objects.
Entity entityFromRaw(String id, Map<String, dynamic> map) {
  return Entity(
    id: id,
    name: (map['name'] as String?) ?? 'Unknown',
    categorySlug: _resolveCategorySlug(map),
    source: (map['source'] as String?) ?? '',
    description: (map['description'] as String?) ?? '',
    images: _rawStringList(map['images']),
    imagePath: (map['image_path'] as String?) ?? '',
    tags: _rawStringList(map['tags']),
    dmNotes: (map['dm_notes'] as String?) ?? '',
    pdfs: _rawStringList(map['pdfs']),
    locationId: map['location_id'] as String?,
    fields: _extractEntityFields(map),
    packageId: map['package_id'] as String?,
    packageEntityId: map['package_entity_id'] as String?,
    linked: (map['linked'] as bool?) ?? false,
  );
}

String _resolveCategorySlug(Map<String, dynamic> map) {
  final type = (map['type'] as String?) ?? 'npc';
  return type.toLowerCase().replaceAll(' ', '-');
}

List<String> _rawStringList(dynamic value) {
  if (value is List) return value.map((e) => e.toString()).toList();
  return [];
}

Map<String, dynamic> _extractEntityFields(Map<String, dynamic> map) {
  final fields = <String, dynamic>{};

  final attrs = map['attributes'];
  if (attrs is Map) {
    for (final e in attrs.entries) {
      fields[e.key.toString()] = e.value;
    }
  }

  if (map.containsKey('stats')) fields['stat_block'] = map['stats'];
  if (map.containsKey('combat_stats')) fields['combat_stats'] = map['combat_stats'];

  for (final key in ['traits', 'actions', 'reactions', 'legendary_actions']) {
    if (map.containsKey(key)) fields[key] = map[key];
  }

  if (map.containsKey('spells')) fields['spells'] = map['spells'];
  if (map.containsKey('custom_spells')) fields['custom_spells'] = map['custom_spells'];
  if (map.containsKey('equipment_ids')) fields['equipment_ids'] = map['equipment_ids'];
  if (map.containsKey('inventory')) fields['inventory'] = map['inventory'];

  for (final key in [
    'saving_throws', 'skills', 'damage_vulnerabilities', 'damage_resistances',
    'damage_immunities', 'condition_immunities', 'proficiency_bonus', 'passive_perception',
  ]) {
    if (map.containsKey(key) && map[key] != null && map[key] != '') {
      fields[key] = map[key];
    }
  }

  return fields;
}

final entityProvider =
    StateNotifierProvider<EntityNotifier, Map<String, Entity>>((ref) {
  // Watch only the active campaign name — a new notifier is created
  // when the user opens a different world/package. Data mutations
  // (cloud restore, template update) are observed via
  // campaignRevisionProvider inside the notifier, so the schema
  // rebuild no longer cascades into a full entity reparse.
  ref.watch(activeCampaignProvider);
  return EntityNotifier(
    ref.read(activeCampaignProvider.notifier),
    ref,
    ref.read(eventBusProvider),
    ref.read(pendingWriteBufferProvider),
  );
});
