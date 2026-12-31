import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../../domain/entities/audio/soundpack_catalog.dart';
import '../../domain/entities/audio/world_soundpad.dart';

/// Mağazadan inen paketlerin kaydı (`{soundpadRoot}/sources.json`) — bir sesin
/// DM'in kendi eklediği mi, mağazadan mı geldiği buradan okunur.
class InstalledPack {
  const InstalledPack({
    required this.id,
    this.author,
    this.files = const [],
    this.sizeBytes = 0,
    this.themeId,
    this.entryIds = const {},
  });

  final String id;
  final String? author;

  /// Soundpad köküne göre yollar.
  final List<String> files;
  final int sizeBytes;

  /// Tema paketiyse tema id'si; kütüphane paketiyse giriş id'leri.
  final String? themeId;
  final Set<String> entryIds;

  bool contains(WorldSoundKind kind, String soundId) =>
      kind == WorldSoundKind.theme
          ? themeId == soundId
          : entryIds.contains('${kind.name}:$soundId');

  factory InstalledPack.fromCatalog(SoundpackCatalogEntry e) {
    final theme = e.kind == SoundpackKind.theme;
    return InstalledPack(
      id: e.id,
      // Kütüphane paketlerinin katalogdaki "author" alanı bir ad değil, atıf
      // dosyasına yönlendirme ("See CREDITS.txt …"); yükleyen DMT'dir.
      author: e.author?.startsWith('See ') ?? false ? 'DMT' : e.author,
      files: [for (final f in e.files) theme ? '${e.id}/$f' : f],
      sizeBytes: e.sizeBytes,
      themeId: theme ? e.id : null,
      entryIds: {for (final x in e.entries) '${x.category}:${x.id}'},
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        if (author != null) 'author': author,
        'files': files,
        'size': sizeBytes,
        if (themeId != null) 'theme': themeId,
        if (entryIds.isNotEmpty) 'entries': entryIds.toList(),
      };

  static InstalledPack fromJson(Map<String, dynamic> j) => InstalledPack(
        id: j['id'] as String,
        author: j['author'] as String?,
        files: ((j['files'] as List?) ?? const []).whereType<String>().toList(),
        sizeBytes: (j['size'] as num?)?.toInt() ?? 0,
        themeId: j['theme'] as String?,
        entryIds:
            ((j['entries'] as List?) ?? const []).whereType<String>().toSet(),
      );

  /// Paketin dosyaları [root] altında katalogdakiyle aynı boyutta mı.
  Future<bool> matchesDisk(String root) async {
    if (sizeBytes <= 0 || files.isEmpty) return false;
    var total = 0;
    for (final f in files) {
      final file = File(p.join(root, f));
      if (!await file.exists()) return false;
      total += await file.length();
    }
    return total == sizeBytes;
  }
}

class SoundpadSources {
  static File _file(String root) => File(p.join(root, 'sources.json'));

  static Future<Map<String, InstalledPack>> load(String root) async {
    try {
      final file = _file(root);
      if (!await file.exists()) return {};
      final data = jsonDecode(await file.readAsString()) as Map;
      return {
        for (final e in (data['packs'] as List))
          (e as Map)['id'] as String:
              InstalledPack.fromJson(Map<String, dynamic>.from(e)),
      };
    } catch (e) {
      debugPrint('SoundpadSources.load: $e');
      return {};
    }
  }

  static Future<void> record(String root, InstalledPack pack) async {
    final all = await load(root)..[pack.id] = pack;
    await _file(root).writeAsString(
        jsonEncode({'packs': [for (final x in all.values) x.toJson()]}));
  }

  /// [kind]/[soundId] hangi mağaza paketinden? Kayıt yoksa (bu sürümden önce
  /// indirilen) [catalog] ile eşlenir. null = DM'in kendi sesi.
  static InstalledPack? packOf(
    Map<String, InstalledPack> installed,
    WorldSoundKind kind,
    String soundId, [
    List<SoundpackCatalogEntry> catalog = const [],
  ]) {
    for (final pack in installed.values) {
      if (pack.contains(kind, soundId)) return pack;
    }
    for (final entry in catalog) {
      final pack = InstalledPack.fromCatalog(entry);
      if (pack.contains(kind, soundId)) return pack;
    }
    return null;
  }
}
