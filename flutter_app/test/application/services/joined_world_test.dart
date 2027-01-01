import 'dart:io';

import 'package:dungeon_master_tool/application/services/joined_world.dart';
import 'package:dungeon_master_tool/core/config/app_paths.dart';
import 'package:dungeon_master_tool/data/database/app_database.dart';
import 'package:dungeon_master_tool/data/repositories/package_repository_impl.dart';
import 'package:dungeon_master_tool/data/repositories/world_repository_impl.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';

import '../../support/test_database.dart';

/// Oyuncu olarak katılınan dünya ve oradan gelen paketler dışarı verilmez.
void main() {
  late AppDatabase db;
  late Directory tmp;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('joined_world');
    AppPaths.dataRoot = tmp.path;
    await AppPaths.setUser(null);
    db = openTestDatabase();
    for (final id in ['mine', 'joined']) {
      await WorldRepositoryImpl(db).save(id, {'world_name': id});
    }
    await markJoinedWorld(db, 'joined', 'me');
    await markJoinedWorld(db, 'joined', 'me'); // ikinci kez sorun değil
    await db.worldPackagesDao.upsert(WorldPackagesCompanion.insert(
        packageId: 'p1', worldId: 'joined', packageName: const Value('DM pack')));
    await db.worldPackagesDao.upsert(WorldPackagesCompanion.insert(
        packageId: 'p2', worldId: 'mine', packageName: const Value('My pack')));
  });

  tearDown(() async {
    await db.close();
    await tmp.delete(recursive: true);
  });

  test('only a joined world and its packages are off limits', () async {
    expect(await isNotMineToShare(db, 'world', 'joined'), isTrue);
    expect(await isNotMineToShare(db, 'world', 'mine'), isFalse);
    expect(await isNotMineToShare(db, 'package', 'DM pack'), isTrue);
    expect(await isNotMineToShare(db, 'package', 'My pack'), isFalse);
    expect(await isNotMineToShare(db, 'character', 'joined'), isFalse);
  });

  test('neither can be copied', () async {
    expect(
        WorldRepositoryImpl(db)
            .copy(sourceId: 'joined', destinationName: 'stolen'),
        throwsStateError);
    expect(
        PackageRepositoryImpl(db)
            .copy(sourceName: 'DM pack', destinationName: 'stolen'),
        throwsStateError);
  });
}
