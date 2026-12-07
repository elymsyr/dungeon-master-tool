// `.dmtz` round-trip: bir makinede export edilen dünya, **başka bir veri
// kökünde** import edildiğinde kartlarıyla ve resimleriyle birlikte geri
// gelmeli. İki `AppPaths.dataRoot` kullanılıyor çünkü asıl risk burada:
// payload'daki mutlak yollar alıcının köküne çevrilmezse "kartlar geldi,
// resimler gelmedi" olur.
import 'dart:convert';
import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:drift/drift.dart' show Value;

import 'package:dungeon_master_tool/application/providers/campaign_provider.dart';
import 'package:dungeon_master_tool/application/services/content_transfer/content_archive.dart';
import 'package:dungeon_master_tool/application/services/content_transfer/content_codec.dart';
import 'package:dungeon_master_tool/application/services/content_transfer/content_item.dart';
import 'package:dungeon_master_tool/core/config/app_paths.dart';
import 'package:dungeon_master_tool/data/database/app_database.dart';
import 'package:dungeon_master_tool/data/database/database_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import '../../../support/test_database.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tmp;
  late String zipPath;
  const worldId = 'w-barovia';

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('dmtz_test');
    zipPath = p.join(tmp.path, 'out', 'barovia.dmtz');
    await Directory(p.dirname(zipPath)).create(recursive: true);
  });

  tearDown(() async {
    if (await tmp.exists()) await tmp.delete(recursive: true);
  });

  /// Verilen kökü aktif eder ve o kök için taze bir container döndürür.
  Future<(ProviderContainer, AppDatabase)> openRoot(String name) async {
    AppPaths.dataRoot = p.join(tmp.path, name);
    await AppPaths.setUser(null);
    final db = openTestDatabase();
    final c = ProviderContainer(
      overrides: [appDatabaseProvider.overrideWithValue(db)],
    );
    return (c, db);
  }

  test('dünya export edilip başka bir veri kökünde geri açılır', () async {
    // ── Makine A ────────────────────────────────────────────────────────
    final (a, dbA) = await openRoot('makine_a');
    final artwork = File(p.join(tmp.path, 'indirilenler', 'strahd.png'));
    await artwork.parent.create(recursive: true);
    await artwork.writeAsBytes(utf8.encode('strahd-portresi'));

    await a.read(campaignRepositoryProvider).save(worldId, {
      'world_name': 'Barovia',
      'entities': {
        'e1': {
          'id': 'e1',
          'name': 'Strahd',
          'type': 'npc',
          // Veri kökünün dışında: export sırasında dünya klasörüne alınmalı.
          'attributes': {'imagePath': artwork.path},
        },
      },
      'sessions': [
        {'id': 's1', 'name': 'Birinci Oturum', 'sort_order': 0},
      ],
    });

    expect(
      await exportContentArchive(
        codec: a.read(contentCodecProvider),
        type: ContentItemType.world,
        id: worldId,
        path: zipPath,
      ),
      isTrue,
    );
    expect(await File(zipPath).exists(), isTrue);
    a.dispose();
    await dbA.close();

    // ── Makine B — hiç ortak dosyası yok ────────────────────────────────
    final (b, dbB) = await openRoot('makine_b');
    addTearDown(() async {
      b.dispose();
      await dbB.close();
    });

    final archive = await ContentArchive.open(zipPath);
    expect(archive.item.ref.name, 'Barovia');
    expect(archive.item.ref.id, worldId);
    final result = await archive.applyTo(b.read(contentCodecProvider));
    await archive.close();

    expect(result.mediaSkipped, 0, reason: 'medya kaybı: $result');
    expect(result.mediaWritten, greaterThan(0));

    final got = await b.read(campaignRepositoryProvider).load(worldId);
    expect((got['sessions'] as List).single['name'], 'Birinci Oturum');

    final imagePath = ((got['entities'] as Map)['e1'] as Map)['attributes']
        ['imagePath'] as String;
    expect(p.isWithin(AppPaths.worldsDir, imagePath), isTrue,
        reason: 'yol B makinesinin köküne çevrilmedi: $imagePath');
    expect(await File(imagePath).readAsBytes(), await artwork.readAsBytes(),
        reason: 'resim baytları taşınmadı');
  });

  test('bilinmeyen format sessizce kabul edilmez', () async {
    final (a, dbA) = await openRoot('makine_a');
    addTearDown(() async {
      a.dispose();
      await dbA.close();
    });
    await a.read(campaignRepositoryProvider).save(worldId, {
      'world_name': 'Barovia',
      'entities': <String, dynamic>{},
    });
    await exportContentArchive(
      codec: a.read(contentCodecProvider),
      type: ContentItemType.world,
      id: worldId,
      path: zipPath,
    );

    // Gelecek sürümün yazdığı bir zip'i taklit et: aynı içerik, daha büyük
    // format numarası.
    final open = await ContentArchive.open(zipPath);
    final item = open.item;
    await open.close();
    final bumped = p.join(tmp.path, 'out', 'v99.dmtz');
    final enc = ZipFileEncoder()..create(bumped);
    enc.addArchiveFile(ArchiveFile.string(
      'manifest.json',
      jsonEncode({...item.ref.toJson(), 'format': 99, 'data_root': '/x'}),
    ));
    enc.addArchiveFile(
        ArchiveFile.string('payload.json', jsonEncode(item.payload)));
    await enc.close();

    await expectLater(
      ContentArchive.open(bumped),
      throwsA(isA<ContentArchiveException>().having(
          (e) => e.error, 'error', ContentArchiveError.unsupportedFormat)),
    );
  });

  /// Makine A'da Barovia'yı (bir resimle) dışa aktarır.
  Future<void> exportBarovia() async {
    final (a, dbA) = await openRoot('makine_a');
    final artwork = File(p.join(tmp.path, 'indirilenler', 'strahd.png'));
    await artwork.parent.create(recursive: true);
    await artwork.writeAsBytes(utf8.encode('strahd-portresi'));
    await a.read(campaignRepositoryProvider).save(worldId, {
      'world_name': 'Barovia',
      'entities': {
        'e1': {
          'id': 'e1',
          'name': 'Strahd',
          'type': 'npc',
          'attributes': {'imagePath': artwork.path},
        },
      },
    });
    await exportContentArchive(
      codec: a.read(contentCodecProvider),
      type: ContentItemType.world,
      id: worldId,
      path: zipPath,
    );
    a.dispose();
    await dbA.close();
  }

  /// [zipPath]'in bir kopyası; [edit] manifest ve payload'ı yerinde değiştirir.
  Future<String> tamper(
    String name,
    void Function(Map<String, dynamic> manifest, Map<String, dynamic> payload)
        edit,
  ) async {
    final src = ZipDecoder().decodeBytes(await File(zipPath).readAsBytes());
    Map<String, dynamic> read(String n) =>
        jsonDecode(utf8.decode(src.findFile(n)!.readBytes()!))
            as Map<String, dynamic>;
    final manifest = read('manifest.json');
    final payload = read('payload.json');
    edit(manifest, payload);
    final out = Archive();
    for (final f in src.files) {
      if (f.name == 'manifest.json' || f.name == 'payload.json') continue;
      out.addFile(ArchiveFile.bytes(f.name, f.readBytes()!));
    }
    out.addFile(ArchiveFile.string('manifest.json', jsonEncode(manifest)));
    out.addFile(ArchiveFile.string('payload.json', jsonEncode(payload)));
    final path = p.join(tmp.path, 'out', name);
    await File(path).writeAsBytes(ZipEncoder().encode(out));
    return path;
  }

  test('arşivle gelmeyen yerel dosya yolu içe aktarmada düşer', () async {
    await exportBarovia();
    final (b, dbB) = await openRoot('makine_b');
    addTearDown(() async {
      b.dispose();
      await dbB.close();
    });

    // B'nin diskinde, gönderenin tahmin ettiği dosyalar.
    Future<String> touch(String path) async {
      await File(path).parent.create(recursive: true);
      await File(path).writeAsString('gizli');
      return path;
    }

    final otherWorldImg =
        await touch(p.join(AppPaths.worldsDir, 'baska', 'media', 'harita.png'));
    final otherWorldPdf =
        await touch(p.join(AppPaths.worldsDir, 'baska', 'files', 'not.pdf'));
    final privateImg = await touch(p.join(tmp.path, 'resimler', 'ozel.png'));
    final ownPdf = await touch(p.join(tmp.path, 'belgeler', 'kendi.pdf'));
    final missing = p.join(tmp.path, 'yok', 'hayal.png');

    final bad = await tamper('kotu.dmtz', (m, payload) {
      final attrs = ((payload['entities'] as Map)['e1'] as Map)['attributes']
          as Map;
      attrs['harita'] = otherWorldImg;
      attrs['not'] = otherWorldPdf;
      attrs['ozel'] = privateImg;
      attrs['kendi'] = ownPdf;
      attrs['hayal'] = missing;
      attrs['metin'] = 'bak: ![x](dmt-img:${Uri.encodeComponent(privateImg)})';
    });

    final archive = await ContentArchive.open(bad);
    await archive.applyTo(b.read(contentCodecProvider));
    await archive.close();

    final attrs = (((await b.read(campaignRepositoryProvider).load(worldId))[
            'entities'] as Map)['e1'] as Map)['attributes'] as Map;
    expect(attrs['harita'], '', reason: 'başka dünyanın resmi');
    expect(attrs['not'], '', reason: 'medya kökündeki dosya');
    expect(attrs['ozel'], '', reason: 'diskteki resim');
    expect(attrs['metin'], isNot(contains('ozel.png')),
        reason: 'markdown\'a gömülü resim');
    expect(attrs['kendi'], ownPdf,
        reason: 'medya kökü dışındaki resim olmayan yola dokunulmaz');
    expect(attrs['hayal'], missing, reason: 'diskte olmayan yol zararsız');
    expect(p.isWithin(AppPaths.worldsDir, attrs['imagePath'] as String), isTrue,
        reason: 'arşivle gelen resim kalmalı');
  });

  test('bildirdiğinden büyük medya diske yazılmaz', () async {
    await exportBarovia();
    final (b, dbB) = await openRoot('makine_b');
    addTearDown(() async {
      b.dispose();
      await dbB.close();
    });

    late String mediaPath;
    final bomb = await tamper('bomba.dmtz', (m, _) {
      final media = (m['media'] as List).cast<Map<String, dynamic>>();
      mediaPath = media.first['path'] as String;
      media.first['size'] = 3;
    });
    final archive = await ContentArchive.open(bomb);
    final result = await archive.applyTo(b.read(contentCodecProvider));
    await archive.close();
    expect(result.mediaSkipped, 1);
    expect(await ContentCodec.resolveMedia(mediaPath)!.exists(), isFalse);

    final huge = await tamper('dev.dmtz', (m, _) {
      ((m['media'] as List).first as Map)['size'] = kMaxArchiveMediaBytes + 1;
    });
    final big = await ContentArchive.open(huge);
    await expectLater(
      big.applyTo(b.read(contentCodecProvider)),
      throwsA(isA<ContentArchiveException>()),
    );
    await big.close();
  });

  // RAPOR-2 #6: birleştirilen kartlar özgün damgalarıyla yazılıyor; online
  // dünyada push watermark'ı sıfırlanmazsa buluta hiç çıkmazlar.
  test('online dünyaya birleştirme push watermark\'ını sıfırlar', () async {
    final (c, db) = await openRoot('tek');
    addTearDown(() async {
      c.dispose();
      await db.close();
    });
    final repo = c.read(campaignRepositoryProvider);
    await repo.save(worldId, {
      'world_name': 'Barovia',
      'entities': {
        'e1': {'name': 'Strahd', 'type': 'npc'},
      },
    });
    final codec = c.read(contentCodecProvider);
    expect(
      await exportContentArchive(
          codec: codec, type: ContentItemType.world, id: worldId, path: zipPath),
      isTrue,
    );
    await db.worldsDao.setOnline(worldId, true);
    await db.worldsDao.setCloudPushAt(worldId, DateTime.now());

    final archive = await ContentArchive.open(zipPath);
    await archive.applyTo(codec);
    await archive.close();

    expect((await db.worldsDao.getById(worldId))!.lastCloudPushAt, isNull);
  });

  // RAPOR-2 #3: karakter ve paket tek parça yazılıyor; bu cihazdaki daha
  // yeniyse menü sormadan uygulamıyor.
  test('newerLocal: yereldeki karakter ya da paket daha yeniyse damgası',
      () async {
    final (c, db) = await openRoot('yerel');
    addTearDown(() async {
      c.dispose();
      await db.close();
    });
    final codec = c.read(contentCodecProvider);
    final t = DateTime.utc(2026, 6, 1);
    final eski = DateTime.utc(2026, 5, 1);
    await db.packagesDao.upsertPackage(
        PackagesCompanion.insert(id: 'p1', name: 'Kitap', updatedAt: Value(t)));
    await db.worldCharactersDao.upsert(WorldCharactersCompanion.insert(
      id: 'c1',
      worldId: '',
      templateId: 'tpl',
      templateName: 'Ada',
      updatedAt: Value(t),
    ));
    ContentItemRef ref(ContentItemType type, String id, DateTime at) =>
        ContentItemRef(type: type, id: id, name: 'x', updatedAt: at);

    final pkg = await codec.newerLocal(ref(ContentItemType.package, 'p1', eski));
    final chr =
        await codec.newerLocal(ref(ContentItemType.character, 'c1', eski));
    expect(pkg!.isAtSameMomentAs(t), isTrue);
    expect(chr!.isAtSameMomentAs(t), isTrue);
    // Dosya aynı ya da daha yeni, ya da yerelde yok: sorulmaz.
    expect(await codec.newerLocal(ref(ContentItemType.package, 'p1', t)),
        isNull);
    expect(await codec.newerLocal(ref(ContentItemType.character, 'yok', eski)),
        isNull);
    // Dünya bölüm bölüm birleşiyor.
    expect(await codec.newerLocal(ref(ContentItemType.world, worldId, eski)),
        isNull);
  });

  test('zip olmayan dosya net hata verir', () async {
    final junk = File(p.join(tmp.path, 'out', 'sahte.dmtz'));
    await junk.writeAsString('bu bir zip değil');
    await expectLater(
      ContentArchive.open(junk.path),
      throwsA(isA<ContentArchiveException>()),
    );
  });
}
