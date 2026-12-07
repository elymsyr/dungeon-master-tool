// Kurulu paket silmesinin tombstone'u dünyaya göre ayrı tutulmalı.
//
// Regresyon (RAPOR-2 #7): `sync_tombstones`'un anahtarı `(table_name,
// row_id)`; row_id yalnız paket id'si olunca aynı paketin (ör. SRD) iki
// dünyadan kaldırılışında ikinci kayıt birinciyi eziyordu. Bir dünyanın bulut
// satırı kalıyor, paket öbür cihazda geri geliyordu.
//
//   cd flutter_app && flutter test test/data/database/installed_packages_tombstone_test.dart

import 'package:dungeon_master_tool/data/database/app_database.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/test_database.dart';

void main() {
  test('aynı paket iki dünyadan kaldırılınca iki tombstone kalır', () async {
    final db = openTestDatabase();
    addTearDown(db.close);
    for (final w in ['w1', 'w2']) {
      await db.installedPackagesDao.upsert(
          InstalledPackagesCompanion.insert(worldId: w, packageId: 'srd'));
    }

    await db.installedPackagesDao.deleteOne('w1', 'srd');
    await db.installedPackagesDao.deleteByWorld('w2');

    final rows = await db
        .customSelect('SELECT world_id, row_id FROM sync_tombstones '
            'ORDER BY world_id')
        .get();
    expect([for (final r in rows) '${r.data['world_id']} ${r.data['row_id']}'],
        ['w1 w1/srd', 'w2 w2/srd']);
  });
}
