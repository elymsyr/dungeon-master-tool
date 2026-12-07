import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../application/services/local_media_localizer.dart';
import '../../application/services/srd_core_bootstrap.dart';
import '../../application/services/srd_core_package_bootstrap.dart';
import '../database/util/builtin_synth.dart';
import '../schema/auto_grant_inversion.dart';
import '../schema/rule_effects_migration.dart';
import '../../core/utils/deep_copy.dart';
import '../../domain/entities/schema/builtin/builtin_dnd5e_v2_schema.dart';
import '../../domain/entities/schema/world_schema.dart' as domain;
import '../../domain/entities/schema/world_schema_hash.dart';
import '../../domain/repositories/campaign_repository.dart';
import '../../domain/services/free_template.dart' show isSrdLineage;
import '../../domain/value_objects/world_section_stamps.dart';
import '../database/app_database.dart';
import '../services/first_party_art_service.dart';

const _uuid = Uuid();

/// PR-D3 minimal substitution rewrite of the legacy `CampaignRepositoryImpl`.
///
/// Interface preserved as-is — still `Map<String, dynamic>` based, still
/// implements [CampaignRepository] (rename to `WorldRepository` deferred to
/// PR-D6). Storage moved to v12 DAOs:
///   * `worlds` row carries id/name/template_*/timestamps.
///   * `world_entities` rows carry entities (was `entities` table).
///   * Schema content + every other dynamic key (combat_state, map_data,
///     sessions, mind_maps, ...) is packed into `world_settings.settings_json`.
///     PR-D5 will split map_data / sessions / mind_maps into their own
///     tables for granular CDC; D3 keeps the blob path so the rewrite stays
///     surgical.
class WorldRepositoryImpl implements CampaignRepository {
  final AppDatabase _db;

  WorldRepositoryImpl(this._db);

  static const _schemaSettingsKey = '_world_schema';
  static const _srdOptOutKey = '_srdCoreOptOut';
  static const _typedTopKeys = <String>{
    'world_id',
    'world_name',
    'created_at',
    'entities',
    'world_schema',
    'template_id',
    'template_hash',
    'template_original_hash',
  };

  @override
  Future<List<({String id, String name})>> listWorlds() async {
    final worlds = await _db.worldsDao.getAll();
    return [for (final w in worlds) (id: w.id, name: w.worldName)];
  }

  @override
  Future<Map<String, dynamic>> load(String worldId) => _loadFromDb(worldId);

  @override
  Future<Map<String, dynamic>> loadMetadata(String worldId) async {
    final existing = await _db.worldsDao.getById(worldId);
    if (existing == null) return <String, dynamic>{};
    // `metadata`, `_typedTopKeys` dışında kaldığı için settings blob'una
    // paketleniyor (bkz. `_saveToDb`). Entity satırlarına ve builtin synth'e
    // hiç dokunmadan oradan okunabilir.
    final settingsRow = await _db.worldSettingsDao.get(existing.id);
    final raw = settingsRow?.settingsJson;
    if (raw == null || raw.isEmpty || raw == '{}') return <String, dynamic>{};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        final meta = decoded['metadata'];
        if (meta is Map) return Map<String, dynamic>.from(meta);
      }
    } catch (_) {}
    return <String, dynamic>{};
  }

  @override
  Future<Map<String, dynamic>?> loadSchema(String worldId) async {
    final world = await _db.worldsDao.getById(worldId);
    if (world == null) return null;
    // [loadMetadata] gibi yalnız settings blob'u: kart satırı ve synth yok.
    Object? snapshot;
    try {
      final decoded = jsonDecode(
          (await _db.worldSettingsDao.get(worldId))?.settingsJson ?? '{}');
      if (decoded is Map) snapshot = decoded[_schemaSettingsKey];
    } catch (_) {}
    return _worldSchemaMap(world.templateId ?? 'builtin-dnd5e-default',
        snapshot is Map ? Map<String, dynamic>.from(snapshot) : null);
  }

  @override
  Future<List<Map<String, String>>> installedPackages(String worldId) async {
    final existing = await _db.worldsDao.getById(worldId);
    if (existing == null) return const [];
    final rows = await _db.installedPackagesDao.getByWorld(worldId);
    return [
      for (final r in rows)
        if (r.packageName.isNotEmpty)
          {
            'id': r.packageId,
            'name': r.packageName,
            'version': r.packageVersion,
          },
    ];
  }

  @override
  Future<void> save(String worldId, Map<String, dynamic> data) async {
    final existing = await _db.worldsDao.getById(worldId);
    // Satır yoksa payload'dan kur — trash restore bu yoldan geçiyor.
    // Etiket var olan satırdan okunur; `data` eski bir adı taşıyor olabilir.
    final name = existing?.worldName ??
        (data['world_name'] as String?) ??
        worldId;
    if (existing == null) {
      await _db.worldsDao.upsert(WorldsCompanion.insert(
        id: worldId,
        worldName: name,
      ));
    }
    data['world_id'] = worldId;
    await _saveToDb(worldId, name, data);
  }

  @override
  Future<void> delete(String worldId) async {
    final existing = await _db.worldsDao.getById(worldId);
    if (existing == null) return;

    // Snapshot for trash row before cascade wipe.
    final snapshot = await _loadFromDb(worldId);
    await _db.trashDao.upsert(TrashItemsCompanion.insert(
      id: _uuid.v4(),
      kind: 'world',
      sourceId: worldId,
      payloadJson: jsonEncode(snapshot),
    ));

    await _purgeWorld(worldId);
  }

  @override
  Future<void> purge(String worldId) async {
    if (await _db.worldsDao.getById(worldId) == null) return;
    await _purgeWorld(worldId);
  }

  @override
  Future<String> create(String worldName,
      {domain.WorldSchema? template, bool includeSrd = true}) async {
    if (template == null) {
      throw StateError('Cannot create world without a template');
    }
    final worldId = _uuid.v4();
    final schema = template;
    final currentHash = computeWorldSchemaContentHash(schema);
    final originalHash = schema.originalHash ?? currentHash;

    await _db.worldsDao.upsert(WorldsCompanion.insert(
      id: worldId,
      worldName: worldName,
      templateId: Value(schema.schemaId),
      templateHash: Value(currentHash),
      templateOriginalHash: Value(originalHash),
    ));

    // Persist schema content into world_settings so load() can rebuild the
    // full WorldSchema without needing the template registry. Mirrors what
    // v11 wrote to the now-retired `world_schemas` table.
    final schemaJson =
        deepCopyJson(schema.toJson()) as Map<String, dynamic>;
    await _db.worldSettingsDao.upsert(WorldSettingsCompanion.insert(
      worldId: worldId,
      settingsJson: Value(jsonEncode({
        _schemaSettingsKey: schemaJson,
        if (!includeSrd) _srdOptOutKey: true,
      })),
    ));

    // SRD copies get the SRD pack too (V28), as the free package's cards
    // (SRD-FREE-ALANLAR §8); an empty free template gets none.
    if (includeSrd &&
        (schema.schemaId == builtinDnd5eV2SchemaId || isSrdLineage(schema))) {
      await SrdCorePackageBootstrap(_db).ensureInstalled();
      await SrdCoreBootstrap(_db).ensureImported(
        worldId: worldId,
        build: generateBuiltinDnd5eV2Schema(),
        free: isSrdLineage(schema),
      );
    }

    return worldId;
  }

  @override
  Future<void> saveEntity(
    String worldId,
    String entityId,
    Map<String, dynamic> row,
  ) async {
    await _requireWorld(worldId);
    final entity = _entityCompanion(worldId, entityId, row);
    await _db.transaction(() async {
      // İçerik aynıysa yazılmaz (a3dbfad2'nin settings kuralı): DAO satırı
      // şimdiyle damgalıyor, değişmeyen bir flush satırı buluta boşuna
      // gönderir ve öbür cihazda pull + reload tetiklerdi.
      final old = await _db.worldEntitiesDao.getById(entityId);
      if (old != null && old.copyWithCompanion(entity) == old) return;
      await _db.worldEntitiesDao.upsert(entity);
      await _touchWorld(worldId);
    });
  }

  @override
  Future<void> deleteEntity(String worldId, String entityId) async {
    if (await _db.worldsDao.getById(worldId) == null) return;
    await _db.transaction(() async {
      await _db.worldEntitiesDao.deleteById(entityId);
      await _touchWorld(worldId);
    });
  }

  @override
  Future<void> saveSettingsPatch(
    String worldId,
    Map<String, dynamic> patch, {
    bool touchWorld = true,
  }) async {
    if (patch.isEmpty) return;
    await _requireWorld(worldId);
    await _db.transaction(() async {
      final row = await _db.worldSettingsDao.get(worldId);
      final merged = <String, dynamic>{};
      if (row != null && row.settingsJson.isNotEmpty &&
          row.settingsJson != '{}') {
        try {
          final decoded = jsonDecode(row.settingsJson);
          if (decoded is Map) {
            merged.addAll(Map<String, dynamic>.from(decoded));
          }
        } catch (_) {}
      }
      // Değişmeyen patch = hiç yazma. `stampSections` her çağrıda
      // `_section_updated_at`'i `now()` yaptığı için, içerik birebir aynı
      // olsa bile `settings_json` bayt bayt farklı çıkıyordu; bulut aynasında
      // UPDATE `IS DISTINCT FROM` oluyor ve `world_revisions` boşuna
      // artıyordu — echo guard'ın (096) absorbe edemediği tek durum.
      // `WorldMapScreen.deactivate` harita sekmesinden her çıkışta `map_data`
      // yazdığı için bu, hiçbir düzenleme yapılmayan her oturumda oluyordu.
      // Bayt eşitliği tek yönlü güvenli: eşitse içerik kesin aynı, değilse
      // bugünkü davranış aynen sürüyor.
      final unchanged = patch.entries.every((e) =>
          merged.containsKey(e.key) &&
          jsonEncode(merged[e.key]) == jsonEncode(e.value));
      if (unchanged) return;
      merged.addAll(patch);
      if (touchWorld) stampSections(merged, patch.keys);
      await _db.worldSettingsDao.upsert(WorldSettingsCompanion(
        worldId: Value(worldId),
        settingsJson: Value(jsonEncode(merged)),
        updatedAt: touchWorld ? Value(DateTime.now()) : const Value.absent(),
      ));
      if (touchWorld) await _touchWorld(worldId);
    });
  }

  @override
  Future<void> saveMapData(
    String worldId,
    Map<String, dynamic> mapData,
  ) async {
    await _requireWorld(worldId);
    await _db.transaction(() async {
      // `saveSettingsPatch`'teki korumanın aynısı: `WorldMapScreen.deactivate`
      // harita sekmesinden her çıkışta buraya yazıyor; aynı gövdeyi yeni
      // `updated_at` ile yazmak bulutta `world_map_data` revizyonunu boşuna
      // artırıyordu (el testi 1.2).
      final dataJson = jsonEncode(mapData);
      final row = await _db.worldMapDataDao.get(worldId);
      if (row != null && row.dataJson == dataJson) return;
      await _db.worldMapDataDao.upsert(WorldMapDataCompanion(
        worldId: Value(worldId),
        dataJson: Value(dataJson),
        updatedAt: Value(DateTime.now()),
      ));
      await _touchWorld(worldId);
    });
  }

  @override
  Future<void> saveSessions(
    String worldId,
    List<Map<String, dynamic>> sessions,
  ) async {
    if (sessions.isEmpty) return;
    await _requireWorld(worldId);
    final companions = _sessionCompanions(worldId, sessions);
    if (companions.isEmpty) return;
    await _db.transaction(() async {
      await _db.worldSessionsDao.upsertAll(companions);
      await _touchWorld(worldId);
    });
  }

  @override
  Future<void> saveSession(
    String worldId,
    Map<String, dynamic> session,
  ) async {
    await saveSessions(worldId, [session]);
  }

  @override
  Future<void> deleteSession(String worldId, String sessionId) async {
    if (await _db.worldsDao.getById(worldId) == null) return;
    await _db.transaction(() async {
      await _db.worldSessionsDao.deleteById(sessionId);
      await _touchWorld(worldId);
    });
  }

  /// `sessions` blob satırlarını `world_sessions` companion'larına çevirir.
  /// Typed kolonlar iç blob'dan çıkarılır — kendi alanlarında taşınıyorlar.
  List<WorldSessionsCompanion> _sessionCompanions(
    String worldId,
    List<Map<String, dynamic>> sessions,
  ) {
    final companions = <WorldSessionsCompanion>[];
    for (final s in sessions) {
      final id = s['id'];
      if (id is! String) continue;
      final inner = Map<String, dynamic>.from(s)
        ..remove('id')
        ..remove('name')
        ..remove('is_active')
        ..remove('sort_order');
      companions.add(WorldSessionsCompanion(
        id: Value(id),
        worldId: Value(worldId),
        name: Value((s['name'] as String?) ?? ''),
        dataJson: Value(jsonEncode(inner)),
        isActive: Value((s['is_active'] as bool?) ?? false),
        sortOrder: Value((s['sort_order'] as num?)?.toInt() ?? 0),
        updatedAt: Value(DateTime.now()),
      ));
    }
    return companions;
  }

  Future<void> _touchWorld(String worldId) async {
    // UPDATE only — `insertOnConflictUpdate` worldName gibi NOT NULL
    // alanları ister, ama burada salt timestamp bump amaçlı; INSERT path'i
    // çağrılırsa worldName eksik → InvalidDataException.
    await (_db.update(_db.worlds)..where((t) => t.id.equals(worldId)))
        .write(WorldsCompanion(updatedAt: Value(DateTime.now())));
  }

  WorldEntitiesCompanion _entityCompanion(
    String worldId,
    String entityId,
    Map<String, dynamic> m,
  ) {
    return WorldEntitiesCompanion.insert(
      id: entityId,
      worldId: worldId,
      categorySlug: (m['type'] as String? ?? 'npc')
          .toLowerCase()
          .replaceAll(' ', '-'),
      name: m['name'] as String? ?? 'Unknown',
      source: Value(m['source'] as String? ?? ''),
      description: Value(m['description'] as String? ?? ''),
      imagePath: Value(m['image_path'] as String? ?? ''),
      imagesJson: Value(jsonEncode(m['images'] ?? [])),
      tagsJson: Value(jsonEncode(m['tags'] ?? [])),
      dmNotes: Value(m['dm_notes'] as String? ?? ''),
      pdfsJson: Value(jsonEncode(m['pdfs'] ?? [])),
      locationId: Value(m['location_id'] as String?),
      fieldsJson: Value(jsonEncode(m['attributes'] ?? {})),
      packageId: Value(m['package_id'] as String?),
      packageEntityId: Value(m['package_entity_id'] as String?),
      linked: Value((m['linked'] as bool?) ?? false),
    );
  }

  @override
  Future<bool> restoreFromTrash(String trashId) async {
    final trash = await _db.trashDao.getById(trashId);
    if (trash == null || trash.kind != 'world') return false;
    try {
      final payload = jsonDecode(trash.payloadJson) as Map<String, dynamic>;
      // `sourceId` dünyanın kendi id'si — geri yükleme onunla yapılır, isimle
      // değil. Aynı id hâlâ duruyorsa trash satırı bayattır: sessizce düşür,
      // yoksa `save` yaşayan dünyanın üstüne eski bir anlık görüntü yazar.
      final worldId = trash.sourceId;
      if (await _db.worldsDao.getById(worldId) != null) {
        await _db.trashDao.deleteById(trashId);
        return false;
      }
      await save(worldId, payload);
      await _db.trashDao.deleteById(trashId);
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> permanentlyDelete(String trashId) =>
      _db.trashDao.deleteById(trashId);

  @override
  Future<String> copy({
    required String sourceId,
    required String destinationName,
  }) async {
    final src = await _db.worldsDao.getById(sourceId);
    if (src == null) {
      throw StateError('Source world not found: $sourceId');
    }

    final srcData = await _loadFromDb(sourceId);
    final newId = _uuid.v4();

    // Kartların ve oturumların hepsi kaynakta duruyor, yani hepsi yenilenir.
    var data = (await claimIds(newId, srcData)).data;
    data['world_name'] = destinationName;

    // Dosyalar kopyanın klasörüne — kaynağın klasörünü gösterirlerse kaynak
    // silinince ya da süpürge temizleyince kopyada kırılırlar. Önce dünya
    // klasörünün tamamı (resim, PDF, ek, markdown resmi), sonra klasör
    // dışındaki ham resim yolları.
    data = await LocalMediaLocalizer.copyWorldFiles(data, sourceId, newId);
    await LocalMediaLocalizer.localizeWorldPayload(data, newId);

    await _db.worldsDao.upsert(WorldsCompanion.insert(
      id: newId,
      worldName: destinationName,
      templateId: Value(src.templateId),
      templateHash: Value(src.templateHash),
      templateOriginalHash: Value(src.templateOriginalHash),
    ));
    await _saveToDb(newId, destinationName, data);
    for (final link in await _db.installedPackagesDao.getByWorld(sourceId)) {
      await _db.installedPackagesDao
          .upsert(link.toCompanion(false).copyWith(worldId: Value(newId)));
    }
    return newId;
  }

  @override
  Future<({Map<String, dynamic> data, Map<String, String> ids})> claimIds(
    String worldId,
    Map<String, dynamic> data, {
    Iterable<String> rekey = const [],
  }) async {
    final entityOwners = await _db.worldEntitiesDao.ownersOutside(worldId);
    final sessionOwners = await _db.worldSessionsDao.ownersOutside(worldId);
    final shared = rekey.toSet();
    String fresh(String old) => shared.contains(old)
        ? _uuid.v5(Namespace.url.value, '$worldId/$old')
        : _uuid.v4();
    final fromWorld = data['world_id'];
    final ids = <String, String>{
      if (fromWorld is String && fromWorld != worldId) fromWorld: worldId,
    };
    // Yerleşik SRD kartı (synth ya da synth id'sinde fork) dünya başına v5
    // id taşır; yeni dünyanın sentezi aynı kartı kendi id'siyle üretir.
    final synthFrom = fromWorld is String &&
        fromWorld != worldId &&
        Uuid.isValidUUID(fromString: fromWorld) &&
        Uuid.isValidUUID(fromString: worldId);
    final entities = data['entities'] as Map<String, dynamic>? ?? const {};
    for (final e in entities.entries) {
      final packageEntityId = (e.value as Map)['package_entity_id'];
      if (synthFrom &&
          packageEntityId is String &&
          e.key == synthBuiltinEntityId(fromWorld, packageEntityId)) {
        ids[e.key] = synthBuiltinEntityId(worldId, packageEntityId);
      } else if (shared.contains(e.key) || entityOwners.containsKey(e.key)) {
        ids[e.key] = fresh(e.key);
      }
    }
    for (final s in data['sessions'] as List? ?? const []) {
      final id = s is Map ? s['id'] : null;
      if (id is String &&
          (shared.contains(id) || sessionOwners.containsKey(id))) {
        ids[id] = fresh(id);
      }
    }
    // Payload'ın dışında kalanlar (paketli dünyanın PC'leri): kartlardaki
    // bahsetmeleri de çevrilsin.
    for (final id in shared) {
      ids.putIfAbsent(id, () => fresh(id));
    }
    if (ids.isEmpty) return (data: data, ids: ids);
    // Synth satırlar zaten yazılmıyor; ağacı taramadan önce at.
    final remapped = remapIdsJson({
      ...data,
      // Anahtar yoksa ekleme — `entities`'siz payload metadata-only save.
      if (data.containsKey('entities'))
        'entities': {
          for (final e in entities.entries)
            if ((e.value as Map)[synthFlagKey] != true) e.key: e.value,
        },
    }, ids) as Map<String, dynamic>;
    return (data: remapped, ids: ids);
  }

  /// World etiketini değiştir — tek UPDATE.
  ///
  /// Medya klasörü `worldDir(worldId)` ile anahtarlı, yani yeniden adlandırma
  /// diskte hiçbir şeye dokunmuyor. Eskiden klasör taşınıyordu ama gövdedeki
  /// **mutlak** yollar eski klasörü göstermeye devam ettiği için yeniden
  /// adlandırılan her dünyanın resimleri kırılıyordu.
  @override
  Future<void> renameWorld(String worldId, String newName) async {
    final now = DateTime.now();
    await (_db.update(_db.worlds)..where((t) => t.id.equals(worldId)))
        .write(WorldsCompanion(
      worldName: Value(newName),
      updatedAt: Value(now),
      renamedAt: Value(now),
    ));
  }

  // ── Internal helpers ─────────────────────────────────────────────────────

  Future<void> _requireWorld(String worldId) async {
    if (await _db.worldsDao.getById(worldId) == null) {
      throw StateError('World not found: $worldId');
    }
  }

  Future<Map<String, dynamic>> _loadFromDb(String worldId) async {
    final world = await _db.worldsDao.getById(worldId);
    if (world == null) {
      throw StateError('World not found: $worldId');
    }

    // Settings blob — packed dynamic state + schema snapshot.
    final settingsRow = await _db.worldSettingsDao.get(worldId);
    final settingsBlob = <String, dynamic>{};
    if (settingsRow != null &&
        settingsRow.settingsJson.isNotEmpty &&
        settingsRow.settingsJson != '{}') {
      try {
        final decoded = jsonDecode(settingsRow.settingsJson);
        if (decoded is Map) {
          settingsBlob.addAll(Map<String, dynamic>.from(decoded));
        }
      } catch (_) {}
    }

    final schemaSnapshot =
        settingsBlob.remove(_schemaSettingsKey) as Map<String, dynamic>?;

    // Entities — joined from world_entities + synthesised built-in pack
    // entries (F1: built-in pack rows live in `package_entities`, not
    // duplicated per world).
    final entityRows = await _db.worldEntitiesDao.getByWorld(worldId);
    final entitiesMap = <String, dynamic>{};
    final coveredPackageEntityIds = <String>{};
    for (final e in entityRows) {
      entitiesMap[e.id] = {
        'name': e.name,
        'type': e.categorySlug,
        'source': e.source,
        'description': e.description,
        'image_path': e.imagePath,
        'images': jsonDecode(e.imagesJson),
        'tags': jsonDecode(e.tagsJson),
        'dm_notes': e.dmNotes,
        'pdfs': jsonDecode(e.pdfsJson),
        'location_id': e.locationId,
        // Read-time conversion of retired `rule_effects` / `granted_modifiers`
        // rows into named grant fields. No-op (identical map) on converted
        // data; converted shape persists on the next save.
        'attributes': migrateRuleEffects(
            Map<String, dynamic>.from(jsonDecode(e.fieldsJson) as Map)),
        if (e.packageId != null) 'package_id': e.packageId,
        if (e.packageEntityId != null) 'package_entity_id': e.packageEntityId,
        if (e.linked) 'linked': true,
      };
      if (e.packageEntityId != null) {
        coveredPackageEntityIds.add(e.packageEntityId!);
      }
    }
    // Self-heal: ensure the built-in SRD pack link exists before synthesis.
    // A player who joined before the link-based idempotency fix has no
    // installed_packages row — without this, synthesis yields nothing and
    // the built-in catalog is empty. Cheap when already linked (one query).
    // An SRD copy's world (free template, V28) keeps its pack link the same
    // way. Read off the raw snapshot: `isSrdLineage` without a full parse.
    final srdCopy = schemaSnapshot?['freeRootId'] == builtinDnd5eV2SchemaId;
    final srdWorld = world.templateId == builtinDnd5eV2SchemaId || srdCopy;
    if (srdWorld && settingsBlob[_srdOptOutKey] != true) {
      await SrdCorePackageBootstrap(_db).ensureInstalled();
      await SrdCoreBootstrap(_db).ensureImported(
        worldId: worldId,
        build: generateBuiltinDnd5eV2Schema(),
        free: srdCopy,
      );
    }
    final synth = await synthesizeWorldBuiltins(
      _db,
      worldId,
      existingPackageEntityIds: coveredPackageEntityIds,
    );
    if (synth.entries.isNotEmpty) {
      entitiesMap.addAll(synth.entries);
    }

    // Cross-entity read-time conversion: move any surviving `auto_granted_by`
    // off the feat and onto the class/species card that grants it. Runs after
    // the synth merge because the source card may be a built-in row that only
    // exists in `entitiesMap` at this point. No-op on converted worlds.
    invertAutoGrants(entitiesMap);

    final templateId = world.templateId ?? 'builtin-dnd5e-default';
    final templateHash = world.templateHash;
    final templateOriginalHash = world.templateOriginalHash;
    final worldSchemaMap = _worldSchemaMap(templateId, schemaSnapshot);

    // Granular `world_map_data` Drift row — source-of-truth for map_data.
    // Settings_json may still carry a legacy `map_data` key (DM dual-write);
    // the typed row wins if present. App reopen path: without this, map
    // image vanishes on close→open when settings_json drift gets out of
    // sync with cloud (force-close before flush, partial sync, etc.).
    Map<String, dynamic>? mapDataOverride;
    final mapDataRow = await _db.worldMapDataDao.get(world.id);
    if (mapDataRow != null &&
        mapDataRow.dataJson.isNotEmpty &&
        mapDataRow.dataJson != '{}') {
      try {
        final decoded = jsonDecode(mapDataRow.dataJson);
        if (decoded is Map) {
          mapDataOverride = Map<String, dynamic>.from(decoded);
        }
      } catch (_) {}
    }

    // Granular `world_sessions` Drift rows — source-of-truth for sessions.
    // Settings_json no longer carries sessions (PR-SYNC-3). Reconstruct from
    // typed rows so session tab persists across app reopens (without this,
    // sessions only live in-memory after a cloud sync apply).
    List<Map<String, dynamic>>? sessionsOverride;
    final sessionRows = await _db.worldSessionsDao.getByWorld(world.id);
    if (sessionRows.isNotEmpty) {
      sessionsOverride = <Map<String, dynamic>>[];
      for (final row in sessionRows) {
        Map<String, dynamic> inner = <String, dynamic>{};
        if (row.dataJson.isNotEmpty && row.dataJson != '{}') {
          try {
            final decoded = jsonDecode(row.dataJson);
            if (decoded is Map) {
              inner = Map<String, dynamic>.from(decoded);
            }
          } catch (_) {}
        }
        sessionsOverride.add(<String, dynamic>{
          ...inner,
          'id': row.id,
          'name': row.name,
          'is_active': row.isActive,
          'sort_order': row.sortOrder,
        });
      }
    }

    return {
      ...settingsBlob, // combat_state, mind_maps, map_view, mind_map_views, …
      'world_id': world.id,
      'world_name': world.worldName,
      'created_at': world.createdAt.toIso8601String(),
      'entities': entitiesMap,
      'world_schema': worldSchemaMap,
      'template_id': templateId,
      'template_hash': ?templateHash,
      'template_original_hash': ?templateOriginalHash,
      // Granular tables override anything that may have leaked into
      // settings_json blob — see comments above.
      if (mapDataOverride != null) 'map_data': mapDataOverride,
      if (sessionsOverride != null) 'sessions': sessionsOverride,
    };
  }

  /// Built-in category JSON, keyed by build, cached once (the generator is
  /// deterministic except for timestamps). Used by the load-time overlay.
  static List<Map<String, dynamic>>? _builtinCategoryJsonCache;

  static List<Map<String, dynamic>> _builtinCategoryJson() {
    final cached = _builtinCategoryJsonCache;
    if (cached != null) return cached;
    final schemaMap =
        deepCopyJson(generateBuiltinDnd5eV2Schema().schema.toJson())
            as Map<String, dynamic>;
    final cats = schemaMap['categories'];
    final out = <Map<String, dynamic>>[
      if (cats is List)
        for (final c in cats)
          if (c is Map) Map<String, dynamic>.from(c),
    ];
    return _builtinCategoryJsonCache = out;
  }

  /// Append any built-in category absent (by slug) from [snapshot]'s category
  /// list, preserving existing/custom categories and their order.
  /// The `world_schema` of [load] and [loadSchema]. Legacy world_schemas
  /// table is gone — schema content rides in world_settings.settings_json
  /// under `_world_schema` ([snapshot]).
  Map<String, dynamic> _worldSchemaMap(
      String templateId, Map<String, dynamic>? snapshot) {
    if (snapshot == null) {
      // No snapshot at all = the world was joined, not created (`create`
      // always writes one, and the schema is not a mirrored table, so nothing
      // else fills the gap). Without a schema here the reader falls back to
      // the legacy v1 default, whose 18 categories miss every Tier-1 slug a
      // shared card uses (`weapon`, `species`, `subclass`, `creature-action`,
      // …); an unknown slug means no category, so the card body is skipped
      // and only name/description/image render.
      return deepCopyJson(generateBuiltinDnd5eV2Schema().schema.toJson())
          as Map<String, dynamic>;
    }
    final map = Map<String, dynamic>.from(snapshot);
    // Self-heal: a built-in world's stored schema snapshot predates newer
    // built-in categories (e.g. the `subspecies` category added 2026-06).
    // Overlay any built-in category missing from the snapshot so existing
    // worlds surface it without a per-world migration; user/custom (Tier-2)
    // categories in the snapshot are preserved. Snapshot stays untouched on
    // disk — refreshed naturally next time the schema is saved.
    return templateId == builtinDnd5eV2SchemaId
        ? _overlayMissingBuiltinCategories(map)
        : map;
  }

  Map<String, dynamic> _overlayMissingBuiltinCategories(
      Map<String, dynamic> snapshot) {
    final cats = snapshot['categories'];
    if (cats is! List) return snapshot;
    final present = <String>{
      for (final c in cats)
        if (c is Map && c['slug'] is String) c['slug'] as String,
    };
    final additions = [
      for (final c in _builtinCategoryJson())
        if (c['slug'] is String && !present.contains(c['slug'])) c,
    ];
    if (additions.isEmpty) return snapshot;
    final merged = Map<String, dynamic>.from(snapshot);
    merged['categories'] = [...cats, ...additions];
    return merged;
  }

  Future<void> _saveToDb(
    String worldId,
    String worldName,
    Map<String, dynamic> data,
  ) async {
    final stateBlob = <String, dynamic>{};
    for (final entry in data.entries) {
      if (_typedTopKeys.contains(entry.key)) continue;
      stateBlob[entry.key] = entry.value;
    }

    // Schema snapshot rides inside settings_json (legacy world_schemas table
    // is gone in v12).
    final schemaData = data['world_schema'] as Map<String, dynamic>?;
    if (schemaData != null) {
      stateBlob[_schemaSettingsKey] = schemaData;
    }

    final templateId = data['template_id'] as String?;
    final templateHash = data['template_hash'] as String?;
    final templateOriginalHash = data['template_original_hash'] as String?;

    await _db.transaction(() async {
      await _db.worldsDao.upsert(WorldsCompanion(
        id: Value(worldId),
        worldName: Value(worldName),
        templateId: Value(templateId),
        templateHash: Value(templateHash),
        templateOriginalHash: Value(templateOriginalHash),
        updatedAt: Value(DateTime.now()),
      ));

      // Bu yol değişmeyen satırı yeniden yazmaz (RAPOR-2 #5): her satırı
      // "şimdi" damgalamak, şablon istemi gibi yalnız bilgi değiştiren bir
      // kaydı öbür cihazdaki daha yeni düzenlemenin önüne geçiriyordu (LWW).
      final settingsJson = jsonEncode(stateBlob);
      if ((await _db.worldSettingsDao.get(worldId))?.settingsJson !=
          settingsJson) {
        await _db.worldSettingsDao.upsert(WorldSettingsCompanion(
          worldId: Value(worldId),
          settingsJson: Value(settingsJson),
          updatedAt: Value(DateTime.now()),
        ));
      }

      // Granular tabloları da yaz — `_loadFromDb` bunları settings_json'a
      // **tercih ediyor**. Yalnız blob'a yazmak, hedefte zaten satır varsa
      // gelen map/session'ı görünmez kılıyordu: cloud restore ve `.dmtz`
      // import "harita ve oturumlar gelmedi" diye görünüyordu. Anahtar
      // yoksa dokunulmaz — `entities`'teki metadata-only save korumasının
      // aynısı (bkz. aşağıdaki PR-B5 notu).
      if (data.containsKey('map_data')) {
        final mapData = data['map_data'];
        final mapJson = mapData is Map ? jsonEncode(mapData) : null;
        if (mapJson != null &&
            (await _db.worldMapDataDao.get(worldId))?.dataJson != mapJson) {
          await _db.worldMapDataDao.upsert(WorldMapDataCompanion(
            worldId: Value(worldId),
            dataJson: Value(mapJson),
            updatedAt: Value(DateTime.now()),
          ));
        }
      }

      if (data.containsKey('sessions')) {
        final raw = data['sessions'];
        final incoming = <Map<String, dynamic>>[
          if (raw is List)
            for (final e in raw)
              if (e is Map) Map<String, dynamic>.from(e),
        ];
        // Full replace: bu dünyanın gelen listede olmayan satırları düşer.
        // `saveSessions` (tekil/kısmi yazım yolu) aksine burada silme var —
        // import/restore semantiği `entities` ile aynı.
        final keep = {
          for (final s in incoming)
            if (s['id'] is String) s['id'] as String,
        };
        final old = <String, WorldSession>{};
        for (final row in await _db.worldSessionsDao.getByWorld(worldId)) {
          if (!keep.contains(row.id)) {
            await _db.worldSessionsDao.deleteById(row.id);
          } else {
            old[row.id] = row;
          }
        }
        final changed = [
          for (final c in _sessionCompanions(worldId, incoming))
            if (old[c.id.value] case final o
                when o == null ||
                    o.copyWithCompanion(
                            c.copyWith(updatedAt: const Value.absent())) !=
                        o)
              c,
        ];
        if (changed.isNotEmpty) {
          await _db.worldSessionsDao.upsertAll(changed);
        }
      }

      // Entities — full replace, mirrors v11 semantics. F2 (row-level
      // migration) drives per-row updates via [saveEntity] / [deleteEntity];
      // this bulk path stays as the import/restore safety net.
      //
      // F1: entries marked `_synth: true` come from the built-in pack
      // synthesiser and never persist. EntityNotifier edits drop the flag
      // (its `_entityToMap` produces a fresh map), so an edited built-in
      // entry naturally writes through and forks at the same synth id.
      //
      // Wipe defense (PR-B5): a payload that does NOT contain the
      // `entities` key is treated as "metadata-only save" — DO NOT delete the
      // existing rows. The cloud reconciler / preserve hydrators strip the
      // entities key from world_state because they're carried per-row through
      // granular tables; passing such a payload here used to wipe the world.
      // Trash restore, package import, and explicit re-save call sites still
      // pass the `entities` key (even if empty) and get full-replace semantics.
      if (data.containsKey('entities')) {
        final entities = data['entities'] as Map<String, dynamic>? ?? {};
        final companions = <WorldEntitiesCompanion>[];
        for (final e in entities.entries) {
          final m = Map<String, dynamic>.from(e.value as Map);
          if (m[synthFlagKey] == true) continue;
          companions.add(_entityCompanion(worldId, e.key, m));
        }
        // Full replace, ama yalnız fark: gelmeyen satır silinir (tombstone),
        // değişmeyen satır olduğu gibi kalır (`saveEntity`'nin kuralı).
        final old = {
          for (final r in await _db.worldEntitiesDao.getByWorld(worldId))
            r.id: r,
        };
        final keep = {for (final c in companions) c.id.value};
        final gone = [
          for (final id in old.keys)
            if (!keep.contains(id)) id,
        ];
        if (gone.isNotEmpty) await _db.worldEntitiesDao.deleteByIds(gone);
        final changed = [
          for (final c in companions)
            if (old[c.id.value] case final o
                when o == null || o.copyWithCompanion(c) != o)
              c,
        ];
        if (changed.isNotEmpty) {
          await _db.worldEntitiesDao.upsertAll(changed);
        }
      }
    });
  }

  Future<void> _purgeWorld(String worldId) async {
    await _db.transaction(() async {
      // Capture this world's package links BEFORE removing them so we can
      // purge orphaned materialized package rows (Req 3 lifecycle).
      final pkgLinks = await _db.installedPackagesDao.getByWorld(worldId);
      await _db.worldEntitiesDao.deleteByWorld(worldId);
      await _db.worldSettingsDao.deleteByWorld(worldId);
      await _db.worldMapDataDao.deleteByWorld(worldId);
      await _db.worldSessionsDao.deleteByWorld(worldId);
      await _db.installedPackagesDao.deleteByWorld(worldId);
      // After this world's links are gone, drop any materialized package whose
      // only home was this world. Standalone installs leave NO installed_packages
      // link, so they never appear here; built-in SRD is name-guarded; packages
      // still linked in another world survive (countWorldsForPackage > 0).
      for (final link in pkgLinks) {
        if (isBuiltinPackageName(link.packageName)) continue;
        if (await _db.installedPackagesDao
                .countWorldsForPackage(link.packageId) >
            0) {
          continue;
        }
        await _db.packagesDao.deleteEntitiesByPackage(link.packageId);
        await _db.packagesDao.deleteSchemasByPackage(link.packageId);
        await _db.packagesDao.deletePackage(link.packageId);
      }
      await _db.entitySharesDao.deleteByWorld(worldId);
      await _db.worldMembersDao.deleteByWorld(worldId);
      await _db.worldInvitesDao.deleteByWorld(worldId);
      await _db.worldPackagesDao.deleteByWorld(worldId);
      await _db.mapPinsDao.deleteByWorld(worldId);
      await _db.timelinePinsDao.deleteByWorld(worldId);
      await _db.worldsDao.deleteById(worldId);
      // Dünya gitti → tombstone'ların gideceği bulut satırı da yok (dünya
      // satırı CASCADE ile hepsini düşürür). Silinmezlerse push hiç
      // koşmayacağı için sonsuza kadar birikirlerdi.
      await _db.customStatement(
          'DELETE FROM sync_tombstones WHERE world_id = ?', [worldId]);
    });
    // Dunya ile birlikte dusen paketlerin kart gorselleri de cache'te
    // kalmasin. Transaction disinda: dosya IO'su DB kilidini tutmasin.
    await FirstPartyArtService.sweepUnreferenced(_db);
  }
}
