// RAPOR-4 #1: oyuncu üyeliği yalnız bu cihazda olmayan ya da oyuncu kabuğu
// olarak kurulmuş dünyaya uygulanır.
import 'package:drift/drift.dart' show Value;
import 'package:dungeon_master_tool/application/providers/role_provider.dart';
import 'package:dungeon_master_tool/data/database/app_database.dart';
import 'package:dungeon_master_tool/domain/entities/online/world_role.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/test_database.dart';

void main() {
  late AppDatabase db;
  var fetches = 0;

  setUp(() {
    db = openTestDatabase();
    fetches = 0;
  });
  tearDown(() => db.close());

  Future<void> addWorld(String id) => db.worldsDao.upsert(
      WorldsCompanion.insert(id: id, worldName: id, templateId: const Value(null)));

  Future<bool> applies(String id, List<String> serverPlayerWorlds) =>
      playerMembershipApplies(db.worldsDao, id, () async {
        fetches++;
        return serverPlayerWorlds;
      });

  test('bu cihazda olmayan dünyaya uygulanır, sunucuya sorulmaz', () async {
    expect(await applies('w-cloud', const []), isTrue);
    expect(fetches, 0);
  });

  test('işaretli kabuğa uygulanır', () async {
    await addWorld('w-shell');
    await db.worldsDao.markPlayerShell('w-shell');
    expect(await applies('w-shell', const []), isTrue);
    expect(fetches, 0);
  });

  test('ilk kontrol eski kabukları bir kez işaretler', () async {
    await addWorld('w-old-shell');
    await addWorld('w-mine');
    expect(await applies('w-old-shell', const ['w-old-shell']), isTrue);
    expect(await db.worldsDao.isPlayerShell('w-old-shell'), isTrue);
    expect(await db.worldsDao.isPlayerShell('w-mine'), isFalse);
    expect(fetches, 1);
  });

  test('sonradan gelen üyelik kendi yerel dünyama uygulanmaz', () async {
    await addWorld('w-mine');
    await db.worldsDao.backfillPlayerShells(const []);
    // Biri bulutta w-mine id'siyle dünya açıp beni oyuncu yaptı.
    expect(await applies('w-mine', const ['w-mine']), isFalse);
    expect(fetches, 0);
    expect(await db.worldsDao.isPlayerShell('w-mine'), isFalse);
  });

  test('işaretleme bir kez çalışır', () async {
    await addWorld('w-mine');
    expect(await applies('w-mine', const []), isFalse);
    expect(await applies('w-mine', const ['w-mine']), isFalse);
    expect(fetches, 1);
    expect(await db.worldsDao.playerShellsBackfilled(), isTrue);
  });

  test('kapıdan geçmeyen oyuncu rolü none, DM rolü dokunulmaz', () async {
    await addWorld('w-mine');
    await db.worldsDao.backfillPlayerShells(const []);
    expect(await gatePlayerRole(db.worldsDao, 'w-mine', 'u', WorldRole.player),
        WorldRole.none);
    expect(await gatePlayerRole(db.worldsDao, 'w-mine', 'u', WorldRole.dm),
        WorldRole.dm);
    await db.worldsDao.markPlayerShell('w-mine');
    expect(await gatePlayerRole(db.worldsDao, 'w-mine', 'u', WorldRole.player),
        WorldRole.player);
  });
}
