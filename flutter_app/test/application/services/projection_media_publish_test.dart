import 'package:dungeon_master_tool/application/services/projection_output_online.dart';
import 'package:dungeon_master_tool/application/services/world_media_sync.dart';
import 'package:dungeon_master_tool/domain/value_objects/media_kind.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _FlakyMedia implements WorldMediaSync {
  String? result;
  int calls = 0;

  @override
  Future<String?> publish(String worldId, String localPath,
      {MediaKind kind = MediaKind.worldEntityImage}) async {
    calls++;
    return result;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Projeksiyon manifesti buluta çıkmadan önce yerel medya yollarını ref'e
/// çeviriyor mu?
///
/// Bu yürüyüş kırılırsa hata sessiz: oyuncu `world_projection` satırını alır,
/// içindeki `C:\...\media\map.png` onun diskinde yok, battle map arka planı
/// ve token portreleri kırık ikon olarak görünür. DM tarafında hiçbir şey
/// belli olmaz.
void main() {
  Future<String?> fakePublish(String path) async =>
      'dmt-content://${path.hashCode.abs()}.png';

  test('ağaçtaki her yerel medya yolu ref ile değişir', () async {
    final out = await withPublishedMedia({
      'items': [
        {
          'type': 'battleMap',
          'snapshot': {
            'mapPath': r'C:\dmt\worlds\Aegis\media\dungeon.png',
            'fogDataBase64': 'iVBORw0KGgoAAAANSUhEUg/////AAAA',
            'gridSize': 50,
            'tokens': [
              {'id': 't1', 'imagePath': '/data/worlds/a/media/orc.jpg'},
              {'id': 't2', 'imagePath': null},
            ],
          },
        },
      ],
    }, fakePublish) as Map<String, dynamic>;

    final snap = (out['items'] as List).first['snapshot'] as Map;
    expect(snap['mapPath'], startsWith('dmt-content://'));
    expect((snap['tokens'] as List).first['imagePath'],
        startsWith('dmt-content://'));
    // Fog blob'u ve sayısal alanlar dokunulmadan geçmeli.
    expect(snap['fogDataBase64'], 'iVBORw0KGgoAAAANSUhEUg/////AAAA');
    expect(snap['gridSize'], 50);
    expect((snap['tokens'] as List)[1]['imagePath'], isNull);
  });

  test('zaten ref olan yollar publish edilmez', () async {
    final calls = <String>[];
    final out = await withPublishedMedia(
      {
        'a': 'dmt-content://abc.png',
        'b': 'dmt-asset://u/c/def.png',
        'c': 'dmt-public://u/ghi.png',
        'd': 'dmt-art://jkl.webp',
      },
      (p) async {
        calls.add(p);
        return 'dmt-content://x.png';
      },
    ) as Map<String, dynamic>;

    expect(calls, isEmpty);
    expect(out['a'], 'dmt-content://abc.png');
    expect(out['b'], 'dmt-asset://u/c/def.png');
  });

  // RAPOR-3 küçük bulgu: yayınlanamayan mutlak yol oyuncuya gitmez — onu
  // çözemez, Windows'ta yol DM'in kullanıcı adını taşır.
  test('publish başarısızsa mutlak yol boşalır, yol olmayan metin kalır',
      () async {
    final out = await withPublishedMedia(
      {'mapPath': '/data/worlds/a/media/map.png', 'note': 'harita.png'},
      (_) async => null,
    ) as Map<String, dynamic>;

    expect(out['mapPath'], '');
    expect(out['note'], 'harita.png');
  });

  // RAPOR-3 #10: başarısızlık önbelleğe girseydi Worker'a bir anlık
  // erişilemeyince harita bütün oturum kırık kalırdı.
  test('başarısız yayın bekleme süresinden sonra yeniden denenir', () async {
    final media = _FlakyMedia();
    ProjectionOutputOnline out(Duration retry) => ProjectionOutputOnline(
          client: SupabaseClient('http://localhost:1', 'test-key'),
          worldId: 'w',
          media: media,
          publishRetryAfter: retry,
        );

    final waiting = out(const Duration(hours: 1));
    expect(await waiting.publishMedia('/m/a.png'), isNull);
    media.result = 'dmt-content://a.png';
    expect(await waiting.publishMedia('/m/a.png'), isNull,
        reason: 'bekleme dolmadan yeniden denenmez');
    expect(media.calls, 1);

    final retrying = out(Duration.zero);
    media
      ..result = null
      ..calls = 0;
    expect(await retrying.publishMedia('/m/b.png'), isNull);
    media.result = 'dmt-content://b.png';
    expect(await retrying.publishMedia('/m/b.png'), 'dmt-content://b.png');
    expect(await retrying.publishMedia('/m/b.png'), 'dmt-content://b.png');
    expect(media.calls, 2, reason: 'başarı önbellekte kalır');
  });

  test('isProjectableLocalMedia yalnızca yerel resim yollarını seçer', () {
    expect(isProjectableLocalMedia('/w/media/a.png'), isTrue);
    expect(isProjectableLocalMedia(r'C:\w\media\a.JPEG'), isTrue);
    expect(isProjectableLocalMedia('dmt-content://a.png'), isFalse);
    expect(isProjectableLocalMedia('Kara Şövalye'), isFalse);
    expect(isProjectableLocalMedia(''), isFalse);
    // Fog base64 blob'u: uzun, uzantısız — regex'e hiç girmemeli.
    expect(isProjectableLocalMedia('A' * 5000), isFalse);
  });
}
