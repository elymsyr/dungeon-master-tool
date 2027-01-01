import 'dart:io';

import 'package:flutter/foundation.dart';

import '../../data/services/soundpad_loader.dart';
import '../../data/services/soundpad_sources.dart';
import '../../domain/entities/audio/audio_models.dart';
import '../../domain/entities/audio/world_soundpad.dart';
import '../../domain/value_objects/media_kind.dart';

/// Bu cihazdaki bir ses: Soundpad temasi, ortam sesi ya da efekt.
class LocalSound {
  const LocalSound({
    required this.kind,
    required this.id,
    required this.name,
    this.files = const [],
    this.states = const {},
  });

  final WorldSoundKind kind;
  final String id;
  final String name;
  final List<String> files;

  /// Tema: durum → katman → dosya yolu.
  final Map<String, Map<String, String>> states;

  String get key => '${kind.name}:$id';

  Iterable<String> get paths => [
        ...files,
        for (final tracks in states.values) ...tracks.values,
      ];

  static List<LocalSound> from(
    Map<String, SoundpadTheme> themes,
    SoundpadLibrary library,
  ) =>
      [
        for (final t in themes.values)
          LocalSound(
            kind: WorldSoundKind.theme,
            id: t.id,
            name: t.name.isEmpty ? t.id : t.name,
            states: {
              for (final s in t.states.entries)
                s.key: {
                  for (final track in s.value.tracks.entries)
                    if (track.value.sequence.isNotEmpty)
                      track.key: track.value.sequence.first.filePath,
                },
            },
          ),
        for (final a in library.ambience)
          LocalSound(
              kind: WorldSoundKind.ambience,
              id: a.id,
              name: a.name,
              files: a.files),
        for (final s in library.sfx)
          LocalSound(
              kind: WorldSoundKind.sfx,
              id: s.id,
              name: s.name,
              files: s.files),
      ];

  Future<int> sizeInBytes() async {
    var total = 0;
    for (final path in paths.toSet()) {
      final file = File(path);
      if (await file.exists()) total += await file.length();
    }
    return total;
  }
}

/// Dosya dünya medyasının tek dosya sınırını aşıyor.
class WorldSoundTooLargeException implements Exception {
  const WorldSoundTooLargeException(this.path);
  final String path;
}

/// Dosya okunamadı ya da uygulamanın klasörleri dışında.
class WorldSoundUnreadableException implements Exception {
  const WorldSoundUnreadableException(this.path);
  final String path;
}

/// Bir yerel sesi dünya listesinin öğesine çevirir. [official] doluysa dosya
/// yüklenmez, oyuncu paketi katalogdan indirir; değilse her dosya
/// `dmt-content://` ref'ine döner ([refFor] eşlemeyi de kaydeder, yükleme
/// baytları oradan bulur).
Future<WorldSound> buildWorldSound(
  LocalSound local, {
  required Future<String?> Function(String path) refFor,
  InstalledPack? official,
  String? author,
}) async {
  if (official != null) {
    return WorldSound(
      id: local.id,
      kind: local.kind,
      name: local.name,
      packId: official.id,
      author: official.author,
    );
  }
  final refs = <String, String>{};
  var bytes = 0;
  for (final path in local.paths) {
    if (refs.containsKey(path)) continue;
    final file = File(path);
    if (!await file.exists()) throw WorldSoundUnreadableException(path);
    final size = await file.length();
    if (size > MediaKind.worldAudio.maxBytes) {
      throw WorldSoundTooLargeException(path);
    }
    final ref = await refFor(path);
    if (ref == null) throw WorldSoundUnreadableException(path);
    refs[path] = ref;
    bytes += size;
  }
  return WorldSound(
    id: local.id,
    kind: local.kind,
    name: local.name,
    author: author,
    files: [for (final p in local.files) refs[p]!],
    states: {
      for (final s in local.states.entries)
        s.key: {for (final t in s.value.entries) t.key: refs[t.value]!},
    },
    bytes: bytes,
  );
}

/// Bu cihazda çalınmaya hazır dünya sesleri.
class ResolvedWorldSounds {
  const ResolvedWorldSounds({
    this.themes = const {},
    this.library = const SoundpadLibrary(),
    this.missing = const [],
  });

  final Map<String, SoundpadTheme> themes;
  final SoundpadLibrary library;

  /// Henüz bu cihazda olmayan (indirilemeyen) sesler.
  final List<WorldSound> missing;
}

/// Dünya listesini yerel dosyalara çözer, eksikleri indirir.
///
/// Resmi paket önce [localRoot]'ta (kullanıcının kendi Soundpad'i), yoksa
/// [cacheRoot]'ta aranır; hiçbirinde yoksa [downloadPack] onu [cacheRoot]'a
/// indirir — indirilenler kullanıcının Soundpad listesine karışmaz. Kendi
/// sesleri [resolveRef] ile (yerel dosya ya da dünya medyası) çözülür.
/// [download] false ise ağa hiç çıkılmaz.
Future<ResolvedWorldSounds> resolveWorldSounds(
  List<WorldSound> sounds, {
  required String localRoot,
  required String cacheRoot,
  required Future<String?> Function(String ref) resolveRef,
  required Future<bool> Function(String packId, String root) downloadPack,
  bool download = true,
  void Function(int done, int total)? onProgress,
}) async {
  final themes = <String, SoundpadTheme>{};
  final ambience = <AmbienceEntry>[];
  final sfx = <SfxEntry>[];
  final missing = <WorldSound>[];

  final roots = [localRoot, cacheRoot];
  final loaded =
      <String, ({Map<String, SoundpadTheme> themes, SoundpadLibrary lib})>{};
  Future<bool> takeFromRoot(WorldSound s, String root) async {
    final data = loaded[root] ??= (
      themes: await SoundpadLoader.loadAllThemes(root),
      lib: await SoundpadLoader.loadGlobalLibrary(root),
    );
    switch (s.kind) {
      case WorldSoundKind.theme:
        final t = data.themes[s.id];
        if (t == null) return false;
        for (final state in t.states.values) {
          for (final track in state.tracks.values) {
            for (final node in track.sequence) {
              if (!await File(node.filePath).exists()) return false;
            }
          }
        }
        themes[s.id] = t;
        return true;
      case WorldSoundKind.ambience:
        final a = data.lib.ambience.where((e) => e.id == s.id).firstOrNull;
        if (a == null || a.files.isEmpty) return false;
        ambience.add(a);
        return true;
      case WorldSoundKind.sfx:
        final x = data.lib.sfx.where((e) => e.id == s.id).firstOrNull;
        if (x == null || x.files.isEmpty) return false;
        sfx.add(x);
        return true;
    }
  }

  final failedPacks = <String>{};
  Future<bool> official(WorldSound s) async {
    for (final root in roots) {
      if (await takeFromRoot(s, root)) return true;
    }
    final packId = s.packId!;
    if (!download || failedPacks.contains(packId)) return false;
    var ok = false;
    try {
      ok = await downloadPack(packId, cacheRoot);
    } catch (e) {
      debugPrint('resolveWorldSounds: paket $packId: $e');
    }
    if (!ok) {
      failedPacks.add(packId);
      return false;
    }
    loaded.remove(cacheRoot);
    return takeFromRoot(s, cacheRoot);
  }

  Future<bool> own(WorldSound s) async {
    final paths = <String, String>{};
    for (final ref in s.refs.toSet()) {
      final path = await resolveRef(ref);
      if (path == null) return false;
      paths[ref] = path;
    }
    if (paths.isEmpty) return false;
    switch (s.kind) {
      case WorldSoundKind.theme:
        themes[s.id] = SoundpadTheme(
          id: s.id,
          name: s.name,
          states: {
            for (final st in s.states.entries)
              st.key: MusicState(name: st.key, tracks: {
                for (final t in st.value.entries)
                  t.key: MusicTrack(
                      name: t.key,
                      sequence: [LoopNode(filePath: paths[t.value]!)]),
              }),
          },
        );
      case WorldSoundKind.ambience:
        ambience.add(AmbienceEntry(
            id: s.id,
            name: s.name,
            files: [for (final r in s.files) paths[r]!]));
      case WorldSoundKind.sfx:
        sfx.add(SfxEntry(
            id: s.id,
            name: s.name,
            files: [for (final r in s.files) paths[r]!]));
    }
    return true;
  }

  for (var i = 0; i < sounds.length; i++) {
    final s = sounds[i];
    onProgress?.call(i, sounds.length);
    if (!await (s.isOfficial ? official(s) : own(s))) missing.add(s);
  }
  onProgress?.call(sounds.length, sounds.length);

  return ResolvedWorldSounds(
    themes: themes,
    library: SoundpadLibrary(ambience: ambience, sfx: sfx),
    missing: missing,
  );
}
