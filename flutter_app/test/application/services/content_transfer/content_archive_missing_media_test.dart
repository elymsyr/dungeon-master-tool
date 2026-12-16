// `.dmtz` export'u, önbellekte olmayan bulut resimlerini yazmadan önce
// çözmeli (indirmeli). Eskiden `cache/content/{sha}.bin` yoksa blob sessizce
// atlanıyordu: telefondan alınan bir export 265 resimden 5'ini taşımıştı.
// Bulunamayan resim export'u bozmamalı ama sayılmalı.
//
//   cd flutter_app && flutter test test/application/services/content_transfer/content_archive_missing_media_test.dart --concurrency=1

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive_io.dart';
import 'package:crypto/crypto.dart';
import 'package:dungeon_master_tool/application/providers/campaign_provider.dart';
import 'package:dungeon_master_tool/application/services/asset_ref_resolver.dart';
import 'package:dungeon_master_tool/application/services/content_store.dart';
import 'package:dungeon_master_tool/application/services/content_transfer/content_archive.dart';
import 'package:dungeon_master_tool/application/services/content_transfer/content_codec.dart';
import 'package:dungeon_master_tool/application/services/content_transfer/content_item.dart';
import 'package:dungeon_master_tool/core/config/app_paths.dart';
import 'package:dungeon_master_tool/data/database/database_provider.dart';
import 'package:dungeon_master_tool/domain/value_objects/asset_ref.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import '../../../support/test_database.dart';

/// Ref'in sha'sına göre önceden belirlenmiş dosyayı döner — ağı taklit eder.
class _FakeResolver extends Fake implements AssetRefResolver {
  _FakeResolver(this.onResolve);

  final Future<File?> Function(String sha) onResolve;
  final resolved = <String>[];

  @override
  Future<File?> resolve(AssetRef ref) async {
    resolved.add(ref.contentSha!);
    return onResolve(ref.contentSha!);
  }

  @override
  AssetMiss? missOf(AssetRef ref) => null;
}

String _sha(List<int> bytes) => sha256.convert(bytes).toString();

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tmp;
  late String zipPath;
  const worldId = 'w-aegis';

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('dmtz_missing_media');
    zipPath = p.join(tmp.path, 'out', 'aegis.dmtz');
    await Directory(p.dirname(zipPath)).create(recursive: true);
  });

  tearDown(() async {
    if (await tmp.exists()) await tmp.delete(recursive: true);
  });

  test('önbellekte olmayan resimler export sırasında indirilir, '
      'bulunamayanlar sayılır', () async {
    // ── Makine A (telefon): yalnız bir resim önbellekte ──────────────────
    AppPaths.dataRoot = p.join(tmp.path, 'telefon');
    await AppPaths.setUser(null);
    final dbA = openTestDatabase();

    final cached = utf8.encode('onbellekteki-resim');
    final remote = utf8.encode('buluttaki-resim');
    final original = utf8.encode('bu-cihazdaki-ozgun-dosya');
    final gone = utf8.encode('hicbir-yerde-olmayan-resim');
    final shaCached = _sha(cached);
    final shaRemote = _sha(remote);
    final shaOriginal = _sha(original);
    final shaGone = _sha(gone);

    // Özgün dosya: baytlar bu cihazda üretilmiş, store'da değil.
    final originalFile =
        File(p.join(AppPaths.worldsDir, 'baska', 'media', 'meridia.png'));
    await originalFile.parent.create(recursive: true);
    await originalFile.writeAsBytes(original);

    late ContentStore storeA;
    final resolver = _FakeResolver((sha) async {
      if (sha == shaRemote) {
        // "İndirme": bayt store'a yazılır, store dosyası döner.
        return storeA.write(
          sha,
          Uint8List.fromList(remote),
          ContentMetadata(
            sha: sha,
            sizeBytes: remote.length,
            createdAt: DateTime.now(),
            lastAccessAt: DateTime.now(),
            sourceUri: 'dmt-content://$sha.png',
          ),
        );
      }
      if (sha == shaOriginal) return originalFile;
      return null; // çevrimdışı / bulutta yok
    });

    final a = ProviderContainer(overrides: [
      appDatabaseProvider.overrideWithValue(dbA),
      assetRefResolverProvider.overrideWithValue(resolver),
    ]);
    storeA = a.read(contentStoreProvider);
    await storeA.write(
      shaCached,
      Uint8List.fromList(cached),
      ContentMetadata(
        sha: shaCached,
        sizeBytes: cached.length,
        createdAt: DateTime.now(),
        lastAccessAt: DateTime.now(),
        sourceUri: 'dmt-content://$shaCached.png',
      ),
    );

    await a.read(campaignRepositoryProvider).save(worldId, {
      'world_name': 'Aegis',
      'entities': {
        for (final (i, sha) in [shaCached, shaRemote, shaOriginal, shaGone]
            .indexed)
          'e$i': {
            'id': 'e$i',
            'name': 'Kart $i',
            'type': 'npc',
            'attributes': {'imagePath': 'dmt-content://$sha.png'},
          },
      },
    });

    final progress = <(int, int)>[];
    final result = await exportContentArchive(
      codec: a.read(contentCodecProvider),
      type: ContentItemType.world,
      id: worldId,
      path: zipPath,
      onMediaProgress: (done, total) => progress.add((done, total)),
    );

    expect(result, isNotNull);
    expect(result!.missingMedia, 1, reason: 'yalnız shaGone bulunamadı');
    // Önbellekte olan çözülmedi; yalnız eksik üçü.
    expect(resolver.resolved.toSet(), {shaRemote, shaOriginal, shaGone});
    expect(progress.last, (3, 3));
    // Özgün dosya store'a kopyalanmadı — arşive doğrudan ondan okundu.
    expect(await storeA.binFor(shaOriginal).exists(), isFalse);

    a.dispose();
    await dbA.close();

    // Manifest: üç blob, hepsi store yolunda.
    final zip = ZipDecoder().decodeBytes(await File(zipPath).readAsBytes());
    final manifest = jsonDecode(
            utf8.decode(zip.findFile('manifest.json')!.readBytes()!))
        as Map<String, dynamic>;
    final blobs = {
      for (final m in (manifest['media'] as List).cast<Map>())
        if ((m['path'] as String).startsWith('cache/content/'))
          m['sha256'] as String: m['path'] as String,
    };
    expect(blobs.keys.toSet(), {shaCached, shaRemote, shaOriginal});
    expect(blobs[shaOriginal], 'cache/content/$shaOriginal.bin');
    for (final m in (manifest['media'] as List).cast<Map>()) {
      expect(m.containsKey('source'), isFalse,
          reason: 'source yalnız export içi; tele yazılmamalı');
    }

    // ── Makine B: hiçbir şeyi yok, arşivden açılmalı ───────────────────
    AppPaths.dataRoot = p.join(tmp.path, 'bilgisayar');
    await AppPaths.setUser(null);
    final dbB = openTestDatabase();
    final b = ProviderContainer(
      overrides: [appDatabaseProvider.overrideWithValue(dbB)],
    );
    addTearDown(() async {
      b.dispose();
      await dbB.close();
    });

    final archive = await ContentArchive.open(zipPath);
    final imported = await archive.applyTo(b.read(contentCodecProvider));
    await archive.close();
    expect(imported.mediaSkipped, 0);

    final storeB = b.read(contentStoreProvider);
    for (final (sha, bytes) in [
      (shaCached, cached),
      (shaRemote, remote),
      (shaOriginal, original),
    ]) {
      expect(await storeB.binFor(sha).readAsBytes(), bytes,
          reason: '$sha alıcıda store\'a açılmadı');
    }
    expect(await storeB.binFor(shaGone).exists(), isFalse);
  });

  test('her resim önbellekteyse hiçbir şey indirilmez', () async {
    AppPaths.dataRoot = p.join(tmp.path, 'tek');
    await AppPaths.setUser(null);
    final db = openTestDatabase();
    final resolver = _FakeResolver((_) async => null);
    final c = ProviderContainer(overrides: [
      appDatabaseProvider.overrideWithValue(db),
      assetRefResolverProvider.overrideWithValue(resolver),
    ]);
    addTearDown(() async {
      c.dispose();
      await db.close();
    });

    final bytes = utf8.encode('tek-resim');
    final sha = _sha(bytes);
    await c.read(contentStoreProvider).write(
          sha,
          Uint8List.fromList(bytes),
          ContentMetadata(
            sha: sha,
            sizeBytes: bytes.length,
            createdAt: DateTime.now(),
            lastAccessAt: DateTime.now(),
            sourceUri: 'dmt-content://$sha.png',
          ),
        );
    await c.read(campaignRepositoryProvider).save(worldId, {
      'world_name': 'Aegis',
      'entities': {
        'e1': {
          'id': 'e1',
          'name': 'Kart',
          'type': 'npc',
          'attributes': {'imagePath': 'dmt-content://$sha.png'},
        },
      },
    });

    final result = await exportContentArchive(
      codec: c.read(contentCodecProvider),
      type: ContentItemType.world,
      id: worldId,
      path: zipPath,
    );
    expect(result?.missingMedia, 0);
    expect(resolver.resolved, isEmpty);
  });
}
