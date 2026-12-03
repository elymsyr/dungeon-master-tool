// RAPOR-2 #1 — bulut satırının sır listesi (`dm_only_keys`) gönderilen
// dünyanın KENDİ şemasından. Pompa sahte PostgREST'e karşı koşuyor.
//
//   flutter test test/application/providers/cloud_push_pump_world_schema_test.dart --concurrency=1
//
// Hiçbir dünya açık değilken `worldSchemaProvider` v1 varsayılanı ve onda
// DM'e özel alan yok: hub'dan multiplayer açılan ya da `reconcileAll`'ın
// gönderdiği dünyanın NPC'sinin `secrets`'ı "sır değil" diye gidiyordu,
// `get_shared_entities` de onu oyuncuya veriyordu.

import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:dungeon_master_tool/application/providers/cloud_push_provider.dart';
import 'package:dungeon_master_tool/application/providers/connectivity_provider.dart';
import 'package:dungeon_master_tool/application/providers/role_provider.dart';
import 'package:dungeon_master_tool/application/services/cloud_push_service.dart';
import 'package:dungeon_master_tool/application/services/world_media_sync.dart';
import 'package:dungeon_master_tool/data/database/app_database.dart';
import 'package:dungeon_master_tool/data/database/database_provider.dart';
import 'package:dungeon_master_tool/domain/entities/online/world_role.dart';
import 'package:dungeon_master_tool/domain/entities/schema/builtin/builtin_dnd5e_v2_schema.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_postgrest.dart';
import '../../support/test_database.dart';

void main() {
  const uid = '11111111-1111-1111-1111-111111111111';
  final pushedAt = DateTime(2026, 6, 1);
  late AppDatabase db;
  late FakePostgrest cloud;
  late ProviderContainer container;

  setUp(() async {
    db = openTestDatabase();
    await db.customSelect('SELECT 1').get();
    cloud = await FakePostgrest.start(uid: uid);
    // Bulut her upsert'i kabul ediyor; sorulan yalnız giden gövde.
    cloud.routes['/rest/v1/'] = (_) => (201, [
          {'revision': 1},
        ]);
    container = ProviderContainer(overrides: [
      appDatabaseProvider.overrideWithValue(db),
      cloudPushServiceProvider
          .overrideWithValue(CloudPushService(db: db, client: cloud.client)),
      worldMediaSyncProvider.overrideWithValue(null),
      connectivityStreamProvider.overrideWith((ref) => Stream.value(true)),
      worldRoleProvider('w1').overrideWith((ref) async => WorldRole.dm),
    ]);
  });

  tearDown(() async {
    container.dispose();
    await cloud.close();
    await db.close();
  });

  /// Online, ilk yayını geçmişte kalmış dünya; [schema] `world_settings`'te
  /// duran anlık görüntü. İçinde damgadan sonra düzenlenmiş bir NPC.
  Future<void> world(String templateId, Object schema) async {
    await db.worldsDao.upsert(WorldsCompanion.insert(
      id: 'w1',
      worldName: 'Aegis',
      templateId: Value(templateId),
      isOnline: const Value(true),
    ));
    await db.worldsDao.setCloudPushAt('w1', pushedAt);
    await db.worldSettingsDao.upsert(WorldSettingsCompanion.insert(
      worldId: 'w1',
      settingsJson: Value(jsonEncode({'_world_schema': schema})),
      updatedAt: Value(DateTime(2026, 1, 1)),
    ));
    await db.worldEntitiesDao.upsert(WorldEntitiesCompanion.insert(
      id: 'n1',
      worldId: 'w1',
      categorySlug: 'npc',
      name: 'Muhbir',
      fieldsJson: Value(jsonEncode({'secrets': 'kralın casusu'})),
      updatedAt: Value(DateTime(2026, 7, 1)),
    ));
  }

  List<Map<String, dynamic>> sentEntities() => [
        for (final c in cloud.calls)
          if (c.uri.path == '/rest/v1/world_entities')
            for (final r in jsonDecode(c.body) as List)
              Map<String, dynamic>.from(r as Map),
      ];

  test('açık dünya yokken sır listesi dünyanın kendi şemasından', () async {
    await world(builtinDnd5eV2SchemaId,
        generateBuiltinDnd5eV2Schema().schema.toJson());

    final res =
        await container.read(cloudPushPumpProvider).push(worldId: 'w1');

    expect(res.ok, isTrue, reason: '${res.error}');
    final npc = sentEntities().singleWhere((r) => r['id'] == 'n1');
    expect(npc['dm_only_keys'], contains('secrets'));
  });

  test('şema okunamazsa dünya gönderilmez, damga yerinde', () async {
    await world('custom', {'categories': 'bozuk'});

    final res =
        await container.read(cloudPushPumpProvider).push(worldId: 'w1');

    expect(res.error, isNotNull);
    expect(sentEntities(), isEmpty);
    expect((await db.worldsDao.getById('w1'))!.lastCloudPushAt, pushedAt);
  });
}
