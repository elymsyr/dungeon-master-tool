// Ortak Soundpad: yerel ses → dünya listesi → oyuncuda çalınacak dosyalar.
//
//   flutter test test/application/services/world_soundpad_service_test.dart

import 'dart:convert';
import 'dart:io';

import 'package:dungeon_master_tool/application/services/cloud_push_service.dart';
import 'package:dungeon_master_tool/application/services/world_soundpad_service.dart';
import 'package:dungeon_master_tool/data/services/soundpad_loader.dart';
import 'package:dungeon_master_tool/data/services/soundpad_sources.dart';
import 'package:dungeon_master_tool/domain/entities/audio/soundpack_catalog.dart';
import 'package:dungeon_master_tool/domain/entities/audio/world_soundpad.dart';
import 'package:dungeon_master_tool/domain/value_objects/media_kind.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory tmp;
  setUp(() => tmp = Directory.systemTemp.createTempSync('soundpad'));
  tearDown(() => tmp.deleteSync(recursive: true));

  String write(String rel, int bytes) {
    final file = File(p.join(tmp.path, rel))..createSync(recursive: true);
    file.writeAsBytesSync(List.filled(bytes, 1));
    return file.path;
  }

  // Ref biçimi sha256 istiyor: dosya boyutundan türetilmiş sahte bir hex.
  Future<String?> refFor(String path) async =>
      'dmt-content://${File(path).lengthSync().toString().padLeft(64, 'a')}'
      '${p.extension(path)}';

  const rainPack = SoundpackCatalogEntry(
    id: 'amb-rain',
    name: 'Rain',
    author: 'DMT',
    kind: SoundpackKind.library,
    baseUrl: 'https://example.invalid/',
    files: ['ambience/rain/rain-0.wav'],
    entries: [
      SoundpackLibraryEntry(
          category: 'ambience',
          id: 'amb-rain',
          name: 'Rain',
          file: 'ambience/rain'),
    ],
    sizeBytes: 10,
  );

  test('kendi sesin dosyaları ref olur ve medya yüklemesine girer', () async {
    final a = write('t/normal_base.mp3', 4);
    final b = write('t/combat_base.mp3', 6);
    final sound = await buildWorldSound(
      LocalSound(
        kind: WorldSoundKind.theme,
        id: 't',
        name: 'T',
        states: {
          'normal': {'base': a},
          'combat': {'base': b, 'level1': a},
        },
      ),
      refFor: refFor,
    );

    expect(sound.bytes, 10);
    expect(sound.isOfficial, isFalse);
    expect(sound.states['combat']!['level1'], sound.states['normal']!['base']);

    // Dünya ayarları aynadan giderken sesler de yüklenecekler arasında —
    // yoksa temizlik onları "anılmıyor" diye siler.
    final refs = mediaRefsOf([
      CloudPushBatch('world_settings', [
        {
          'world_id': 'w',
          'settings_json': jsonEncode({
            kWorldSoundpadKey: [sound.toJson()],
          }),
        },
      ]),
    ]);
    expect(refs.length, 2);
    expect(refs.values.map((r) => r.kind).toSet(), {MediaKind.worldAudio});
  });

  test('10 MB üstü dosya eklenmez', () async {
    final big = write('big.wav', MediaKind.worldAudio.maxBytes + 1);
    expect(
      buildWorldSound(
        LocalSound(
            kind: WorldSoundKind.sfx, id: 'x', name: 'X', files: [big]),
        refFor: refFor,
      ),
      throwsA(isA<WorldSoundTooLargeException>()),
    );
  });

  test('resmi paket yüklenmez; boyutu değişmişse resmi sayılmaz', () async {
    write('ambience/rain/rain-0.wav', 10);
    final pack = InstalledPack.fromCatalog(rainPack);
    expect(await pack.matchesDisk(tmp.path), isTrue);
    final sound = await buildWorldSound(
      LocalSound(
          kind: WorldSoundKind.ambience,
          id: 'amb-rain',
          name: 'Rain',
          files: [p.join(tmp.path, 'ambience/rain/rain-0.wav')]),
      refFor: (_) async => fail('resmi paketin dosyası hashlenmez'),
      official: pack,
    );
    expect(sound.packId, 'amb-rain');
    expect(sound.author, 'DMT');
    expect(sound.refs, isEmpty);

    write('ambience/rain/rain-0.wav', 11);
    expect(await pack.matchesDisk(tmp.path), isFalse);
  });

  test('kaynak: kayıttan, kayıt yoksa katalogdan; kendi sesi null', () async {
    await SoundpadSources.record(
        tmp.path, InstalledPack.fromCatalog(rainPack));
    final installed = await SoundpadSources.load(tmp.path);

    expect(
        SoundpadSources.packOf(
                installed, WorldSoundKind.ambience, 'amb-rain')
            ?.author,
        'DMT');
    expect(
        SoundpadSources.packOf(const {}, WorldSoundKind.ambience, 'amb-rain',
                [rainPack])
            ?.id,
        'amb-rain');
    expect(
        SoundpadSources.packOf(
            installed, WorldSoundKind.sfx, 'sfx_123', [rainPack]),
        isNull);
  });

  group('resolveWorldSounds', () {
    const own = WorldSound(
      id: 'door',
      kind: WorldSoundKind.sfx,
      name: 'Door',
      files: ['dmt-content://b', 'dmt-content://a'],
    );
    const official = WorldSound(
      id: 'amb-rain',
      kind: WorldSoundKind.ambience,
      name: 'Rain',
      packId: 'amb-rain',
    );

    String local() => p.join(tmp.path, 'local');
    String cache() => p.join(tmp.path, 'cache');

    Future<bool> install(String id, String root) async {
      write(p.relative(p.join(root, 'ambience/rain/rain-0.wav'),
          from: tmp.path), 10);
      await SoundpadLoader.mergeLibraryEntries(root, [
        {
          'category': 'ambience',
          'id': 'amb-rain',
          'name': 'Rain',
          'file': 'ambience/rain',
        },
      ]);
      return true;
    }

    test('eksik paket cache köküne iner, kendi sesi sırasını korur', () async {
      final r = await resolveWorldSounds(
        const [own, official],
        localRoot: local(),
        cacheRoot: cache(),
        resolveRef: (ref) async => '/x/${ref.split('//').last}',
        downloadPack: install,
      );

      expect(r.missing, isEmpty);
      expect(r.library.sfx.single.files, ['/x/b', '/x/a']);
      expect(r.library.ambience.single.files.single, startsWith(cache()));
      // Kullanıcının kendi Soundpad'ine dokunulmaz.
      expect(Directory(local()).listSync(), isEmpty);
    });

    test('kullanıcıda kurulu paket yeniden inmez', () async {
      await install('amb-rain', local());
      final r = await resolveWorldSounds(
        const [official],
        localRoot: local(),
        cacheRoot: cache(),
        resolveRef: (_) async => null,
        downloadPack: (_, _) async => fail('indirilmemeli'),
      );
      expect(r.library.ambience.single.files.single, startsWith(local()));
    });

    test('indirilemeyen ses eksik kalır, ötekiler çalar', () async {
      final r = await resolveWorldSounds(
        const [own, official],
        localRoot: local(),
        cacheRoot: cache(),
        resolveRef: (_) async => null,
        downloadPack: install,
      );
      expect(r.missing.map((s) => s.key), ['sfx:door']);
      expect(r.library.ambience, hasLength(1));
    });

    test('"şimdi değil" ağa çıkmaz', () async {
      final r = await resolveWorldSounds(
        const [official],
        localRoot: local(),
        cacheRoot: cache(),
        resolveRef: (_) async => null,
        downloadPack: (_, _) async => fail('indirilmemeli'),
        download: false,
      );
      expect(r.missing, hasLength(1));
    });
  });
}
