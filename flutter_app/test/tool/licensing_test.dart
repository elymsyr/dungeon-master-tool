import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../tool/open5e_import/licensing.dart';

void main() {
  final oglText = File('assets/licenses/OGL-1.0a.txt').readAsStringSync();

  test('every §15 line is in the bundled OGL text', () {
    for (final line in [oglNotice, srd51Notice, ...section15.values]) {
      expect(oglText, contains(line));
    }
  });

  test('shipped packs are already compliant', () {
    final manifest = jsonDecode(
        File('assets/open5e_packs/manifest.json').readAsStringSync()) as Map;
    for (final pack in (manifest['packs'] as List).cast<Map>()) {
      if (pack['is_srd_overlap'] == true) continue;
      final payload = jsonDecode(
              File('assets/open5e_packs/${pack['asset']}').readAsStringSync())
          as Map<String, dynamic>;
      final before = jsonEncode(payload);
      relicense(payload, oglText: oglText);
      expect(jsonEncode(payload), before, reason: '${pack['asset']}');
      final meta = payload['metadata'] as Map;
      expect(pack['title'], meta['title']);
      if (meta['license'] == 'ogl-10a') {
        expect(meta['license_text'], oglText, reason: '${pack['asset']}');
      }
    }
  });
}
