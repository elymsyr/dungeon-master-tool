// Kart düzenlemesinin `world_entities.updated_at`'i ilerletip ilerletmediği.
//
// Regresyon: DAO upsert'ü damgalamıyordu; ON CONFLICT satırın eski
// `updated_at`'ini bırakıyordu. Push "damgadan sonra değişen satırları"
// taradığı için var olan kartın düzenlemesi buluta hiç çıkmıyordu — öbür
// cihaza yalnız silmeler (tombstone) ve yeni kartlar gidiyordu.
//
//   cd flutter_app && flutter test test/data/repositories/world_entity_stamp_test.dart

import 'package:drift/drift.dart' show Variable;
import 'package:dungeon_master_tool/data/database/app_database.dart';
import 'package:dungeon_master_tool/data/repositories/world_repository_impl.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/test_database.dart';

void main() {
  late AppDatabase db;
  late WorldRepositoryImpl repo;
  late String worldId;

  setUp(() async {
    db = openTestDatabase();
    repo = WorldRepositoryImpl(db);
    await repo.save('Barovia', {'entities': <String, dynamic>{}});
    worldId = (await db.worldsDao.getByName('Barovia'))!.id;
    await repo.saveEntity(worldId, 'e1', {'name': 'Eski', 'type': 'npc'});
  });

  tearDown(() => db.close());

  Future<DateTime> stamp() async =>
      (await db.worldEntitiesDao.getById('e1'))!.updatedAt;

  test('düzenleme damgayı ilerletir', () async {
    final before = await stamp();
    await Future<void>.delayed(const Duration(milliseconds: 1100));
    await repo.saveEntity(worldId, 'e1', {'name': 'Yeni', 'type': 'npc'});
    expect((await db.worldEntitiesDao.getById('e1'))!.name, 'Yeni');
    expect((await stamp()).isAfter(before), isTrue);
  });

  // RAPOR-2 #5: tam kayıt (şablon istemi, `.dmtz` birleştirmesi, katalog
  // yeniden kurulumu) değişmeyen kartı, oturumu ve haritayı "şimdi" ile
  // damgalamaz ve tombstone bırakmaz; öbür cihazın daha yeni düzenlemesi LWW'de
  // ezilmesin. Yalnız fark yazılır.
  test('tam kayıt yalnız değişen satırları yazar', () async {
    final first = await repo.load(worldId);
    await repo.save(worldId, {
      ...first,
      'entities': {
        ...first['entities'] as Map<String, dynamic>,
        'e2': {'name': 'Sabit', 'type': 'npc'},
        'e3': {'name': 'Gidecek', 'type': 'npc'},
      },
      'sessions': [
        {'id': 's1', 'name': 'Bir'},
      ],
      'map_data': {'pins': <Object>[]},
    });
    const old = 1767225600; // 2026-01-01 UTC, saniye
    for (final t in ['world_entities', 'world_sessions', 'world_map_data']) {
      await db.customStatement('UPDATE $t SET updated_at = ?', [old]);
    }
    await db.customStatement('DELETE FROM sync_tombstones');

    final data = await repo.load(worldId);
    data['template_dismissed_hash'] = 'h1';
    (data['entities'] as Map)['e1'] = {'name': 'Yeni', 'type': 'npc'};
    (data['entities'] as Map).remove('e3');
    await repo.save(worldId, data);

    Future<int> secs(String table, String key, String id) async =>
        (await db.customSelect('SELECT updated_at FROM $table WHERE $key = ?',
                    variables: [Variable<String>(id)])
                .getSingle())
            .data['updated_at'] as int;
    expect(await secs('world_entities', 'id', 'e2'), old);
    expect(await secs('world_sessions', 'id', 's1'), old);
    expect(await secs('world_map_data', 'world_id', worldId), old);
    expect(await secs('world_entities', 'id', 'e1'), greaterThan(old));
    expect(await db.worldEntitiesDao.getById('e3'), isNull);
    final stones = await db
        .customSelect('SELECT row_id FROM sync_tombstones')
        .get();
    expect([for (final r in stones) r.data['row_id']], ['e3']);
  });

  test('aynı içerik damgaya dokunmaz', () async {
    final before = await stamp();
    await Future<void>.delayed(const Duration(milliseconds: 1100));
    await repo.saveEntity(worldId, 'e1', {'name': 'Eski', 'type': 'npc'});
    expect(await stamp(), before);
  });
}
