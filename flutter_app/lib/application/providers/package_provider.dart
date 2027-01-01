import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/deep_copy.dart';
import '../../data/database/database_provider.dart';
import '../../data/repositories/package_repository_impl.dart';
import '../../domain/entities/package_info.dart';
import '../../domain/entities/schema/world_schema.dart';
import '../../domain/entities/schema/world_schema_hash.dart';
import '../../domain/repositories/package_repository.dart';
import '../services/entity_media_cleanup_service.dart';
import '../services/marketplace_cleanup_service.dart';
import '../services/marketplace_cover_sync_service.dart';
import '../services/bundled_packs_bootstrap.dart';
import '../services/pending_write_buffer.dart';
import '../services/srd_core_package_bootstrap.dart';
import 'auth_provider.dart';
import 'campaign_provider.dart' show campaignRevisionProvider;
import 'cloud_push_provider.dart' show cloudPushServiceProvider;
import 'ui_state_provider.dart';

final packageRepositoryProvider = Provider<PackageRepository>(
  (ref) => PackageRepositoryImpl(ref.watch(appDatabaseProvider)),
);

/// Built-in SRD content pack auto-install gate. Runs once per app session;
/// materialises the hand-authored SRD 5.2.1 pack as a real Packages row so
/// the Packages tab can list it like any user package.
final srdCorePackageBootstrapProvider = FutureProvider<void>((ref) async {
  final db = ref.watch(appDatabaseProvider);
  await SrdCorePackageBootstrap(db).ensureInstalled();
});

/// Debug-only: keep the bundled Open5e packs present + fresh in the local DB
/// without depending on the admin "Install asset packs" toggle. Content-hash
/// gated so a warm start is ~22 cheap no-op checks; a regen re-installs only
/// the changed packs. No-op in release (BB-1: packs aren't on disk there — the
/// R2 catalog is the delivery channel) — guarded so it never probes for absent
/// assets.
final bundledPacksBootstrapProvider = FutureProvider<void>((ref) async {
  if (!kDebugMode) return;
  // Respect the admin "Install asset packs" toggle. Previously this ran on
  // every debug launch regardless, so toggling the switch OFF didn't stick —
  // the next launch silently re-installed the bundled Open5e packs and they
  // reappeared in the package list. Gate on the flag so OFF means OFF; the
  // admin toggle's `uninstallAll()` clears existing rows and they now stay
  // gone. Watching the flag also refreshes the list the moment it flips.
  final showAssetsPacks =
      ref.watch(uiStateProvider.select((s) => s.showAssetsPacks));
  if (!showAssetsPacks) return;
  final db = ref.watch(appDatabaseProvider);
  final repo = ref.watch(packageRepositoryProvider);
  await BundledPacksBootstrap(db, repo).ensureInstalled();
});

/// Otomatik SRD pack live-link auto-apply kaldırıldı (manuel save/sync
/// modeli). Provider mevcut callsite'ları break etmesin diye no-op olarak
/// duruyor; kullanıcı paketleri açıkça apply etmek isterse hub'da ayrı bir
/// aksiyon eklenecek (out of scope).
final activeCampaignSyncProvider = FutureProvider<int>((ref) async {
  return 0;
});

/// Paket listesi — hub ekranında gösterim için.
/// SRD content pack startup'ta install edilir, sonra listing fetch edilir.
final packageListProvider = FutureProvider<List<PackageInfo>>((ref) async {
  await ref.watch(srdCorePackageBootstrapProvider.future);
  await ref.watch(bundledPacksBootstrapProvider.future);
  return ref.watch(packageRepositoryProvider).getPackageInfoList();
});

/// Per-package metadata lookup — cover / description / tags için.
final packageMetadataProvider =
    FutureProvider.family<Map<String, dynamic>, String>((ref, packageName) async {
  try {
    return await ref.read(packageRepositoryProvider).loadMetadata(packageName);
  } catch (_) {
    return <String, dynamic>{};
  }
});

/// Package metadata writer — sadece metadata'yı değiştirir.
Future<void> updatePackageMetadata(
  WidgetRef ref,
  String packageName,
  Map<String, dynamic> newMetadata,
) async {
  final repo = ref.read(packageRepositoryProvider);
  final data = await repo.load(packageName);
  // Kapak değiştirildiyse eski cloud resmini silmek için eski ref'i
  // overwrite'tan ÖNCE yakala.
  String? oldCover;
  final prevMeta = data['metadata'];
  if (prevMeta is Map) oldCover = prevMeta['cover_image_path'] as String?;
  data['metadata'] = newMetadata;
  await repo.save(packageName, data);
  ref.invalidate(packageMetadataProvider(packageName));
  ref.invalidate(packageListProvider);

  // Açık paket ise notifier'ın `_data` kopyası bayatlamasın — sonraki tam
  // save() eski metadata'yı geri yazardı.
  if (ref.read(activePackageProvider) == packageName) {
    ref.read(activePackageProvider.notifier).data?['metadata'] = newMetadata;
  }

  // Kapak değiştiyse eski cloud resmini best-effort sil.
  if (ref.read(authProvider) != null) {
    final cleanup = ref.read(entityMediaCleanupServiceProvider);
    if (cleanup != null) {
      // ignore: discarded_futures
      cleanup
          .cleanupReplacedRef(
            oldRef: oldCover,
            newRef: newMetadata['cover_image_path'] as String?,
          )
          .catchError(
            (Object e) => debugPrint('package cover cleanup error: $e'),
          );
    }
    // Kapak değiştiyse publish edilmiş listing banner'larını da tazele.
    final coverSync = ref.read(marketplaceCoverSyncServiceProvider);
    if (coverSync != null) {
      // ignore: discarded_futures
      coverSync
          .syncCover(
            itemType: 'package',
            localId: packageName,
            oldRef: oldCover,
            newRef: newMetadata['cover_image_path'] as String?,
          )
          .catchError(
            (Object e) => debugPrint('package cover sync error: $e'),
          );
    }
  }
}

/// Aktif paket adı. null = henüz seçilmedi.
class ActivePackageNotifier extends StateNotifier<String?> {
  final PackageRepository _repo;
  final Ref _ref;

  ActivePackageNotifier(this._repo, this._ref) : super(null);

  Map<String, dynamic>? _data;
  Map<String, dynamic>? get data => _data;

  Future<bool> load(String name) async {
    try {
      _data = await _repo.load(name);
      state = name;
      return true;
    } catch (e, st) {
      debugPrint('Package load error: $e\n$st');
      return false;
    }
  }

  Future<bool> create(String packageName,
      {WorldSchema? template, bool includeSrd = true}) async {
    try {
      await _repo.create(packageName,
          template: template, includeSrd: includeSrd);
      return await load(packageName);
    } catch (e, st) {
      debugPrint('Package create error: $e\n$st');
      return false;
    }
  }

  /// F6: `pushMirror` param retired — entity edits push row-level via
  /// outbox (see [saveEntity]/[deleteEntity]). This bulk save remains
  /// for cloud restore / trash safety nets.
  Future<void> save() async {
    if (state != null && _data != null) {
      await _repo.save(state!, _data!);
    }
  }

  /// F5 row-level: single-entity write inside the active personal package.
  /// Debounced via PendingWriteBuffer ([kind] caller'a göre). Built-in
  /// pack repository guard'ından geçer. Online'sa per-entity outbox row
  /// enqueue eder (same coalesced semantics).
  Future<void> saveEntity(String entityId, Map<String, dynamic> row,
      {WriteKind kind = WriteKind.shortText}) async {
    final name = state;
    if (name == null) return;
    _ref.read(pendingWriteBufferProvider).schedule(
          key: 'pkg_entity:$name:$entityId',
          kind: kind,
          action: () async {
            await _repo.saveEntity(name, entityId, row);
          },
        );
  }

  Future<void> deleteEntity(String entityId) async {
    final name = state;
    if (name == null) return;
    _ref.read(pendingWriteBufferProvider).schedule(
          key: 'pkg_entity:$name:$entityId',
          kind: WriteKind.immediate,
          action: () async {
            await _repo.deleteEntity(name, entityId);
          },
        );
  }

  /// F5: schema/metadata patch (rarely fires — template update, marketplace
  /// fields, etc.). Cloud still gets the legacy full `state_json` blob via
  /// [_mirrorPushPersonal] because schema isn't row-level.
  Future<void> saveStatePatch(Map<String, dynamic> patch,
      {WriteKind kind = WriteKind.shortText}) async {
    final name = state;
    if (name == null) return;
    _ref.read(pendingWriteBufferProvider).schedule(
          key: 'pkg_state:$name',
          kind: kind,
          action: () async {
            await _repo.saveStatePatch(name, patch);
          },
        );
  }

  /// Replaces the in-memory package data with [newData] and persists
  /// it. Mirrors [ActiveCampaignNotifier.replaceWithData]; used by the
  /// cloud "restore into the open item" flow to overwrite the running
  /// package session with fresh downloaded content.
  Future<void> replaceWithData(Map<String, dynamic> newData) async {
    if (state == null) return;
    final name = state!;
    if (_data == null) {
      _data = Map<String, dynamic>.from(newData);
    } else {
      _data!
        ..clear()
        ..addAll(newData);
    }
    await _repo.save(name, _data!);
    _bumpRevision();
  }

  void _bumpRevision() {
    final notifier = _ref.read(campaignRevisionProvider.notifier);
    notifier.state = notifier.state + 1;
  }

  Future<void> delete(String packageName) async {
    // Faz 5c — online paketin bulut kopyası da gider, dünyadaki kuralla aynı:
    // önce bulut, sonra yerel. Bulut silinemezse hata yukarı çıkar ve yerel
    // silme iptal olur; yoksa paket "bulutta, bu cihazda yok" listesinde geri
    // belirirdi. Öbür cihazlardaki kopya diriltmez, offline'a düşer
    // (`CloudPushService.pushPackage`).
    final row = await _ref.read(appDatabaseProvider).packagesDao.getByName(packageName);
    final cloud = _ref.read(cloudPushServiceProvider);
    if (row != null && row.isOnline && cloud != null) {
      await cloud.unpublishPackage(row.id);
    }
    await _repo.delete(packageName);
    if (state == packageName) {
      _data = null;
      state = null;
    }
    // Best-effort: pakete bağlı cloud medyayı (kapak + entity resimleri)
    // temizler. Local cache korunur — trash'ten restore'da resim local kalır.
    if (_ref.read(authProvider) != null) {
      final cleanup = _ref.read(entityMediaCleanupServiceProvider);
      if (cleanup != null) {
        // ignore: discarded_futures
        cleanup.cleanupPackage(packageName: packageName).catchError(
              (Object e) => debugPrint('package media cleanup error: $e'),
            );
      }
      // Best-effort: bu paketten publish edilmiş marketplace listing'lerini sil.
      final mkt = _ref.read(marketplaceCleanupServiceProvider);
      if (mkt != null) {
        // ignore: discarded_futures
        mkt
            .cleanupItem(itemType: 'package', localId: packageName)
            .catchError(
              (Object e) =>
                  debugPrint('package marketplace cleanup error: $e'),
            );
      }
    }
  }

  /// Applies a template update to the active package (mirrors campaign logic).
  Future<void> applyTemplateUpdate(WorldSchema newTemplate) async {
    if (state == null || _data == null) return;
    final currentHash = computeWorldSchemaContentHash(newTemplate);
    _data!['world_schema'] = deepCopyJson(newTemplate.toJson());
    _data!['template_id'] = newTemplate.schemaId;
    _data!['template_hash'] = currentHash;
    if (newTemplate.originalHash != null) {
      _data!['template_original_hash'] = newTemplate.originalHash;
    }
    _data!.remove('template_dismissed_hash');
    _data!.remove('template_updates_muted');
    await _repo.save(state!, _data!);
    _bumpRevision();
  }

  /// Dismisses a specific template version for the active package.
  Future<void> dismissTemplateUpdate(String templateHash) async {
    if (state == null || _data == null) return;
    _data!['template_dismissed_hash'] = templateHash;
    await _repo.save(state!, _data!);
  }

  /// Permanently mutes template update prompts for the active package.
  Future<void> muteTemplateUpdates() async {
    if (state == null || _data == null) return;
    _data!['template_updates_muted'] = true;
    await _repo.save(state!, _data!);
  }
}

final activePackageProvider =
    StateNotifierProvider<ActivePackageNotifier, String?>((ref) {
  return ActivePackageNotifier(ref.watch(packageRepositoryProvider), ref);
});

/// True under the package screen, whose scope swaps the world for a package:
/// world-only tools (the battle) must not be read there.
final insidePackageProvider = Provider<bool>((ref) => false);
