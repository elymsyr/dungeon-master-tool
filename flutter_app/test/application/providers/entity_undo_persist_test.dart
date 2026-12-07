// Database sekmesinde geri al / yinele diske de yazılır.
//
// Regresyon: `EntityNotifier.undo/redo` yalnız bellekteki haritayı
// değiştirip artık hiçbir şey yapmayan `markDirty`'yi çağırıyordu. Geri
// alınan düzenleme yeniden açılışta geri geliyor, geri alınan kart diskte
// kalıyordu. Haritayı baştan kurması yerleşik kartların `_synth` işaretini de
// düşürüyordu: sonraki bir toplu kayıt bütün SRD'yi satır olarak yazardı.
//
//   cd flutter_app && flutter test test/application/providers/entity_undo_persist_test.dart

import 'package:dungeon_master_tool/application/providers/campaign_provider.dart';
import 'package:dungeon_master_tool/application/providers/entity_provider.dart';
import 'package:dungeon_master_tool/application/services/pending_write_buffer.dart';
import 'package:dungeon_master_tool/data/database/app_database.dart';
import 'package:dungeon_master_tool/data/database/database_provider.dart';
import 'package:dungeon_master_tool/domain/entities/schema/builtin/builtin_dnd5e_v2_schema.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/test_database.dart';

void main() {
  late AppDatabase db;
  late ProviderContainer container;
  late EntityNotifier notifier;

  setUp(() async {
    db = openTestDatabase();
    container = ProviderContainer(overrides: [
      appDatabaseProvider.overrideWithValue(db),
    ]);
    final worldId = await container
        .read(campaignRepositoryProvider)
        .create('W', template: generateBuiltinDnd5eV2Schema().schema);
    await container.read(activeCampaignProvider.notifier).load(worldId);
    notifier = container.read(entityProvider.notifier);
  });
  tearDown(() async {
    container.dispose();
    await db.close();
  });

  Future<String?> rowName(String id) async {
    await container.read(pendingWriteBufferProvider).flush();
    return (await db.worldEntitiesDao.getById(id))?.name;
  }

  Map<String, dynamic> raw() => container
      .read(activeCampaignProvider.notifier)
      .data!['entities'] as Map<String, dynamic>;

  test('düzenleme, oluşturma ve geri alınışları diske iner', () async {
    final id = notifier.create('npc', name: 'A');
    notifier.update(container.read(entityProvider)[id]!.copyWith(name: 'B'));
    expect(await rowName(id), 'B');

    notifier.undo();
    expect(await rowName(id), 'A');
    notifier.undo();
    expect(await rowName(id), isNull);
    expect(raw().containsKey(id), isFalse);
    notifier.redo();
    expect(await rowName(id), 'A');

    await container.read(activeCampaignProvider.notifier).reload();
    expect(container.read(entityProvider)[id]!.name, 'A');
  });

  test('SRD kartının düzenlemesini geri almak satırı siler, sentez kalır',
      () async {
    final srd = container.read(entityProvider).values.firstWhere(
        (e) => e.categorySlug == 'skill' && e.name == 'Arcana');
    final other = container.read(entityProvider).values.firstWhere(
        (e) => e.categorySlug == 'skill' && e.name == 'Athletics');
    expect(srd.linked, isTrue);
    expect((raw()[srd.id] as Map)['_synth'], isTrue);

    notifier.update(srd.copyWith(name: 'Arcana X'));
    expect(await rowName(srd.id), 'Arcana X');

    notifier.undo();
    expect(await rowName(srd.id), isNull);
    expect(identical(container.read(entityProvider)[srd.id], srd), isTrue);
    expect((raw()[srd.id] as Map)['_synth'], isTrue);
    expect((raw()[other.id] as Map)['_synth'], isTrue,
        reason: 'dokunulmayan yerleşik kart satır olarak yazılmaya aday değil');

    await container.read(activeCampaignProvider.notifier).reload();
    final back = container.read(entityProvider)[srd.id]!;
    expect(back.name, 'Arcana');
    expect(back.linked, isTrue);
  });

  test('yeniden yükleme geri al geçmişini siler', () async {
    final id = notifier.create('npc', name: 'A');
    await rowName(id);
    expect(notifier.canUndoNotifier.value, isTrue);

    await container.read(activeCampaignProvider.notifier).reload();
    expect(notifier.canUndoNotifier.value, isFalse,
        reason: 'eski anlık görüntü yeni yüklenen veriyi ezmesin');
  });
}
