// `saveSettingsPatch`'in `worlds.updated_at`'e dokunup dokunmadığı.
//
// Regresyon: viewport pan/zoom yazımları (`saveSettingsPatchLocalOnly`) aynı
// repository metodunu çağırdığı için dünyayı "değişti" gösteriyordu.
// Birleştirmede (o zaman LAN eşlemesi, şimdi `.dmtz`) bu, mindmap'te sadece kaydırma yapan cihazı LWW kazananı yapıp
// karşı taraftaki gerçek düzenlemeleri eziyordu.
//
//   cd flutter_app && flutter test test/data/repositories/world_settings_touch_test.dart

import 'package:dungeon_master_tool/data/database/app_database.dart';
import 'package:dungeon_master_tool/data/repositories/world_repository_impl.dart';
import 'package:dungeon_master_tool/domain/value_objects/world_section_stamps.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/test_database.dart';

void main() {
  late AppDatabase db;
  late WorldRepositoryImpl repo;

  setUp(() async {
    db = openTestDatabase();
    repo = WorldRepositoryImpl(db);
    await repo.save('Barovia', {'entities': <String, dynamic>{}});
  });

  tearDown(() => db.close());

  Future<DateTime> worldUpdatedAt() async =>
      (await db.worldsDao.getByName('Barovia'))!.updatedAt;

  test('normal patch dünyayı damgalar', () async {
    final before = await worldUpdatedAt();
    await Future<void>.delayed(const Duration(milliseconds: 1100));
    await repo.saveSettingsPatch('Barovia', {'mind_maps': 1});
    expect((await worldUpdatedAt()).isAfter(before), isTrue);
  });

  test('touchWorld: false dünyayı damgalamaz', () async {
    final before = await worldUpdatedAt();
    await Future<void>.delayed(const Duration(milliseconds: 1100));
    await repo.saveSettingsPatch(
      'Barovia',
      {'mind_map_views': 1},
      touchWorld: false,
    );
    expect(await worldUpdatedAt(), before);
    // Veri yine de yazılmış olmalı — yalnız damga atlanıyor.
    expect((await repo.load('Barovia'))['mind_map_views'], 1);
  });

  test('normal patch bölüm damgası bırakır, local-only bırakmaz', () async {
    await repo.saveSettingsPatch('Barovia', {'combat_state': 1});
    await repo.saveSettingsPatch(
      'Barovia',
      {'mind_map_views': 2},
      touchWorld: false,
    );
    final stamps = readSectionStamps(await repo.load('Barovia'));
    expect(stamps.keys, ['combat_state']);
  });

  // Echo guard'ın buluttaki karşılığı buna bağlı: `WorldMapScreen.deactivate`
  // harita sekmesinden her çıkışta `map_data`'yı koşulsuz yazıyor. İçerik
  // aynıyken bile `stampSections` `_section_updated_at`'i `now()` yaptığı
  // için `settings_json` her seferinde bayt bayt farklı çıkıyor, bulut
  // UPDATE'i `IS DISTINCT FROM` oluyor ve `world_revisions` boşuna artıyor.
  test('aynı içerikli patch hiçbir şeyi kirletmez', () async {
    await repo.saveSettingsPatch('Barovia', {
      'map_data': {'eras': [], 'scale': 1.0},
    });
    final before = await worldUpdatedAt();
    final json0 = (await db.worldSettingsDao.get('Barovia'))!.settingsJson;

    await Future<void>.delayed(const Duration(milliseconds: 1100));
    await repo.saveSettingsPatch('Barovia', {
      'map_data': {'eras': [], 'scale': 1.0},
    });

    expect(await worldUpdatedAt(), before, reason: 'dünya damgası oynamamalı');
    expect((await db.worldSettingsDao.get('Barovia'))!.settingsJson, json0,
        reason: 'settings_json bayt bayt aynı kalmalı');
  });

  test('gerçek değişiklik hâlâ yazılıyor', () async {
    await repo.saveSettingsPatch('Barovia', {'map_data': {'scale': 1.0}});
    await repo.saveSettingsPatch('Barovia', {'map_data': {'scale': 2.0}});
    expect(
      ((await repo.load('Barovia'))['map_data'] as Map)['scale'],
      2.0,
    );
  });

  // Aynı açık, `world_map_data` tarafı: `deactivate` `saveMapData`'yı da
  // koşulsuz çağırıyor (el testi 1.2'de bulutta revizyonu artıran satır).
  test('aynı içerikli saveMapData hiçbir şeyi kirletmez', () async {
    await repo.saveMapData('Barovia', {'eras': [], 'scale': 1.0});
    final before = await worldUpdatedAt();
    final row0 = (await db.worldMapDataDao.get('Barovia'))!;

    await Future<void>.delayed(const Duration(milliseconds: 1100));
    await repo.saveMapData('Barovia', {'eras': [], 'scale': 1.0});

    expect(await worldUpdatedAt(), before);
    expect((await db.worldMapDataDao.get('Barovia'))!.updatedAt,
        row0.updatedAt);

    await repo.saveMapData('Barovia', {'eras': [], 'scale': 2.0});
    expect((await db.worldMapDataDao.get('Barovia'))!.dataJson,
        contains('2.0'));
  });

  // Blob artık çözülmeden, SQLite içinde anahtar anahtar yazılıyor: komşu
  // anahtarlar ve değerlerin biçimi aynen kalmalı.
  test('patch yalnız kendi anahtarına dokunur', () async {
    final odd = {
      'tırnak "çift"': [1, 2.0, null, true, 'a\nb \u{1F409}'],
      'iç': {'boş': <String, dynamic>{}},
    };
    await repo.saveSettingsPatch('Barovia', {'mind_maps': odd, 'x': null});
    await repo.saveSettingsPatch('Barovia', {'combat_state': {'turn': 3}});
    final data = await repo.load('Barovia');
    expect(data['mind_maps'], odd);
    expect(data.containsKey('x'), isTrue);
    expect(data['combat_state'], {'turn': 3});
    expect(readSectionStamps(data).keys,
        containsAll(['mind_maps', 'x', 'combat_state']));
  });

  test('bozuk blob üstüne yazılabiliyor', () async {
    await db.customStatement(
        "UPDATE world_settings SET settings_json = '{bozuk'");
    await repo.saveSettingsPatch('Barovia', {'combat_state': 1});
    expect((await repo.load('Barovia'))['combat_state'], 1);
  });

  // Her can, tur ve harita kaydında bütün blob yeniden çözülüyordu; bir
  // anahtarı dinleyen, başka anahtarın kaydıyla uyanmamalı.
  test('watchKey yalnız kendi anahtarı değişince haber verir', () async {
    await repo.saveSettingsPatch('Barovia', {'soundpad': [1]});
    final seen = <String?>[];
    final sub =
        db.worldSettingsDao.watchKey('Barovia', 'soundpad').listen(seen.add);
    Future<void> settle() => Future.delayed(const Duration(milliseconds: 50));
    await settle();
    await repo.saveSettingsPatch('Barovia', {'combat_state': 1});
    await settle();
    await repo.saveSettingsPatch('Barovia', {'soundpad': [1, 2]});
    await settle();
    await sub.cancel();
    expect(seen, ['[1]', '[1,2]']);
  });

  test('templates şablon adını ve özgür şablonu söyler', () async {
    await repo.saveSettingsPatch('Barovia', {
      '_world_schema': {'name': 'Ev yapımı', 'freeRootId': 'r'},
    });
    await repo.save('Ravenloft', {'entities': <String, dynamic>{}});
    final t = await db.worldSettingsDao.templates();
    expect(t['Barovia'], (name: 'Ev yapımı', isFree: true));
    expect(t['Ravenloft']?.isFree, isFalse);
  });
}
