import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

/// Kullanıcının kendi seslerine verdiği açıklama ve kapak.
class SoundMeta {
  const SoundMeta({this.description = '', this.cover});

  final String description;

  /// Soundpad köküne göre yol.
  final String? cover;
}

/// `{soundpadRoot}/meta.json`, anahtar `LocalSound.key`. Ses dosyalarının
/// yaml biçimine dokunmamak için ayrı durur.
class SoundpadMetaStore {
  static File _file(String root) => File(p.join(root, 'meta.json'));

  static Future<Map<String, SoundMeta>> load(String root) async {
    try {
      final file = _file(root);
      if (!await file.exists()) return {};
      final data = jsonDecode(await file.readAsString()) as Map;
      return {
        for (final e in data.entries)
          e.key as String: SoundMeta(
            description: (e.value as Map)['description'] as String? ?? '',
            cover: (e.value as Map)['cover'] as String?,
          ),
      };
    } catch (e) {
      debugPrint('SoundpadMetaStore.load: $e');
      return {};
    }
  }

  /// [coverSource] yeni seçilen görselin yolu; null ise eski kapak kalır,
  /// [removeCover] ise silinir.
  static Future<void> save(
    String root,
    String key, {
    String description = '',
    String? coverSource,
    bool removeCover = false,
  }) async {
    final all = await load(root);
    var cover = all[key]?.cover;
    if (coverSource != null || removeCover) {
      await _deleteCover(root, cover);
      cover = null;
    }
    if (coverSource != null) {
      // Zaman damgası: aynı adla yazılan görsel önbellekten eski görünmesin.
      cover = 'covers/${key.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_')}_'
          '${DateTime.now().millisecondsSinceEpoch}'
          '${p.extension(coverSource).toLowerCase()}';
      final target = File(p.join(root, cover));
      await target.parent.create(recursive: true);
      await File(coverSource).copy(target.path);
    }
    if (description.isEmpty && cover == null) {
      all.remove(key);
    } else {
      all[key] = SoundMeta(description: description, cover: cover);
    }
    await _write(root, all);
  }

  static Future<void> remove(String root, String key) async {
    final all = await load(root);
    final old = all.remove(key);
    if (old == null) return;
    await _deleteCover(root, old.cover);
    await _write(root, all);
  }

  static Future<void> _deleteCover(String root, String? cover) async {
    if (cover == null) return;
    final file = File(p.join(root, cover));
    if (await file.exists()) await file.delete();
  }

  static Future<void> _write(String root, Map<String, SoundMeta> all) async {
    await Directory(root).create(recursive: true);
    await _file(root).writeAsString(jsonEncode({
      for (final e in all.entries)
        e.key: {
          if (e.value.description.isNotEmpty)
            'description': e.value.description,
          if (e.value.cover != null) 'cover': e.value.cover,
        },
    }));
  }
}
