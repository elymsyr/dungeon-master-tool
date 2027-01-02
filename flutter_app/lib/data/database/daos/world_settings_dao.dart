import 'package:drift/drift.dart';

import '../app_database.dart';
import '../tables/world_settings_table.dart';

part 'world_settings_dao.g.dart';

@DriftAccessor(tables: [WorldSettings])
class WorldSettingsDao extends DatabaseAccessor<AppDatabase>
    with _$WorldSettingsDaoMixin {
  WorldSettingsDao(super.db);

  Future<WorldSetting?> get(String worldId) =>
      (select(worldSettings)..where((t) => t.worldId.equals(worldId)))
          .getSingleOrNull();

  /// `settings_json` holds the whole world but its cards, the schema first of
  /// all: close to a megabyte. Reading or changing one key therefore goes
  /// through SQLite, which runs on its own isolate, and not through a
  /// `jsonDecode` of the row: on a phone that stopped the app for a tenth of a
  /// second after every hit point, every turn and every nudge of a map.
  static String _path(String key) => '\$."$key"';

  /// The JSON text of one key, now and after every change to it; null when
  /// the key or the row is missing.
  Stream<String?> watchKey(String worldId, String key) => customSelect(
        'SELECT CASE WHEN json_valid(settings_json) '
        'THEN settings_json -> ?2 END AS v '
        'FROM world_settings WHERE world_id = ?1',
        variables: [Variable(worldId), Variable(_path(key))],
        readsFrom: {worldSettings},
      )
          .watchSingleOrNull()
          .map((row) => row?.readNullable<String>('v'))
          .distinct();

  /// The JSON text of each of [keys], null for a missing one. Null when there
  /// is no row, or none that SQLite can read.
  Future<List<String?>?> readKeys(String worldId, List<String> keys) async {
    final row = await customSelect(
      'SELECT ${[
        for (var i = 0; i < keys.length; i++)
          'settings_json -> ?${i + 2} AS v$i',
      ].join(', ')} '
      'FROM world_settings WHERE world_id = ?1 AND json_valid(settings_json)',
      variables: [
        Variable(worldId),
        for (final k in keys) Variable(_path(k)),
      ],
      readsFrom: {worldSettings},
    ).getSingleOrNull();
    if (row == null) return null;
    return [
      for (var i = 0; i < keys.length; i++) row.readNullable<String>('v$i'),
    ];
  }

  /// Each world's template: its schema's name, and whether that is a free one.
  Future<Map<String, ({String name, bool isFree})>> templates() async {
    final rows = await customSelect(
      "SELECT world_id, settings_json ->> '\$._world_schema.name' AS name, "
      "settings_json -> '\$._world_schema.freeRootId' AS root "
      'FROM world_settings WHERE json_valid(settings_json)',
      readsFrom: {worldSettings},
    ).get();
    return {
      for (final r in rows)
        r.read<String>('world_id'): (
          name: r.readNullable<String>('name') ?? '',
          isFree: (r.readNullable<String>('root') ?? 'null') != 'null',
        ),
    };
  }

  /// Sets keys of an existing row; [values] are JSON text.
  Future<void> writeKeys(
    String worldId,
    Map<String, String> values, {
    DateTime? updatedAt,
  }) {
    final args = [
      for (final e in values.entries) ...[
        Variable(_path(e.key)),
        Variable(e.value),
      ],
    ];
    final n = args.length;
    return customUpdate(
      'UPDATE world_settings SET settings_json = json_set(settings_json, ${[
        for (var i = 1; i <= n; i += 2) '?$i, json(?${i + 1})',
      ].join(', ')})'
      '${updatedAt == null ? '' : ', updated_at = ?${n + 2}'} '
      'WHERE world_id = ?${n + 1}',
      variables: [
        ...args,
        Variable(worldId),
        if (updatedAt != null) Variable(updatedAt),
      ],
      updates: {worldSettings},
      updateKind: UpdateKind.update,
    );
  }

  Future<void> upsert(WorldSettingsCompanion row) =>
      into(worldSettings).insertOnConflictUpdate(row);

  Future<int> deleteByWorld(String worldId) =>
      (delete(worldSettings)..where((t) => t.worldId.equals(worldId))).go();
}
