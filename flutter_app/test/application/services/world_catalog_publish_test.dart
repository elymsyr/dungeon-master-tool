// The bundled-world → official-catalog contract, checked against a synthetic
// world written to a temp directory (the repo ships no third-party adventure).
//
// This is the gate on the parts that are silent when they break: an adventure
// PDF accidentally uploaded to our bucket, or a world entry the app parses into
// an empty download.
import 'dart:convert';
import 'dart:io';

import 'package:dungeon_master_tool/domain/entities/catalog/catalog_entry.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../tool/catalog_publish/world_payload.dart';

const _manifest = <String, dynamic>{
  'slug': 'test-world',
  'title': 'Test World',
  'files': {
    'cover': 'media/Title.webp',
    'maps': ['media/Maps/A.webp', 'media/Maps/B.webp'],
    'tokens': {'goblin': 'media/Tokens/Goblin.webp'},
    'again': 'media/Title.webp',
    'adventure_pdf': 'Adventure.pdf',
    'pdf_url': 'https://example.com/adventure.pdf',
  },
};

Map<String, dynamic> _json(String path) =>
    jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>;

void main() {
  late Directory dir;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('dmt_world_');
    File('${dir.path}/manifest.json').writeAsStringSync(jsonEncode(_manifest));
    File('${dir.path}/world-blueprint.json')
        .writeAsStringSync(jsonEncode({'categories': <String, dynamic>{}}));
  });

  tearDown(() => dir.deleteSync(recursive: true));

  test('worldMediaPaths collects each media leaf once, drops PDF and link', () {
    expect(worldMediaPaths(_manifest['files']), [
      'media/Title.webp',
      'media/Maps/A.webp',
      'media/Maps/B.webp',
      'media/Tokens/Goblin.webp',
    ]);
  });

  group('buildWorldEnvelope', () {
    test('carries the manifest and the blueprint that exists', () {
      final envelope = buildWorldEnvelope(dir.path);
      expect(envelope.keys, ['manifest', 'world_blueprint']);
      expect((envelope['manifest'] as Map)['slug'], 'test-world');
    });

    test('encodes to gzip that round-trips', () {
      final bytes = encodeWorldEnvelope(buildWorldEnvelope(dir.path));
      final back = jsonDecode(utf8.decode(gzip.decode(bytes))) as Map;
      expect((back['manifest'] as Map)['title'], 'Test World');
    });

    test('throws rather than publishing a world with no manifest', () {
      File('${dir.path}/manifest.json').deleteSync();
      expect(() => buildWorldEnvelope(dir.path), throwsStateError);
    });
  });

  group('CatalogEntry', () {
    final world = CatalogEntry.fromJson(const {
      'item_type': 'world',
      'slug': 'test-world',
      'size_bytes': 10,
      'cover_image': 'media/Title.webp',
      'media': [
        {
          'rel': 'media/Title.webp',
          'r2_key': 'world-media/test-world@1.0.0/media/Title.webp',
          'size_bytes': 5,
        },
      ],
      'external_files': [
        {'rel': 'Adventure.pdf', 'url': 'https://example.com/adventure.pdf'},
      ],
    });

    test('downloadBytes counts payload + media but not the external PDF', () {
      expect(world.downloadBytes, 15);
      expect(world.externalFiles.single.url, startsWith('https://'));
      expect(world.media.map((m) => m.rel), contains(world.coverImage));
    });

    test('package entries are unaffected by the new fields', () {
      final entries =
          _json('assets/first_party/manifest.json')['entries'] as List;
      final pkg = entries
          .cast<Map>()
          .map((m) => CatalogEntry.fromJson(m.cast<String, dynamic>()))
          .firstWhere((e) => e.itemType == 'package');
      expect(pkg.media, isEmpty);
      expect(pkg.externalFiles, isEmpty);
      expect(pkg.bundledDir, isEmpty);
      // Dünya alanları paketlere sızmamalı; kart görselleri ise bilerek
      // boyuta dahil (v15.3.0).
      expect(pkg.downloadBytes, pkg.sizeBytes + pkg.artBytes);
    });
  });
}
