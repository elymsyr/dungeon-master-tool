import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart' show Value;
import 'package:dungeon_master_tool/application/services/cloud_pull_service.dart';
import 'package:dungeon_master_tool/application/services/content_store.dart';
import 'package:dungeon_master_tool/application/services/joined_world.dart';
import 'package:dungeon_master_tool/application/services/media_seal.dart';
import 'package:dungeon_master_tool/application/services/seal_joined_content.dart';
import 'package:dungeon_master_tool/data/database/app_database.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';


import '../../support/test_database.dart';

const _secret = 'Gizli ejderha inini bekliyor';

void main() {
  late AppDatabase db;
  late Directory dir;
  late ContentStore store;
  final picture = Uint8List.fromList(List.generate(512, (i) => i % 251));
  final sha = sha256.convert(picture).toString();

  setUp(() async {
    db = openTestDatabase();
    dir = await Directory.systemTemp.createTemp('seal_joined');
    store = ContentStore(dir);
    MediaSeal.testInstance = MediaSeal(Uint8List(32)..fillRange(0, 32, 7));
    for (final w in ['joined', 'mine']) {
      await db.customStatement(
          'INSERT INTO worlds (id, world_name) VALUES (?, ?)', [w, w]);
    }
  });
  tearDown(() async {
    MediaSeal.testInstance = null;
    await db.close();
    await dir.delete(recursive: true);
  });

  WorldEntitiesCompanion card(String id, String world) =>
      WorldEntitiesCompanion.insert(
        id: id,
        worldId: world,
        categorySlug: 'npc',
        name: 'Vermithrax',
        description: const Value(_secret),
        fieldsJson: Value('{"portrait":"dmt-content://$sha.png"}'),
      );

  Future<String> raw(String id) async => (await db
          .customSelect(
              'SELECT name || description || fields_json AS t '
              "FROM world_entities WHERE id = '$id'")
          .getSingle())
      .read<String>('t');

  test('cards of a joined world are sealed on write and read back', () async {
    await markJoinedWorld(db, 'joined', 'me');
    await db.worldEntitiesDao.upsert(card('a', 'joined'));
    await db.worldEntitiesDao.upsertAll([card('b', 'joined'), card('c', 'mine')]);

    for (final id in ['a', 'b']) {
      expect(await raw(id), isNot(contains(_secret)));
      expect(await raw(id), isNot(contains('Vermithrax')));
      final row = await db.worldEntitiesDao.getById(id);
      expect(row!.description, _secret);
      expect(row.name, 'Vermithrax');
    }
    expect(await raw('c'), contains(_secret));
  });

  test('already downloaded content is sealed in place, nothing is lost',
      () async {
    // Güncellemeden önceki durum: işaret yokken yazılmış düz satırlar.
    await db.worldEntitiesDao.upsertAll([card('a', 'joined'), card('c', 'mine')]);
    await store.write(
        sha,
        picture,
        ContentMetadata(
            sha: sha,
            sizeBytes: picture.length,
            createdAt: DateTime(2026),
            lastAccessAt: DateTime(2026)));
    await markJoinedWorld(db, 'joined', 'me');
    final before = await db.worldEntitiesDao.getById('a');
    await db.customStatement("DELETE FROM world_entities WHERE id = 'c'");

    await sealJoinedContent(db, store);
    await sealJoinedContent(db, store);

    expect(await raw('a'), isNot(contains(_secret)));
    final after = await db.worldEntitiesDao.getById('a');
    expect(after, before);
    final file = store.binFor(sha);
    expect(await MediaSeal.isSealed(file), isTrue);
    expect(await MediaSeal.readBytes(file), picture);
  });

  test('a picture my own card also uses stays readable on disk', () async {
    await db.worldEntitiesDao.upsertAll([card('a', 'joined'), card('c', 'mine')]);
    await store.write(
        sha,
        picture,
        ContentMetadata(
            sha: sha,
            sizeBytes: picture.length,
            createdAt: DateTime(2026),
            lastAccessAt: DateTime(2026)));
    await markJoinedWorld(db, 'joined', 'me');
    await sealJoinedContent(db, store);
    expect(await store.binFor(sha).readAsBytes(), picture);
    expect(await raw('c'), contains(_secret));
  });

  test('rows sealed with a lost key are dropped so they download again',
      () async {
    await markJoinedWorld(db, 'joined', 'me');
    await db.worldEntitiesDao.upsert(card('a', 'joined'));
    MediaSeal.testInstance = MediaSeal(Uint8List(32)..fillRange(0, 32, 9));
    await sealJoinedContent(db, store);
    expect(await db.worldEntitiesDao.getById('a'), isNull);
  });

  test('with a stand-in key nothing is dropped', () async {
    await markJoinedWorld(db, 'joined', 'me');
    await db.worldEntitiesDao.upsert(card('a', 'joined'));
    MediaSeal.testInstance =
        MediaSeal(Uint8List(32)..fillRange(0, 32, 9), durable: false);
    await sealJoinedContent(db, store);
    expect(await db.worldEntitiesDao.getById('a'), isNotNull);
  });

  test('a package shared to me is sealed, my own is not', () async {
    await markJoinedWorld(db, 'joined', 'me');
    await db.worldPackagesDao.upsert(WorldPackagesCompanion.insert(
      packageId: 'cloud',
      worldId: 'joined',
      packageName: const Value('DM Pack'),
      stateJson: const Value('{"note":"$_secret"}'),
    ));
    for (final p in [('p1', 'DM Pack'), ('p2', 'My Pack')]) {
      await db.packagesDao
          .upsertPackage(PackagesCompanion.insert(id: p.$1, name: p.$2));
      await db.packagesDao.upsertEntities([
        PackageEntitiesCompanion.insert(
            id: '${p.$1}-e',
            packageId: p.$1,
            categorySlug: 'npc',
            name: 'Vermithrax',
            description: const Value(_secret)),
      ]);
    }
    Future<String> column(String sql) async =>
        (await db.customSelect(sql).getSingle()).read<String>('t');
    expect(await column('SELECT state_json AS t FROM world_packages'),
        isNot(contains(_secret)));
    expect(
        await column(
            "SELECT description AS t FROM package_entities WHERE id = 'p1-e'"),
        isNot(contains(_secret)));
    expect(
        await column(
            "SELECT description AS t FROM package_entities WHERE id = 'p2-e'"),
        _secret);
    expect((await db.packagesDao.getEntities('p1')).single.description, _secret);
    expect((await db.worldPackagesDao.getByPackage('cloud'))!.stateJson,
        contains(_secret));
  });

  test('a card downloaded from the cloud is sealed too', () async {
    // Gerçek uygulamada yakalandı: indirme DAO'dan değil ham SQL'den yazıyor.
    await markJoinedWorld(db, 'joined', 'me');
    final pull = CloudPullService(
        db: db, client: SupabaseClient('http://127.0.0.1:1', 'a'));
    final written = await pull.applySharedEntities([
      {
        'id': 'a',
        'world_id': 'joined',
        'category_slug': 'npc',
        'name': 'Vermithrax',
        'description': _secret,
        'linked': false,
        'updated_at': '2026-01-01T00:00:00Z',
      }
    ]);
    expect(written.single['description'], _secret);
    expect(await raw('a'), isNot(contains(_secret)));
    expect((await db.worldEntitiesDao.getById('a'))!.description, _secret);
  });
}
