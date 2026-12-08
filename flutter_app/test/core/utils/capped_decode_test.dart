import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:dungeon_master_tool/core/utils/capped_decode.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // 4 MB sıfır ~4 KB'a sıkışır: küçük dosya, büyük açılım.
  final bomb = Uint8List(4 * 1024 * 1024);
  const cap = 1024 * 1024;

  test('gunzipCapped sınır altını açar, üstünü keser', () {
    final small = utf8.encode('{"a":1}');
    expect(gunzipCapped(gzip.encode(small), maxBytes: cap), small);
    expect(() => gunzipCapped(gzip.encode(bomb), maxBytes: cap),
        throwsA(isA<InflateLimitException>()));
  });

  test('CappedOutputStream zip girdisinde sınırı uygular', () {
    final zip = ZipEncoder().encode(Archive()
      ..add(ArchiveFile.bytes('big.json', bomb))
      ..add(ArchiveFile.bytes('ok.json', utf8.encode('{}'))));
    final archive = ZipDecoder().decodeBytes(zip);

    final ok = CappedOutputStream(maxBytes: cap);
    archive.findFile('ok.json')!.writeContent(ok);
    expect(utf8.decode(ok.getBytes()), '{}');

    expect(
        () => archive
            .findFile('big.json')!
            .writeContent(CappedOutputStream(maxBytes: cap)),
        throwsA(isA<InflateLimitException>()));
  });
}
