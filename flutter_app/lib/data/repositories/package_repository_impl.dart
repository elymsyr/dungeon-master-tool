import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:path/path.dart' as p;

import '../../application/services/srd_core_package_bootstrap.dart';
import '../../core/config/app_paths.dart';
import '../../core/utils/deep_copy.dart';
import 'package:uuid/uuid.dart';

import '../../domain/entities/package_info.dart';
import '../../domain/entities/schema/builtin/builtin_dnd5e_v2_schema.dart';
import '../../domain/entities/schema/world_schema.dart' as domain;
import '../../domain/entities/schema/world_schema_hash.dart';
import '../../domain/repositories/package_repository.dart';
import '../database/app_database.dart';
import '../services/first_party_art_service.dart';
import '../../application/services/joined_world.dart';

const _uuid = Uuid();

/// True when a package row's stateJson carries a free template (K6: such a
/// package never goes online or to the marketplace).
bool isFreePackageState(String stateJson) =>
    PackageRepositoryImpl._decodeState(stateJson)?[
        PackageRepositoryImpl._freeSchemaKey] !=
    null;

/// True when the package was created without the SRD: its screen then shows
/// no SRD reference cards (packages made before this always show them).
bool isSrdOptOutPackageState(String stateJson) =>
    PackageRepositoryImpl._decodeState(stateJson)?[
        PackageRepositoryImpl._srdOptOutKey] ==
    true;

/// PR-D4 v12 rewrite. Packages now route through `PackagesDao` (Packages +
/// PackageSchemas + PackageEntities) and trash through `TrashDao`. The old
/// `package_local_ds.dart` sidecar JSON store is gone.
class PackageRepositoryImpl implements PackageRepository {
  final AppDatabase _db;

  PackageRepositoryImpl(this._db);

  @override
  Future<List<String>> getAvailable() async {
    final rows = await _db.packagesDao.getAll();
    return rows.map((p) => p.name).toList()..sort();
  }

  @override
  Future<List<PackageInfo>> getPackageInfoList() async {
    // DB-2: 3 lightweight queries instead of 1 + 2N — count entities via a
    // grouped count and project only schema names, so we never materialise the
    // ~1000-1500 SRD rows (or the big schema JSON blobs) just to display a list.
    final rows = await _db.packagesDao.getAll();
    final counts = await _db.packagesDao.countEntitiesByPackage();
    final schemaNames = await _db.packagesDao.firstSchemaNameByPackage();
    return [
      for (final pkg in rows)
        PackageInfo(
          name: pkg.name,
          templateName: schemaNames[pkg.id] ?? '',
          entityCount: counts[pkg.id] ?? 0,
        ),
    ];
  }

  @override
  Future<Map<String, dynamic>> load(String packageName) async {
    final existing = await _findByName(packageName);
    if (existing == null) {
      throw StateError('Package not found: $packageName');
    }
    return _loadFromDb(existing.id);
  }

  @override
  Future<Map<String, dynamic>> loadMetadata(String packageName) async {
    final existing = await _findByName(packageName);
    final meta = existing == null ? null : _decodeState(existing.stateJson)?['metadata'];
    return meta is Map ? Map<String, dynamic>.from(meta) : <String, dynamic>{};
  }

  @override
  Future<void> save(String packageName, Map<String, dynamic> data) async {
    if (isBuiltinPackageName(packageName)) {
      // Built-in pack is regenerated from code on every app start.
      return;
    }
    final existing = await _findByName(packageName);
    if (existing != null) {
      await _claimEntityIds(existing.id, data);
      await _saveToDb(existing.id, packageName, data);
      return;
    }
    // Payload'ın `package_id`'si başka bir paketinse (aynı ilanı ikinci kez
    // indirmek, katalogdan kopya kurmak) yeni paket o satırı devralırdı.
    var packageId = data['package_id'] as String?;
    if (packageId != null &&
        await _db.packagesDao.getById(packageId) != null) {
      packageId = null;
    }
    packageId ??= _uuid.v4();
    data['package_id'] = packageId;
    await _claimEntityIds(packageId, data);
    await _db.packagesDao.upsertPackage(PackagesCompanion.insert(
      id: packageId,
      name: packageName,
    ));
    await _saveToDb(packageId, packageName, data);
  }

  @override
  Future<void> delete(String packageName) async {
    if (isBuiltinPackageName(packageName)) {
      // Built-in pack — protected. UI also blocks Delete; this is the
      // belt-and-suspenders fallback for any non-UI caller.
      return;
    }
    final existing = await _findByName(packageName);
    if (existing == null) return;

    // Snapshot for trash row before cascade wipe.
    Map<String, dynamic> snapshot = const {};
    try {
      snapshot = await _loadFromDb(existing.id);
    } catch (_) {}
    await _db.trashDao.upsert(TrashItemsCompanion.insert(
      id: _uuid.v4(),
      kind: 'package',
      sourceId: existing.id,
      payloadJson: jsonEncode({
        ...snapshot,
        '_original_name': packageName,
      }),
    ));

    await _purgePackage(existing.id);
  }

  /// Restore a soft-deleted package from `trash_items`. UI passes the trash
  /// row id; previously this was a directory name on disk.
  @override
  Future<bool> restoreFromTrash(String trashId) async {
    final trash = await _db.trashDao.getById(trashId);
    if (trash == null || trash.kind != 'package') return false;
    try {
      final payload = jsonDecode(trash.payloadJson) as Map<String, dynamic>;
      final originalName = (payload.remove('_original_name') as String?) ??
          (payload['package_name'] as String?) ??
          trash.sourceId;
      // Conflict — skip restore if a package with that name already exists.
      final clash = await _findByName(originalName);
      if (clash != null) {
        await _db.trashDao.deleteById(trashId);
        return false;
      }
      await save(originalName, payload);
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
  Future<String> create(String packageName,
      {domain.WorldSchema? template, bool includeSrd = true}) async {
    final existing = await _findByName(packageName);
    if (existing != null) {
      throw StateError('Package already exists: $packageName');
    }

    final packageId = _uuid.v4();
    final schema = template;

    await _db.packagesDao.upsertPackage(PackagesCompanion.insert(
      id: packageId,
      name: packageName,
      stateJson: Value(jsonEncode({
        if (schema?.freeRootId != null) _freeSchemaKey: schema!.toJson(),
        if (!includeSrd) _srdOptOutKey: true,
      })),
    ));

    if (schema != null) {
      final schemaJson =
          deepCopyJson(schema.toJson()) as Map<String, dynamic>;
      final currentHash = computeWorldSchemaContentHash(schema);
      final originalHash = schema.originalHash ?? currentHash;
      await _db.packagesDao.upsertSchema(PackageSchemasCompanion.insert(
        id: _uuid.v4(),
        packageId: packageId,
        name: Value(schema.name),
        version: Value(schema.version),
        categoriesJson: Value(jsonEncode(schemaJson['categories'] ?? [])),
        encounterConfigJson:
            Value(jsonEncode(schemaJson['encounterConfig'] ?? {})),
        encounterLayoutsJson:
            Value(jsonEncode(schemaJson['encounterLayouts'] ?? [])),
        metadataJson: Value(jsonEncode(schemaJson['metadata'] ?? {})),
        templateId: Value(schema.schemaId),
        templateHash: Value(currentHash),
        templateOriginalHash: Value(originalHash),
      ));
    }

    return packageName;
  }

  @override
  Future<void> saveEntity(
    String packageName,
    String entityId,
    Map<String, dynamic> row,
  ) async {
    if (isBuiltinPackageName(packageName)) return;
    final existing = await _findByName(packageName);
    if (existing == null) {
      throw StateError('Package not found: $packageName');
    }
    final packageId = existing.id;
    await _db.transaction(() async {
      await _db.packagesDao
          .upsertEntity(_packageEntityCompanion(packageId, entityId, row));
      await _touchPackage(packageId, packageName);
    });
  }

  @override
  Future<void> deleteEntity(String packageName, String entityId) async {
    if (isBuiltinPackageName(packageName)) return;
    final existing = await _findByName(packageName);
    if (existing == null) return;
    final packageId = existing.id;
    await _db.transaction(() async {
      await _db.packagesDao.deleteEntity(entityId);
      await _touchPackage(packageId, packageName);
    });
  }

  @override
  Future<void> saveStatePatch(
    String packageName,
    Map<String, dynamic> patch,
  ) async {
    if (isBuiltinPackageName(packageName)) return;
    if (patch.isEmpty) return;
    final existing = await _findByName(packageName);
    if (existing == null) {
      throw StateError('Package not found: $packageName');
    }
    final packageId = existing.id;
    await _db.transaction(() async {
      final pkg = await _db.packagesDao.getById(packageId);
      final merged = <String, dynamic>{};
      if (pkg != null && pkg.stateJson.isNotEmpty && pkg.stateJson != '{}') {
        try {
          final decoded = jsonDecode(pkg.stateJson);
          if (decoded is Map) {
            merged.addAll(Map<String, dynamic>.from(decoded));
          }
        } catch (_) {}
      }
      merged.addAll(patch);
      await _db.packagesDao.upsertPackage(PackagesCompanion(
        id: Value(packageId),
        name: Value(packageName),
        stateJson: Value(jsonEncode(merged)),
        updatedAt: Value(DateTime.now()),
      ));
    });
  }

  Future<void> _touchPackage(String packageId, String packageName) async {
    await _db.packagesDao.upsertPackage(PackagesCompanion(
      id: Value(packageId),
      name: Value(packageName),
      updatedAt: Value(DateTime.now()),
    ));
  }

  /// Matches the importer's "*Subspecies of {Parent}.*" description prefix.
  static final _subspeciesMarker = RegExp(r'^\*Subspecies of (.+?)\.\*');

  PackageEntitiesCompanion _packageEntityCompanion(
    String packageId,
    String entityId,
    Map<String, dynamic> m,
  ) {
    var slug =
        (m['type'] as String? ?? 'npc').toLowerCase().replaceAll(' ', '-');
    final description = m['description'] as String? ?? '';
    final rawAttrs = m['attributes'];
    var attributes =
        rawAttrs is Map ? Map<String, dynamic>.from(rawAttrs) : <String, dynamic>{};
    // Reclassify legacy subspecies: older packs emitted subraces as `species`
    // entities marked only by the "*Subspecies of X.*" prefix. Promote them to
    // the first-class `subspecies` category and synthesize the parent softRef so
    // the package browser & chargen treat them correctly. New packs already ship
    // slug `subspecies` + `parent_species_ref`, so this is a no-op for them.
    if (slug == 'species' &&
        attributes['parent_species_ref'] == null) {
      final match = _subspeciesMarker.firstMatch(description.trimLeft());
      if (match != null) {
        slug = 'subspecies';
        attributes['parent_species_ref'] = {
          'slug': 'species',
          'name': match.group(1)!.trim(),
        };
      }
    }
    return PackageEntitiesCompanion.insert(
      id: entityId,
      packageId: packageId,
      categorySlug: slug,
      name: m['name'] as String? ?? 'Unknown',
      source: Value(m['source'] as String? ?? ''),
      description: Value(description),
      imagePath: Value(m['image_path'] as String? ?? ''),
      imagesJson: Value(jsonEncode(m['images'] ?? [])),
      tagsJson: Value(jsonEncode(m['tags'] ?? [])),
      dmNotes: Value(m['dm_notes'] as String? ?? ''),
      pdfsJson: Value(jsonEncode(m['pdfs'] ?? [])),
      locationId: Value(m['location_id'] as String?),
      fieldsJson: Value(jsonEncode(attributes)),
    );
  }

  @override
  Future<String> copy({
    required String sourceName,
    required String destinationName,
  }) async {
    if (isBuiltinPackageName(destinationName)) {
      throw StateError('Cannot overwrite the built-in package');
    }
    if ((await sharedToMePackageNames(_db)).contains(sourceName)) {
      throw StateError('A package shared with you cannot be copied');
    }
    final existing = await _findByName(destinationName);
    if (existing != null) {
      throw StateError('Package already exists: $destinationName');
    }
    final src = await _findByName(sourceName);
    if (src == null) {
      throw StateError('Source package not found: $sourceName');
    }

    final srcData = await _loadFromDb(src.id);
    final newId = _uuid.v4();

    srcData['package_id'] = newId;
    srcData['package_name'] = destinationName;
    srcData.remove('marketplace_listing_id');
    srcData.remove('marketplace_version');

    // Remap entity IDs to fresh UUIDs so insertOnConflictUpdate in
    // _saveToDb doesn't steal rows from the source package (primary key
    // is just {id}, so duplicate IDs would update the source's packageId).
    final entities = srcData['entities'] as Map<String, dynamic>? ?? {};
    if (entities.isNotEmpty) {
      final oldToNewId = <String, String>{
        for (final oldId in entities.keys) oldId: _uuid.v4(),
      };
      final remapped = <String, dynamic>{};
      for (final entry in entities.entries) {
        final newEntityId = oldToNewId[entry.key]!;
        final data = Map<String, dynamic>.from(entry.value as Map);
        // Rewrite hard refs in attributes that point to other entities
        // within this package (resolved UUIDs from pack build).
        _remapRefs(data, oldToNewId);
        remapped[newEntityId] = data;
      }
      srcData['entities'] = remapped;
    }

    await _db.packagesDao.upsertPackage(PackagesCompanion.insert(
      id: newId,
      name: destinationName,
    ));
    await _saveToDb(newId, destinationName, srcData);
    return destinationName;
  }

  // --- Internal helpers ---

  /// [data]'daki kartlardan başka bir pakette duran id'lere yenisini verir
  /// ve paket içindeki her ref'i (bahsetmeler dahil) yenisine çevirir —
  /// [data] yerinde değişir. Çakışma yoksa dokunmaz.
  Future<void> _claimEntityIds(
    String packageId,
    Map<String, dynamic> data,
  ) async {
    final entities = data['entities'];
    if (entities is! Map || entities.isEmpty) return;
    final taken = await _db.packagesDao.entityIdsOwnedElsewhere(
      packageId,
      entities.keys.cast<String>(),
    );
    if (taken.isEmpty) return;
    final ids = {for (final id in taken) id: _uuid.v4()};
    final remapped = remapIdsJson(data, ids) as Map<String, dynamic>;
    data
      ..clear()
      ..addAll(remapped);
  }

  /// Walk an entity's attribute map and rewrite any UUID string value that
  /// matches a key in [oldToNewId] to the corresponding new ID. This keeps
  /// hard refs (`*_ref` → resolved UUID) pointing at the correct entity
  /// after copy remaps the entity primary keys.
  static void _remapRefs(
      Map<String, dynamic> attrs, Map<String, String> oldToNewId) {
    for (final key in attrs.keys.toList()) {
      final v = attrs[key];
      if (v is String && oldToNewId.containsKey(v)) {
        attrs[key] = oldToNewId[v];
      } else if (v is Map<String, dynamic>) {
        _remapMapRefs(v, oldToNewId);
      } else if (v is List) {
        _remapListRefs(v, oldToNewId);
      }
    }
  }

  static void _remapMapRefs(
      Map<String, dynamic> m, Map<String, String> oldToNewId) {
    for (final key in m.keys.toList()) {
      final v = m[key];
      if (v is String && oldToNewId.containsKey(v)) {
        m[key] = oldToNewId[v];
      } else if (v is Map<String, dynamic>) {
        _remapMapRefs(v, oldToNewId);
      } else if (v is List) {
        _remapListRefs(v, oldToNewId);
      }
    }
  }

  static void _remapListRefs(
      List<dynamic> list, Map<String, String> oldToNewId) {
    for (var i = 0; i < list.length; i++) {
      final v = list[i];
      if (v is String && oldToNewId.containsKey(v)) {
        list[i] = oldToNewId[v];
      } else if (v is Map<String, dynamic>) {
        _remapMapRefs(v, oldToNewId);
      } else if (v is List) {
        _remapListRefs(v, oldToNewId);
      }
    }
  }

  // SS-1/DB-3: use the indexed name lookup instead of getAll() + linear scan
  // (which materialised every package's full stateJson blob on each call).
  Future<Package?> _findByName(String name) =>
      _db.packagesDao.getByName(name);

  Future<Map<String, dynamic>> _loadFromDb(String packageId) async {
    final pkg = await _db.packagesDao.getById(packageId);
    if (pkg == null) throw StateError('Package not found: $packageId');

    final schemas = await _db.packagesDao.getSchemas(packageId);
    final schemaRow = schemas.isNotEmpty ? schemas.first : null;

    final entityRows = await _db.packagesDao.getEntities(packageId);
    final entitiesMap = <String, dynamic>{};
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
        'attributes': jsonDecode(e.fieldsJson),
      };
    }

    // Unpack the stateJson sidecar (metadata, marketplace fields, etc.) so
    // callers see the dynamic state they wrote via save().
    final stateBlob = <String, dynamic>{};
    if (pkg.stateJson.isNotEmpty && pkg.stateJson != '{}') {
      try {
        final decoded = jsonDecode(pkg.stateJson);
        if (decoded is Map) {
          stateBlob.addAll(Map<String, dynamic>.from(decoded));
        }
      } catch (_) {}
    }

    // A free template package opens with its own template
    // (docs/free-template/DESIGN.md §15.1). Every other package shares the
    // built-in D&D 5e v2 template (SRD): the stored package_schemas row is
    // ignored on purpose — the template always resolves to the live built-in
    // schema so packages never drift or surface a "No template found" state.
    final free = stateBlob.remove(_freeSchemaKey);
    final Map<String, dynamic> worldSchemaMap;
    final String templateId;
    final String? templateOriginalHash;
    if (free is Map) {
      worldSchemaMap = Map<String, dynamic>.from(free);
      templateId = worldSchemaMap['schemaId'] as String;
      templateOriginalHash = worldSchemaMap['originalHash'] as String?;
    } else {
      final builtin = generateBuiltinDnd5eV2Schema().schema;
      worldSchemaMap = deepCopyJson(builtin.toJson()) as Map<String, dynamic>;
      templateId = builtinDnd5eV2SchemaId;
      templateOriginalHash = builtinDnd5eV2OriginalHash;
    }
    final templateHash = schemaRow?.templateHash;

    return {
      ...stateBlob,
      'package_id': pkg.id,
      'package_name': pkg.name,
      'created_at': pkg.createdAt.toIso8601String(),
      'entities': entitiesMap,
      'world_schema': worldSchemaMap,
      'template_id': templateId,
      'template_hash': ?templateHash,
      'template_original_hash': templateOriginalHash,
    };
  }

  /// stateJson key holding a free template package's whole schema — the
  /// package_schemas columns can't carry `freeRootId` / `presets` (K5: no
  /// Drift bump). Same idea as a world's `_world_schema` in settings_json.
  static const _freeSchemaKey = '_world_schema';

  /// stateJson key: the package was created without the SRD (same name as
  /// a world's opt-out in settings_json).
  static const _srdOptOutKey = '_srdCoreOptOut';

  static Map<String, dynamic>? _decodeState(String json) {
    try {
      final decoded = jsonDecode(json);
      return decoded is Map ? Map<String, dynamic>.from(decoded) : null;
    } catch (_) {
      return null;
    }
  }

  static const _typedTopKeys = <String>{
    'package_id',
    'package_name',
    'created_at',
    'entities',
    'world_schema',
    'template_id',
    'template_hash',
    'template_original_hash',
  };

  Future<void> _saveToDb(
    String packageId,
    String packageName,
    Map<String, dynamic> data,
  ) async {
    final stateBlob = <String, dynamic>{};
    for (final entry in data.entries) {
      if (_typedTopKeys.contains(entry.key)) continue;
      stateBlob[entry.key] = entry.value;
    }
    final schema = data['world_schema'];
    if (schema is Map && schema['freeRootId'] != null) {
      stateBlob[_freeSchemaKey] = schema;
    }
    if (schema == null || !stateBlob.containsKey(_srdOptOutKey)) {
      // Metadata-only save: the free template and the SRD choice ride in
      // stateJson, keep them.
      final row = await _db.packagesDao.getById(packageId);
      final old = row == null ? null : _decodeState(row.stateJson);
      for (final k in [if (schema == null) _freeSchemaKey, _srdOptOutKey]) {
        if (old?[k] != null) stateBlob[k] = old![k];
      }
    }
    final stateJsonStr = jsonEncode(stateBlob);

    await _db.transaction(() async {
      await _db.packagesDao.upsertPackage(PackagesCompanion(
        id: Value(packageId),
        name: Value(packageName),
        stateJson: Value(stateJsonStr),
        updatedAt: Value(DateTime.now()),
      ));

      // Entities — full replace strategy. F5 (row-level personal pkg) routes
      // per-mutation through [saveEntity]; this bulk path stays as the
      // import/restore safety net.
      //
      // Wipe defense (PR-B5): payloads that don't carry the
      // `entities` key are treated as metadata-only saves and the existing
      // entity rows survive. Cloud catchup / personal mirror bootstrap can
      // both call here with an entities-less state_json after granular row
      // migration; the old "always replace" path wiped the user's offline
      // entities. Trash restore + package import still pass `entities` (even
      // empty) and get the original full-replace behavior.
      if (data.containsKey('entities')) {
        await _db.packagesDao.deleteEntitiesByPackage(packageId);
        final entities = data['entities'] as Map<String, dynamic>? ?? {};
        if (entities.isNotEmpty) {
          final companions = entities.entries.map((e) {
            final m = Map<String, dynamic>.from(e.value as Map);
            return _packageEntityCompanion(packageId, e.key, m);
          }).toList();
          await _db.packagesDao.upsertEntities(companions);
        }
      }

      // Schema — also full replace.
      final schemaData = data['world_schema'] as Map<String, dynamic>?;
      if (schemaData != null) {
        await _db.packagesDao.deleteSchemasByPackage(packageId);

        String pickStr(String camel, String snake, [String fallback = '']) =>
            (schemaData[camel] ?? schemaData[snake] ?? fallback) as String;
        dynamic pickAny(String camel, String snake) =>
            schemaData[camel] ?? schemaData[snake];

        final templateId = data['template_id'] as String?;
        final templateHash = data['template_hash'] as String?;
        final templateOriginalHash =
            data['template_original_hash'] as String?;
        await _db.packagesDao.upsertSchema(PackageSchemasCompanion.insert(
          // Free: one row per package — packages made from the same template
          // share its schemaId and would take each other's row (PK is id).
          id: schemaData['freeRootId'] != null
              ? packageId
              : pickStr('schemaId', 'schema_id', _uuid.v4()),
          packageId: packageId,
          name: Value(schemaData['name'] as String? ?? ''),
          version: Value(schemaData['version'] as String? ?? '1.0'),
          description: Value(schemaData['description'] as String? ?? ''),
          categoriesJson:
              Value(jsonEncode(schemaData['categories'] ?? [])),
          encounterConfigJson: Value(jsonEncode(
              pickAny('encounterConfig', 'encounter_config') ?? {})),
          encounterLayoutsJson: Value(jsonEncode(
              pickAny('encounterLayouts', 'encounter_layouts') ?? [])),
          metadataJson: Value(jsonEncode(schemaData['metadata'] ?? {})),
          templateId: Value(templateId),
          templateHash: Value(templateHash),
          templateOriginalHash: Value(templateOriginalHash),
        ));
      }
    });
  }

  Future<void> _purgePackage(String packageId) async {
    await _db.transaction(() async {
      await _db.packagesDao.deleteEntitiesByPackage(packageId);
      await _db.packagesDao.deleteSchemasByPackage(packageId);
      await _db.packagesDao.deletePackage(packageId);
    });
    // Kurulumda inen kart görselleri de gitsin — satirlar dusunce cache'te
    // sahipsiz kaliyorlardi (paket basina ~50 MB). Transaction disinda:
    // dosya IO'su DB kilidini tutmasin, hata silmeyi geri almasin.
    await FirstPartyArtService.sweepUnreferenced(_db);
  }

  /// Package adını değiştir — DB kolonunu güncelle + klasörü yeniden adlandır.
  @override
  Future<void> renamePackage(String oldName, String newName) async {
    if (isBuiltinPackageName(oldName)) {
      throw StateError('Cannot rename the built-in package');
    }
    final existing = await _findByName(oldName);
    if (existing == null) {
      throw StateError('Package not found: $oldName');
    }
    final clash = await _findByName(newName);
    if (clash != null) {
      throw StateError('Package already exists: $newName');
    }
    final now = DateTime.now();
    await _db.packagesDao.upsertPackage(PackagesCompanion(
      id: Value(existing.id),
      name: Value(newName),
      updatedAt: Value(now),
      renamedAt: Value(now),
    ));
    // Paket klasörünü de yeniden adlandır.
    final oldDir = Directory(p.join(AppPaths.packagesDir, oldName));
    final newDir = Directory(p.join(AppPaths.packagesDir, newName));
    if (await oldDir.exists() && !await newDir.exists()) {
      await oldDir.rename(newDir.path);
    }
  }
}
