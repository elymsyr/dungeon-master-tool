// Applies the licence rules of `../licensing.dart` to the already-built packs
// without re-importing from Open5e (which would also pull upstream changes).
//
//   dart run tool/open5e_import/bin/relicense_packs.dart   (from flutter_app/)
//
// Then regenerate the catalog: dart run tool/catalog_publish/bin/build_catalog.dart
// ignore_for_file: avoid_print
import 'dart:convert';
import 'dart:io';

import '../licensing.dart';

const _dir = 'assets/open5e_packs';
const _packVersion = '2.2.0';

void main() {
  final oglText = File('assets/licenses/OGL-1.0a.txt').readAsStringSync();
  final manifestFile = File('$_dir/manifest.json');
  final manifest =
      jsonDecode(manifestFile.readAsStringSync()) as Map<String, dynamic>;
  for (final pack in (manifest['packs'] as List).cast<Map<String, dynamic>>()) {
    final file = File('$_dir/${pack['asset']}');
    final payload = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
    final meta = payload['metadata'] as Map<String, dynamic>;
    // The SRD packs are not published and need no change.
    if (meta['is_srd_overlap'] == true) continue;
    relicense(payload, oglText: oglText);
    meta['pack_version'] = _packVersion;
    file.writeAsStringSync(jsonEncode(payload));
    for (final key in const ['title', 'publisher', 'license']) {
      pack[key] = meta[key];
    }
    print('${pack['package_name']} → ${meta['title']} (${meta['license']})');
  }
  manifestFile.writeAsStringSync(
      const JsonEncoder.withIndent('  ').convert(manifest));
}
