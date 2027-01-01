import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/config/app_paths.dart';
import '../../core/config/supabase_config.dart';
import '../../data/database/database_provider.dart';
import '../../data/services/soundpad_sources.dart';
import '../../domain/entities/audio/audio_models.dart';
import '../../domain/entities/audio/soundpack_catalog.dart';
import '../../domain/entities/audio/world_soundpad.dart';
import '../../domain/entities/online/world_role.dart';
import '../../domain/value_objects/asset_ref.dart';
import '../services/asset_ref_resolver.dart';
import '../services/content_ref_index.dart';
import '../services/soundpad_share_service.dart';
import '../services/world_media_sync.dart';
import '../services/world_soundpad_service.dart';
import 'auth_provider.dart';
import 'campaign_provider.dart';
import 'cloud_push_provider.dart';
import 'online_worlds_provider.dart';
import 'role_provider.dart';
import 'soundpack_catalog_provider.dart';
import 'soundpad_provider.dart';

/// Oyuncu DM'den bu kadar süre haber almazsa susar (DM çökmüş olabilir).
const Duration _kStale = Duration(seconds: 60);

/// DM bir şey çalarken yayını bu aralıkla tazeler.
const Duration _kHeartbeat = Duration(seconds: 20);

/// Dünyadan inen resmi paketler — kullanıcının Soundpad'inden ayrı.
String get worldSoundCacheRoot => p.join(AppPaths.cacheDir, 'soundpad');

final soundpadShareServiceProvider = Provider<SoundpadShareService?>((ref) {
  if (!SupabaseConfig.isConfigured) return null;
  if (ref.watch(authProvider) == null) return null;
  return SoundpadShareService(Supabase.instance.client);
});

/// Dünyanın ses listesi (`world_settings`).
final worldSoundsProvider =
    StreamProvider.family<List<WorldSound>, String>((ref, worldId) {
  return ref
      .watch(appDatabaseProvider)
      .worldSettingsDao
      .watch(worldId)
      .map((row) {
    try {
      final decoded = jsonDecode(row?.settingsJson ?? '{}');
      return decoded is Map
          ? WorldSound.listFromJson(decoded[kWorldSoundpadKey])
          : const <WorldSound>[];
    } catch (_) {
      return const <WorldSound>[];
    }
  });
});

/// Bu cihazdaki (dünyadan inmeyen) sesler.
final localSoundsProvider = Provider<List<LocalSound>>((ref) {
  return LocalSound.from(
    ref.watch(soundpadThemesProvider).valueOrNull ?? const {},
    ref.watch(soundpadLibraryProvider).valueOrNull ?? const SoundpadLibrary(),
  );
});

final installedPacksProvider = FutureProvider<Map<String, InstalledPack>>((ref) {
  // İndirme bittiğinde temalar/kütüphane tazelenir; kayıt da onlarla.
  ref.watch(soundpadThemesProvider);
  ref.watch(soundpadLibraryProvider);
  return SoundpadSources.load(ref.watch(soundpadRootProvider));
});

/// Yerel sesin mağaza paketi (null = kullanıcının kendi eklediği).
final soundSourceProvider = Provider.family<InstalledPack?, String>((ref, key) {
  final i = key.indexOf(':');
  final kind = WorldSoundKind.values.byName(key.substring(0, i));
  return SoundpadSources.packOf(
    ref.watch(installedPacksProvider).valueOrNull ?? const {},
    kind,
    key.substring(i + 1),
    ref.watch(soundpackCatalogProvider).valueOrNull ?? const [],
  );
});

/// Dünya sesi ekleme/yükleme ilerlemesi ("Yükleniyor 3/12").
final worldSoundUploadProvider =
    StateProvider<({int done, int total})?>((_) => null);

/// Yükleme bittikçe artar; DM oturumu listeyi yeniden yayınlar, oyuncu
/// eksikleri o anda indirir.
final worldSoundUploadedProvider = StateProvider<int>((_) => 0);

/// Kota doldu — ses dünyaya eklenmedi.
class WorldSoundQuotaException implements Exception {
  const WorldSoundQuotaException();
}

class WorldSoundActions {
  WorldSoundActions(this._ref);
  final Ref _ref;

  Future<List<WorldSound>> _read(String worldId) async {
    final row =
        await _ref.read(appDatabaseProvider).worldSettingsDao.get(worldId);
    final decoded = jsonDecode(row?.settingsJson ?? '{}');
    return decoded is Map
        ? WorldSound.listFromJson(decoded[kWorldSoundpadKey])
        : const [];
  }

  Future<void> _write(String worldId, List<WorldSound> sounds) async {
    final json = [for (final s in sounds) s.toJson()];
    // Açık dünyanın bellekteki kopyası da güncellenir, yoksa sonraki kayıt
    // eski listeyi geri yazar.
    if (_ref.read(activeCampaignProvider) == worldId) {
      _ref.read(activeCampaignProvider.notifier).data?[kWorldSoundpadKey] = json;
    }
    await _ref
        .read(campaignRepositoryProvider)
        .saveSettingsPatch(worldId, {kWorldSoundpadKey: json});
  }

  Future<List<SoundpackCatalogEntry>> _catalog() async {
    try {
      return await _ref.read(soundpackCatalogProvider.future);
    } catch (_) {
      return const []; // çevrimdışı
    }
  }

  Future<void> _adding = Future.value();

  /// Sesi dünyaya ekler; dünya online ise dosyalarını hemen yükler.
  /// Sırayla: iki ekleme aynı listeyi ezmesin.
  Future<void> add(String worldId, LocalSound local) {
    final next = _adding.then((_) => _add(worldId, local));
    _adding = next.catchError((Object _) {});
    return next;
  }

  Future<void> _add(String worldId, LocalSound local) async {
    final root = _ref.read(soundpadRootProvider);
    final catalog = await _catalog();
    final installed = await SoundpadSources.load(root);
    final pack =
        SoundpadSources.packOf(installed, local.kind, local.id, catalog);
    // Resmi sayılması için dosyalar katalogdakiyle aynı olmalı.
    var official = false;
    if (pack != null) {
      final current = catalog.where((e) => e.id == pack.id).firstOrNull;
      official = await (current == null
              ? pack
              : InstalledPack.fromCatalog(current))
          .matchesDisk(root);
    }
    final index = _ref.read(contentRefIndexProvider);
    final sound = await buildWorldSound(
      local,
      refFor: index.refFor,
      official: official ? pack : null,
      author: pack?.author,
    );
    final sounds = [
      for (final s in await _read(worldId))
        if (s.key != sound.key) s,
      sound,
    ];
    await _write(worldId, sounds);
    if (sound.isOfficial) return;
    if (!_ref.read(onlineWorldIdsProvider).contains(worldId)) return;
    try {
      await _ref.read(cloudPushPumpProvider).syncWorldMedia(
            worldId,
            onProgress: (done, total) => _ref
                .read(worldSoundUploadProvider.notifier)
                .state = (done: done, total: total),
          );
      _ref.read(worldSoundUploadedProvider.notifier).state++;
    } on WorldMediaQuotaException {
      await _write(worldId,
          [for (final s in await _read(worldId)) if (s.key != sound.key) s]);
      throw const WorldSoundQuotaException();
    } catch (e) {
      // Ağ: liste yazıldı, yükleme arka planda yeniden denenir.
      debugPrint('WorldSoundActions.add: yükleme: $e');
    } finally {
      _ref.read(worldSoundUploadProvider.notifier).state = null;
    }
  }

  Future<void> remove(String worldId, String key) async {
    await _write(worldId,
        [for (final s in await _read(worldId)) if (s.key != key) s]);
  }

  /// [key]'i listesinde taşıyan dünyalar — cihazdan silerken uyarı için.
  Future<List<String>> worldsUsing(String key) async {
    final db = _ref.read(appDatabaseProvider);
    final out = <String>[];
    for (final w in await db.worldsDao.getAll()) {
      if ((await _read(w.id)).any((s) => s.key == key)) out.add(w.id);
    }
    return out;
  }

  /// Cihazdan silinen sesi onu kullanan dünyalardan da çıkarır. Açık olmayan
  /// online dünyaların oyuncu satırı da burada güncellenir.
  Future<void> removeEverywhere(String key) async {
    final share = _ref.read(soundpadShareServiceProvider);
    for (final worldId in await worldsUsing(key)) {
      await remove(worldId, key);
      if (share == null ||
          !_ref.read(onlineWorldIdsProvider).contains(worldId)) {
        continue;
      }
      try {
        await share.publish(worldId, sounds: await _read(worldId));
      } catch (e) {
        debugPrint('WorldSoundActions.removeEverywhere: $e');
      }
    }
  }
}

final worldSoundActionsProvider =
    Provider<WorldSoundActions>(WorldSoundActions.new);

/// Oyuncunun indirme durumu.
class WorldSoundDownload {
  const WorldSoundDownload({
    this.done = 0,
    this.total = 0,
    this.bytes = 0,
    this.running = false,
    this.skipped = false,
    this.missing = 0,
  });

  final int done;
  final int total;
  final int bytes;
  final bool running;

  /// "Şimdi değil" dendi.
  final bool skipped;
  final int missing;
}

final worldSoundDownloadProvider =
    StateProvider<WorldSoundDownload>((_) => const WorldSoundDownload());

/// "Şimdi değil" / "İndir".
final worldSoundSkipProvider = StateProvider<bool>((_) => false);

/// Açık online dünyanın ortak Soundpad oturumu. DM ve oyuncu ekranları
/// `ref.watch` eder; ekran kapanınca oturum biter.
final soundpadSessionProvider = Provider.autoDispose<void>((ref) {
  final worldId = ref.watch(activeCampaignProvider);
  final role = ref.watch(currentWorldRoleProvider).valueOrNull;
  if (worldId == null || role == null) return;
  if (role == WorldRole.player) {
    final share = ref.watch(soundpadShareServiceProvider);
    if (share == null) return;
    final session = _PlayerSession(ref, share, worldId)..start();
    ref.onDispose(session.dispose);
  } else {
    final share = ref.watch(soundpadShareServiceProvider);
    final online = ref.watch(
        onlineWorldIdsProvider.select((ids) => ids.contains(worldId)));
    final session = _DmSession(ref,
        role == WorldRole.dm && online ? share : null, worldId)
      ..start();
    ref.onDispose(session.dispose);
  }
});

Future<String?> Function(String) _refResolver(Ref ref) {
  final resolver = ref.read(assetRefResolverProvider);
  return (raw) async => (await resolver.resolve(AssetRef(raw)))?.path;
}

Future<bool> _downloadPack(Ref ref, String packId, String root) async {
  final catalog = await ref.read(soundpackCatalogProvider.future);
  final entry = catalog.where((e) => e.id == packId).firstOrNull;
  if (entry == null) return false;
  final (ok, _) = await ref
      .read(soundpackCatalogServiceProvider)
      .downloadPack(entry, root);
  return ok;
}

/// Dünya seslerini notifier'ın hemen göreceği şekilde koyar.
void _setExtras(Ref ref, ResolvedWorldSounds r, {required bool preferWorld}) {
  ref.read(worldSoundExtrasProvider.notifier).state = WorldSoundExtras(
    themes: r.themes,
    library: r.library,
    preferWorld: preferWorld,
  );
  final notifier = ref.read(soundpadStateProvider.notifier);
  final themes = ref.read(soundpadMergedThemesProvider).valueOrNull;
  final library = ref.read(soundpadMergedLibraryProvider).valueOrNull;
  if (themes != null) notifier.setThemes(themes);
  if (library != null) notifier.setLibrary(library);
}

/// DM: liste ve çalma durumunu yayınlar; başka cihazda eklenmiş sesleri
/// indirir. [_share] null = dünya offline, yalnız indirme kısmı.
class _DmSession {
  _DmSession(this._ref, this._share, this._worldId);

  final Ref _ref;
  final SoundpadShareService? _share;
  final String _worldId;

  Timer? _heartbeat;
  List<WorldSound>? _sounds;
  String? _sentPlayback;
  bool _sending = false;
  bool _dirty = false;
  bool _disposed = false;

  void start() {
    _ref.listen(worldSoundsProvider(_worldId), (_, next) {
      final sounds = next.valueOrNull;
      if (sounds == null) return;
      final first = _sounds == null;
      _sounds = sounds;
      // İkinci cihazda liste henüz inmemiş olabilir: açılışta boş listeyi
      // yayınlayıp oyuncuların sesini silme.
      if (!first || sounds.isNotEmpty) _publishSounds();
      _resolveOwnDevice(sounds);
    }, fireImmediately: true);
    if (_share == null) return;
    _ref.listen(worldSoundUploadedProvider, (_, _) => _publishSounds());
    _ref.listen(soundpadStateProvider, (_, _) => _publishPlayback(),
        fireImmediately: true);
    _heartbeat = Timer.periodic(_kHeartbeat, (_) {
      if (_ref.read(soundpadStateProvider).playback.isSilent) return;
      _sentPlayback = null;
      _publishPlayback();
    });
  }

  /// DM'in ikinci cihazı: listede olup burada olmayan sesler.
  Future<void> _resolveOwnDevice(List<WorldSound> sounds) async {
    await _ref.read(soundpadThemesProvider.future);
    await _ref.read(soundpadLibraryProvider.future);
    if (_disposed) return;
    final here = {for (final s in _ref.read(localSoundsProvider)) s.key};
    final absent = [for (final s in sounds) if (!here.contains(s.key)) s];
    final resolved = await resolveWorldSounds(
      absent,
      localRoot: _ref.read(soundpadRootProvider),
      cacheRoot: worldSoundCacheRoot,
      resolveRef: _refResolver(_ref),
      downloadPack: (id, root) => _downloadPack(_ref, id, root),
    );
    if (_disposed) return;
    _setExtras(_ref, resolved, preferWorld: false);
  }

  Future<void> _publishSounds() async {
    final sounds = _sounds;
    if (_share == null || sounds == null) return;
    try {
      await _share.publish(_worldId, sounds: sounds);
    } catch (e) {
      debugPrint('Soundpad yayını (liste): $e');
    }
  }

  /// Tek istek uçar; arada değişen son hal ardından gider.
  Future<void> _publishPlayback() async {
    if (_sending) {
      _dirty = true;
      return;
    }
    _sending = true;
    try {
      do {
        _dirty = false;
        if (_disposed) return;
        final playback = _ref.read(soundpadStateProvider).playback;
        final encoded = jsonEncode(playback.toJson());
        if (encoded == _sentPlayback) continue;
        await _share!.publish(_worldId, playback: playback);
        _sentPlayback = encoded;
      } while (_dirty);
    } catch (e) {
      debugPrint('Soundpad yayını: $e');
    } finally {
      _sending = false;
    }
  }

  void dispose() {
    _disposed = true;
    _heartbeat?.cancel();
    // DM dünyadan çıktı: oyuncularda ses dursun.
    unawaited(_share
            ?.publish(_worldId, playback: const SoundPlayback())
            .catchError((Object e) => debugPrint('Soundpad kapanış: $e')) ??
        Future<void>.value());
  }
}

/// Oyuncu: listeyi indirir, DM'de çalanı uygular.
class _PlayerSession {
  _PlayerSession(this._ref, this._share, this._worldId);

  final Ref _ref;
  final SoundpadShareService _share;
  final String _worldId;

  Future<void> Function()? _close;
  Timer? _watchdog;
  Timer? _retry;
  int _attempt = 0;
  List<WorldSound> _sounds = const [];
  String _soundsJson = '';
  SoundPlayback _playback = const SoundPlayback();
  Future<void> _resolving = Future.value();
  bool _disposed = false;

  void start() {
    _close = _share.watch(
      _worldId,
      onRow: (share) => _apply(share, playSfx: true),
      onSubscribed: _fetch,
    );
    _ref.listen(worldSoundSkipProvider, (_, skip) {
      if (!skip) _resolve();
    });
    _ref.listen(soundpadThemesProvider, (_, _) {});
    _fetch();
  }

  Future<void> _fetch() async {
    try {
      final share = await _share.fetch(_worldId);
      if (_disposed || share == null) return;
      _apply(share, playSfx: false);
    } catch (e) {
      debugPrint('Soundpad okunamadı: $e');
    }
  }

  void _apply(SoundpadShare share, {required bool playSfx}) {
    if (_disposed) return;
    final json = jsonEncode([for (final s in share.sounds) s.toJson()]);
    final changed = json != _soundsJson;
    _soundsJson = json;
    _sounds = share.sounds;
    final stale = share.age >= _kStale;
    _playback = stale ? const SoundPlayback() : share.playback;
    _watchdog?.cancel();
    if (!_playback.isSilent) {
      _watchdog = Timer(_kStale - share.age, () {
        _playback = const SoundPlayback();
        _play(playSfx: false);
      });
    }
    _play(playSfx: playSfx);
    if (changed) {
      _attempt = 0;
      _resolve();
    }
  }

  void _play({required bool playSfx}) {
    if (_disposed) return;
    unawaited(_ref
        .read(soundpadStateProvider.notifier)
        .applyPlayback(_playback, playSfx: playSfx));
  }

  void _resolve() {
    _resolving = _resolving.then((_) => _resolveNow()).catchError((Object e) {
      debugPrint('Soundpad indirme: $e');
    });
  }

  Future<void> _resolveNow() async {
    if (_disposed) return;
    _retry?.cancel();
    final sounds = _sounds;
    var skipped = _ref.read(worldSoundSkipProvider);
    await _ref.read(soundpadThemesProvider.future);
    await _ref.read(soundpadLibraryProvider.future);

    var bytes = sounds.fold(0, (sum, s) => sum + s.bytes);
    try {
      final catalog = await _ref.read(soundpackCatalogProvider.future);
      final packs = {for (final s in sounds) ?s.packId};
      for (final e in catalog) {
        if (packs.contains(e.id)) bytes += e.sizeBytes;
      }
    } catch (_) {}
    if (_disposed) return;

    void report(int done, {bool running = true, int missing = 0}) {
      if (_disposed) return;
      _ref.read(worldSoundDownloadProvider.notifier).state =
          WorldSoundDownload(
        done: done,
        total: sounds.length,
        bytes: bytes,
        running: running,
        skipped: skipped,
        missing: missing,
      );
    }

    // "Şimdi değil" indirme sürerken de basılabilir.
    bool skip() => skipped = _disposed || _ref.read(worldSoundSkipProvider);

    final resolve = _refResolver(_ref);
    final resolved = await resolveWorldSounds(
      sounds,
      localRoot: _ref.read(soundpadRootProvider),
      cacheRoot: worldSoundCacheRoot,
      resolveRef: (raw) async => skip() ? null : resolve(raw),
      downloadPack: (id, root) async =>
          !skip() && await _downloadPack(_ref, id, root),
      onProgress: (done, _) => report(done),
    );
    if (_disposed) return;
    _setExtras(_ref, resolved, preferWorld: true);
    skip();
    report(sounds.length,
        running: false, missing: resolved.missing.length);
    // İndirme bitince o an çalana katılır; kaçan efekt çalınmaz.
    _play(playSfx: false);
    if (resolved.missing.isNotEmpty && !skipped) {
      _retry = Timer(mediaRetryDelay(_attempt++), _resolve);
    }
  }

  void dispose() {
    _disposed = true;
    _watchdog?.cancel();
    _retry?.cancel();
    final close = _close;
    if (close != null) unawaited(close());
    // Dünya sesleri ve ilerleme bu dünyaya ait. Provider'lar build sırasında
    // değiştirilemez, bir sonraki tura bırakılır.
    final extras = _ref.read(worldSoundExtrasProvider.notifier);
    final download = _ref.read(worldSoundDownloadProvider.notifier);
    final skip = _ref.read(worldSoundSkipProvider.notifier);
    Future(() {
      if (extras.mounted) extras.state = const WorldSoundExtras();
      if (download.mounted) download.state = const WorldSoundDownload();
      if (skip.mounted) skip.state = false;
    });
  }
}
