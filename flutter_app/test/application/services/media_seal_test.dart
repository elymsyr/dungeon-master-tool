import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:dungeon_master_tool/application/services/content_store.dart';
import 'package:dungeon_master_tool/application/services/media_seal.dart';
import 'package:dungeon_master_tool/data/network/asset_service.dart';
import 'package:dungeon_master_tool/presentation/widgets/sealed_image.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:supabase_flutter/supabase_flutter.dart';

final _png = img.encodePng(img.Image(width: 1, height: 1));

MediaSeal _seal(int fill) => MediaSeal(Uint8List(32)..fillRange(0, 32, fill));

ContentMetadata _meta(String sha) => ContentMetadata(
    sha: sha,
    sizeBytes: _png.length,
    createdAt: DateTime(2026),
    lastAccessAt: DateTime(2026));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory dir;
  late ContentStore store;
  final sha = sha256.convert(_png).toString();

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('seal');
    store = ContentStore(dir);
    MediaSeal.testInstance = _seal(1);
  });
  tearDown(() async {
    MediaSeal.testInstance = null;
    await dir.delete(recursive: true);
  });

  test('a sealed blob is not an image on disk but reads back', () async {
    final file = await store.write(sha, _png, _meta(sha), seal: _seal(1));
    final raw = await file.readAsBytes();
    expect(MediaSeal.isSealedBytes(raw), isTrue);
    expect(latin1.decode(raw), isNot(contains('PNG')));
    expect(await MediaSeal.readBytes(file), _png);
    expect((await store.read(sha))!.path, file.path);
  });

  test('without a seal the blob stays as it was', () async {
    final file = await store.write(sha, _png, _meta(sha));
    expect(await file.readAsBytes(), _png);
    expect(await MediaSeal.readBytes(file), _png);
  });

  test('a blob sealed with a lost key is dropped, not served', () async {
    await store.write(sha, _png, _meta(sha), seal: _seal(2));
    expect(await store.read(sha), isNull);
    expect(await store.binFor(sha).exists(), isFalse);
  });

  test('a tampered blob is rejected', () async {
    final file = await store.write(sha, _png, _meta(sha), seal: _seal(1));
    final raw = await file.readAsBytes();
    raw[raw.length - 1] ^= 1;
    await file.writeAsBytes(raw);
    await expectLater(MediaSeal.readBytes(file), throwsA(anything));
  });

  test('a download is sealed when the seal says so', () async {
    // Gerçek soket: flutter_test'in sahte HttpClient'ı devre dışı.
    HttpOverrides.global = null;
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((r) {
      r.response.add(_png);
      r.response.close();
    });
    final url = 'http://127.0.0.1:${server.port}/x';
    final assets = AssetService(
      supabase: SupabaseClient('http://127.0.0.1:1', 'anon'),
      workerBaseUrl: url,
      contentStore: store,
      sealDownloads: () async => _seal(1),
    );
    final file = await assets.downloadSigned(url, sha, '.png');
    expect(MediaSeal.isSealedBytes(await file.readAsBytes()), isTrue);
    expect(await MediaSeal.readBytes(file), _png);
    await server.close(force: true);
  });

  testWidgets('SealedFileImage decodes a sealed picture', (tester) async {
    await tester.runAsync(() async {
      final file = await store.write(sha, _png, _meta(sha), seal: _seal(1));
      final stream =
          SealedFileImage(file).resolve(ImageConfiguration.empty);
      final width = Completer<int>();
      stream.addListener(ImageStreamListener(
        (info, _) => width.complete(info.image.width),
        onError: (e, _) => width.completeError(e),
      ));
      expect(await width.future, 1);
    });
  });
}
