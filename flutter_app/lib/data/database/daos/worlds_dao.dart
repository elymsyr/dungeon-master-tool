import 'package:drift/drift.dart';

import '../app_database.dart';
import '../tables/worlds_table.dart';

part 'worlds_dao.g.dart';

@DriftAccessor(tables: [Worlds])
class WorldsDao extends DatabaseAccessor<AppDatabase> with _$WorldsDaoMixin {
  WorldsDao(super.db);

  Future<List<World>> getAll() => select(worlds).get();

  Stream<List<World>> watchAll() =>
      (select(worlds)..orderBy([(t) => OrderingTerm.desc(t.updatedAt)]))
          .watch()
          .distinct();

  Future<World?> getById(String id) =>
      (select(worlds)..where((t) => t.id.equals(id))).getSingleOrNull();

  /// İlk eşleşen world. `idx_worlds_name` üzerinden; `limit(1)` sayesinde
  /// aynı isimli birden çok satır olsa bile yalnız biri materialize edilir.
  Future<World?> getByName(String name) =>
      (select(worlds)
            ..where((t) => t.worldName.equals(name))
            ..limit(1))
          .getSingleOrNull();

  Stream<World?> watchById(String id) =>
      (select(worlds)..where((t) => t.id.equals(id)))
          .watchSingleOrNull()
          .distinct();

  Future<void> upsert(WorldsCompanion row) =>
      into(worlds).insertOnConflictUpdate(row);

  Future<void> upsertAll(List<WorldsCompanion> rows) async {
    await batch((b) {
      b.insertAllOnConflictUpdate(worlds, rows);
    });
  }

  Future<int> deleteById(String id) =>
      (delete(worlds)..where((t) => t.id.equals(id))).go();

  Future<void> updateCloudPush(
    String id, {
    required DateTime pushedAt,
    required String pushedHash,
  }) async {
    await (update(worlds)..where((t) => t.id.equals(id))).write(
      WorldsCompanion(
        lastCloudPushAt: Value(pushedAt),
        lastPushedHash: Value(pushedHash),
      ),
    );
  }

  /// Faz 4 push damgası — "bu ana kadarki her satır bulutta". Bir sonraki
  /// tur yalnızca bundan sonra düzenlenmiş satırları tarar.
  Future<void> setCloudPushAt(String id, DateTime pushedAt) async {
    await (update(worlds)..where((t) => t.id.equals(id)))
        .write(WorldsCompanion(lastCloudPushAt: Value(pushedAt)));
  }

  /// Bir sonraki push her satırı tarasın. Damgası watermark'tan eski içerik
  /// (`.dmtz` birleştirmesi) yoksa hiç gönderilmezdi; bulutta LWW eskiyi
  /// zaten atıyor.
  Future<void> clearCloudPushAt(String id) async {
    await (update(worlds)..where((t) => t.id.equals(id)))
        .write(const WorldsCompanion(lastCloudPushAt: Value(null)));
  }

  /// Faz 4 — dünyanın bulut aynası açık/kapalı. Push kararı çevrimdışıyken de
  /// verilebilsin diye yerelde duruyor.
  Future<void> setOnline(String id, bool online) async {
    await (update(worlds)..where((t) => t.id.equals(id))).write(
      WorldsCompanion(
        isOnline: Value(online),
        // Kapatılan dünya yeniden açıldığında her şey bir kez daha gitsin:
        // kapalıyken yapılan düzenlemeler damgadan eski kalırdı.
        lastCloudPushAt: online ? const Value.absent() : const Value(null),
      ),
    );
  }

  /// `.dmtz` import: uygulanan item'ın zaman damgasını kaynağınkine sabitler.
  /// Repository `save()` her yazımda `DateTime.now()` basar; restamp olmazsa
  /// çekilen içerik anında "biz daha yeniyiz" görünüp geri push edilirdi.
  Future<void> setUpdatedAt(String id, DateTime updatedAt) async {
    await (update(worlds)..where((t) => t.id.equals(id)))
        .write(WorldsCompanion(updatedAt: Value(updatedAt)));
  }

  // ── Oyuncu kabukları (`player_world_shells`, RAPOR-4 #1) ───────────────

  Future<bool> isPlayerShell(String worldId) async =>
      await customSelect(
        'SELECT 1 FROM player_world_shells WHERE world_id = ?',
        variables: [Variable<String>(worldId)],
      ).getSingleOrNull() !=
      null;

  Future<void> markPlayerShell(String worldId) => customStatement(
        'INSERT OR IGNORE INTO player_world_shells (world_id) VALUES (?)',
        [worldId],
      );

  Future<bool> playerShellsBackfilled() async =>
      await customSelect(
        "SELECT 1 FROM migration_progress "
        "WHERE migration_name = 'player_world_shells' AND completed = 1",
      ).getSingleOrNull() !=
      null;

  /// İşaretten önce kurulmuş kabuklar için, bir kez: [playerWorldIds]
  /// (sunucudaki oyuncu üyeliklerim) arasında olup yerelde bulunan dünyalar
  /// kabuktur — eski istemci de onlara öyle davranıyordu.
  Future<void> backfillPlayerShells(Iterable<String> playerWorldIds) =>
      transaction(() async {
        if (await playerShellsBackfilled()) return;
        for (final id in playerWorldIds) {
          await customStatement(
            'INSERT OR IGNORE INTO player_world_shells (world_id) '
            'SELECT id FROM worlds WHERE id = ?',
            [id],
          );
        }
        await customStatement(
          'INSERT OR REPLACE INTO migration_progress '
          '(migration_name, world_id, completed, updated_at) '
          "VALUES ('player_world_shells', '', 1, ?)",
          [DateTime.now().millisecondsSinceEpoch],
        );
      });
}
