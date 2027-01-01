import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../core/utils/deep_copy.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/database/app_database.dart' as drift_db;
import '../../data/database/database_provider.dart';
import '../../data/repositories/world_repository_impl.dart';
import '../../domain/entities/schema/entity_category_schema.dart';
import '../../domain/entities/online/world_role.dart';
import '../../domain/entities/schema/world_schema.dart';
import '../../domain/entities/schema/world_schema_hash.dart';
import '../../domain/repositories/campaign_repository.dart';
import '../../domain/services/free_template.dart' show keepingMapImages;
import '../services/entity_media_cleanup_service.dart';
import '../services/marketplace_cleanup_service.dart';
import '../services/marketplace_cover_sync_service.dart';
import '../services/pending_write_buffer.dart';
import '../services/unused_media_sweeper.dart';
import '../services/world_meta_sync.dart';
import '../services/prewarm_orchestrator.dart';
import 'auth_provider.dart';
import 'character_provider.dart';
import 'online_worlds_provider.dart';
import 'package_provider.dart';
import 'role_provider.dart';
import 'ui_state_provider.dart';
import 'world_membership_provider.dart';
import 'world_mirror_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/config/supabase_config.dart';

/// View model for the Settings → Trash UI. Wraps a Drift trash row with the
/// fields the UI consumes (display name + type). Replaces the old
/// `campaign_local_ds.TrashItem` shape (deleted in PR-D2).
class TrashItem {
  final String id;
  final String originalName;
  final String type;
  final DateTime deletedAt;
  /// Drift `kind` column — `'world'` | `'package'`. Used by restore handlers.
  final String kind;
  /// Raw payload for restore.
  final Map<String, dynamic> payload;

  const TrashItem({
    required this.id,
    required this.originalName,
    required this.type,
    required this.deletedAt,
    required this.kind,
    required this.payload,
  });
}

final campaignRepositoryProvider = Provider<CampaignRepository>(
  (ref) => WorldRepositoryImpl(ref.watch(appDatabaseProvider)),
);

/// True while an active-campaign open/swap is in flight (after the
/// optimistic state flip, before `_data` is populated). UI surfaces a
/// skeleton/spinner while this is `true` and the underlying providers
/// fall back to defaults (empty entity map, default schema).
final activeCampaignLoadingProvider = StateProvider<bool>((_) => false);

/// Monotonic revision counter for the active campaign/package data.
///
/// Bumped when `_data` is mutated in-place and downstream providers need
/// to re-read without forcing a full `activeCampaignProvider` rebuild
/// (which used to be done by null-toggling `state`, triggering a cascade
/// reparse of WorldSchema and EntityNotifier on every bump). Watchers
/// that care about data-content changes should watch this provider in
/// addition to `activeCampaignProvider`.
final campaignRevisionProvider = StateProvider<int>((_) => 0);

/// Kampanya isim + template bilgisi.
class CampaignInfo {
  final String id;
  final String name;
  final String templateName;

  /// The world runs on a free template (its schema has a `freeRootId`).
  final bool isFree;

  /// When the world was last written to.
  final DateTime? updatedAt;
  const CampaignInfo({
    required this.id,
    required this.name,
    required this.templateName,
    this.isFree = false,
    this.updatedAt,
  });
}

/// Kampanya listesi + template bilgileri. v12: worlds tablosundan oku, schema
/// adını world_settings.settings_json içindeki `_world_schema.name`'den çıkar.
/// N+1 var ama dünya sayısı küçük (typ < 20).
final campaignInfoListProvider = FutureProvider<List<CampaignInfo>>((
  ref,
) async {
  final db = ref.watch(appDatabaseProvider);
  final worlds = await db.worldsDao.getAll();
  final infos = <CampaignInfo>[];
  for (final w in worlds) {
    final settingsRow = await db.worldSettingsDao.get(w.id);
    String templateName = '';
    var isFree = false;
    if (settingsRow != null && settingsRow.settingsJson.isNotEmpty) {
      try {
        final decoded = jsonDecode(settingsRow.settingsJson);
        if (decoded is Map) {
          final schema = decoded['_world_schema'];
          if (schema is Map && schema['name'] is String) {
            templateName = schema['name'] as String;
          }
          isFree = schema is Map && schema['freeRootId'] != null;
        }
      } catch (_) {}
    }
    infos.add(CampaignInfo(
      id: w.id,
      name: w.worldName,
      templateName: templateName,
      isFree: isFree,
      updatedAt: w.updatedAt,
    ));
  }
  return infos;
});

/// worldId → set of attached package names (from the `world_packages`
/// junction). Backs the hub Worlds-tab "filter by package" dimension.
final worldPackageNamesProvider =
    FutureProvider<Map<String, Set<String>>>((ref) async {
  final db = ref.watch(appDatabaseProvider);
  final rows = await db.worldPackagesDao.getAll();
  final map = <String, Set<String>>{};
  for (final r in rows) {
    (map[r.worldId] ??= <String>{}).add(r.packageName);
  }
  return map;
});


/// Per-campaign metadata lookup — cover / description / tags için.
/// Campaign blob'undan `metadata` alanını okur. List UI bu provider'ı
/// watch ederek cover/desc/tags gösterimi için kullanır.
final campaignMetadataProvider =
    FutureProvider.family<Map<String, dynamic>, String>((
      ref,
      worldId,
    ) async {
      try {
        // `loadMetadata` yalnız `world_settings` satırını okur. Eskiden burada
        // tam `load()` çağrılıyordu; hub listesi bu provider'ı satır başına
        // watch ettiği için N dünya = N tam yükleme + N built-in SRD synth
        // demekti (liste açılışındaki asıl donma kaynağı).
        return await ref
            .read(campaignRepositoryProvider)
            .loadMetadata(worldId);
      } catch (_) {
        return <String, dynamic>{};
      }
    });

/// Campaign metadata writer — sadece metadata'yı değiştirir, diğer verilere
/// dokunmaz. Ayarlar dialog'undan çağrılır.
Future<void> updateCampaignMetadata(
  WidgetRef ref,
  String worldId,
  Map<String, dynamic> newMetadata,
) async {
  final repo = ref.read(campaignRepositoryProvider);
  // Kapak değiştirildiyse eski cloud resmini silmek için eski ref'i
  // patch'ten ÖNCE yakala.
  String? oldCover;
  try {
    final prev = await repo.load(worldId);
    final prevMeta = prev['metadata'];
    if (prevMeta is Map) oldCover = prevMeta['cover_image_path'] as String?;
  } catch (_) {/* ignore */}
  // Row-level: yalnızca `world_settings.settings_json` içindeki `metadata`
  // alanını güncelle. `metadata` typed top key değil — settings blob'una
  // ait. Tüm world'ü (entities dahil) yeniden yazan `save()` yerine
  // surgical patch.
  await repo.saveSettingsPatch(worldId, {'metadata': newMetadata});
  ref.invalidate(campaignMetadataProvider(worldId));
  ref.invalidate(campaignInfoListProvider);

  // Açık dünya ise notifier'ın `_data` kopyası bayatladı — diskten tazele
  // ki sonraki in-world settings push'u güncel metadata göndersin.
  if (ref.read(activeCampaignProvider) == worldId) {
    await ref.read(activeCampaignProvider.notifier).reload();
  }

  // Kapak değiştiyse eski cloud resmini best-effort sil (offline dünyada da).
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
            (Object e) => debugPrint('world cover cleanup error: $e'),
          );
    }
    // Kapak değiştiyse publish edilmiş listing banner'larını da tazele.
    final coverSync = ref.read(marketplaceCoverSyncServiceProvider);
    if (coverSync != null) {
      // ignore: discarded_futures
      coverSync
          .syncCover(
            itemType: 'world',
            localId: worldId,
            oldRef: oldCover,
            newRef: newMetadata['cover_image_path'] as String?,
          )
          .catchError(
            (Object e) => debugPrint('world cover sync error: $e'),
          );
    }
  }

  // Dünya ayarları buradan buluta itilmiyor: oyuncuya giden şey DM'in
  // bilinçli paylaşımları (projeksiyon manifesti + entity_shares).
  //
  // Tek istisna kartın görünen yüzü: dünya online ise açıklama/etiket/kapak
  // `worlds.meta_json`'a gider, yoksa katılan oyuncunun hub'ında isimden
  // ibaret boş bir kart kalırdı. Non-DM'de RLS reddeder, push sessizce yutar.
  if (ref.read(onlineWorldIdsProvider).contains(worldId)) {
    await ref
        .read(worldMetaSyncProvider)
        ?.push(worldId: worldId, metadata: newMetadata);
  }
}

/// Aktif dünyanın **id**'si. null = henüz seçilmedi.
///
/// Paket ekranı bu provider'ı kendi ProviderScope'unda paket adıyla override
/// ediyor (bkz. `package_screen.dart`) — orada değer "açık içeriğin anahtarı"
/// anlamına geliyor ve adapter repo onu paket adı olarak okuyor.
class ActiveCampaignNotifier extends StateNotifier<String?> {
  final CampaignRepository _repo;
  final Ref _ref;

  ActiveCampaignNotifier(this._repo, this._ref) : super(null);

  Map<String, dynamic>? _data;
  Map<String, dynamic>? get data => _data;

  /// Dışarıdan veri ile önceden yükle (paket ProviderScope override için).
  void preload(String key, Map<String, dynamic> data) {
    _data = data;
    state = key;
  }

  /// Optimistic state flip: synchronously points the active campaign at
  /// [worldId] and clears `_data`, so route + dependent providers can update
  /// in the same frame as the tap. The heavy file IO + flush runs in
  /// [completeLoad], which the caller awaits separately.
  ///
  /// Downstream providers (`worldSchemaProvider`, `entityProvider`) treat
  /// `_data == null` as a passing state — schema falls back to default,
  /// entities to an empty map — until `completeLoad` lands and bumps
  /// `campaignRevisionProvider` to trigger a reparse.
  void beginLoad(String worldId) {
    _data = null;
    _ref.read(activeCampaignLoadingProvider.notifier).state = true;
    state = worldId;
  }

  /// Async tail of [beginLoad]. Flushes pending writes for the prior
  /// world, loads the new world's data, then bumps the revision counter.
  ///
  /// Online dünyalar için: lokal Drift hydrate'inden sonra cloud
  /// `applyInitialState`'i AWAIT eder (8s ceiling). Aksi halde Device B
  /// world ekranı stale local snapshot ile açılır, sonra arka planda gelen
  /// cloud snapshot battlemap/mindmap notifier'ı geç güncellediği için
  /// "battlemap resmi+içeriği kayboluyor" görüntüsü oluşur.
  Future<bool> completeLoad() async {
    final worldId = state;
    if (worldId == null) {
      _ref.read(activeCampaignLoadingProvider.notifier).state = false;
      return false;
    }
    // Faz 5f ölçümü: yerel yükleme ve toplam (fark bulut beklemesi).
    final sw = Stopwatch()..start();
    try {
      // Önceki world'ün pending row yazımlarını drain et — yeni world
      // yüklenmeden eski edit'ler kayba uğramasın.
      await _ref.read(pendingWriteBufferProvider).flush();
      _data = await _repo.load(worldId);
      final localMs = sw.elapsedMilliseconds;
      // `state` already equals `worldId` from beginLoad — bump revision so
      // schema + entity providers re-read `_data` (state didn't change so
      // they wouldn't otherwise see the new content).
      _ref.read(campaignRevisionProvider.notifier).state++;
      // Online dünya açılışında roster + invite cache'lerini temizle —
      // kapalıyken kaçırılan join'ler ya da offline iken null cache'lenmiş
      // invite kodu reopen ile kurtarılsın.
      {
        _ref.invalidate(worldMembersProvider(worldId));
        _ref.invalidate(worldActiveInviteCodeProvider(worldId));
        // F6: kritik medya pre-warm (portre + aktif encounter + cover).
        // Fire-and-forget; başarısızlık UI'ı bloklamaz. Yalnız online
        // dünyada: offline dünyanın medyası çoğunlukla cihazda (bulut ref'i
        // varsa `AssetRefImage` ilk gösterimde indirir); warm orada settings
        // + karakter JSON'unu boşuna ikinci kez çözerdi.
        if (_ref.read(onlineWorldIdsProvider).contains(worldId)) {
          unawaited(
            _ref
                .read(preWarmOrchestratorProvider)
                .warmWorld(worldId)
                .catchError((Object e, StackTrace s) {
              debugPrint('preWarm error: $e');
              return 0;
            }),
          );
        }
        // Online + auth ready → cloud full snapshot'ı AWAIT et. Loading
        // flag bu süre boyunca true kalır → hub UI spinner gösterir, world
        // ekranı stale state ile açılmaz.
        if (SupabaseConfig.isConfigured &&
            _ref.read(authProvider) != null &&
            _ref.read(onlineWorldIdsProvider).contains(worldId)) {
          try {
            await _awaitCloudHydrate(worldId)
                .timeout(const Duration(seconds: 8));
          } on TimeoutException {
            debugPrint('Cloud hydrate timeout for $worldId — opening with '
                'local snapshot; CDC will catch up');
          } catch (e, st) {
            debugPrint('Cloud hydrate error: $e\n$st');
          }
          // Hydrate cloud snapshot'ı _data'ya yazdı → providerları yeniden
          // okumaya zorla.
          _ref.read(campaignRevisionProvider.notifier).state++;
        }
      }
      _ref.read(activeCampaignLoadingProvider.notifier).state = false;
      debugPrint('CloudSync: açılış $worldId yerel=$localMs ms '
          'toplam=${sw.elapsedMilliseconds} ms');
      // Sahipsiz kalmış yerel medyayı temizle (dünya kapanışında da çalışır).
      // Fire-and-forget — açılışı bloklamaz, hatası yutulur.
      unawaited(sweepUnusedMedia());
      return true;
    } catch (e, st) {
      _ref.read(activeCampaignLoadingProvider.notifier).state = false;
      debugPrint('Campaign load error: $e\n$st');
      return false;
    }
  }

  /// Dünyanın `media/` + `files/` klasörlerindeki referanssız dosyaları siler.
  /// Dünya açılışında ve kapanışında (`main_screen._exitToHub`) çalışır.
  ///
  /// Kaldırma yolları yalnız bulut nesnesini temizliyor; yerel kopya
  /// [UnusedMediaSweeper] olmadan sonsuza kadar kalır ve `.dmtz` ile
  /// dışa aktarılan her kopyaya gider.
  Future<int> sweepUnusedMedia() async {
    final worldId = state;
    final data = _data;
    if (worldId == null || data == null) return 0;
    return _ref
        .read(unusedMediaSweeperProvider)
        .sweepWorld(worldId: worldId, payload: data);
  }

  /// World mirror applier provider'ını warm up edip `applyInitialState`'i
  /// AWAIT eder. Applier provider lazy — ilk read'inde channel subscribe +
  /// initial pull başlar; biz subscribe sonrası ayrıca pull'u beklemek için
  /// applier handle'ı üzerinden ikinci kez tetikliyoruz (idempotent —
  /// upsert + spread). Channel subscribe başarısız olursa applier null
  /// olabilir, o durumda erken döner.
  Future<void> _awaitCloudHydrate(String worldId) async {
    final applier = await _ref.read(worldMirrorApplierProvider.future);
    if (applier == null) return;
    await applier.applyInitialState(worldId);
  }

  Future<bool> load(String worldId) async {
    beginLoad(worldId);
    return completeLoad();
  }

  /// Yeni dünya kurar ve açar. [worldName] yalnız etiket — aynı adda başka
  /// bir dünya varsa yenisi yine de oluşur.
  Future<bool> create(String worldName,
      {WorldSchema? template, bool includeSrd = true}) async {
    try {
      final worldId = await _repo.create(worldName,
          template: template, includeSrd: includeSrd);
      return await load(worldId);
    } catch (e, st) {
      debugPrint('Campaign create error: $e\n$st');
      return false;
    }
  }

  /// F6: `pushMirror` param retired — cloud sync is row-level via the
  /// outbox (entities F4, settings F3, map_data/sessions F3). This bulk
  /// save remains for trash restore / cloud restore safety nets where
  /// the diff is unknown.
  Future<void> save() async {
    if (state != null && _data != null) {
      await _repo.save(state!, _data!);
    }
  }

  /// F2: row-level single-entity write. Skips legacy bulk `save`. Caller
  /// (EntityNotifier) is responsible for keeping the in-memory
  /// `_data['entities'][id]` map in sync; this method only touches the
  /// Drift row + bumps `worlds.updated_at`.
  Future<void> saveEntity(String entityId, Map<String, dynamic> row) async {
    final name = state;
    if (name == null) return;
    await _repo.saveEntity(name, entityId, row);
  }

  /// F2: row-level delete counterpart for [saveEntity].
  Future<void> deleteEntity(String entityId) async {
    final name = state;
    if (name == null) return;
    await _repo.deleteEntity(name, entityId);
  }

  /// F3: read-merge-write a subset of `world_settings.settings_json`.
  /// Repo decodes the existing JSON, applies [patch] keys on top, and
  /// re-encodes — touching only the one `world_settings` row. Caller
  /// (combat / mind_map / map) keeps the in-memory mirror in sync.
  ///
  /// Bulut aynası yok: `world_settings` artık replike edilmiyor. `touchWorld`
  /// varsayılanı korunur — `_section_updated_at` damgası `.dmtz` merge'ün LWW
  /// karşılaştırmasının girdisi.
  Future<void> saveSettingsPatch(Map<String, dynamic> patch) async {
    final name = state;
    if (name == null) return;
    await _repo.saveSettingsPatch(name, patch);
  }

  /// Same as [saveSettingsPatch] minus the cloud enqueue **and** minus the
  /// `worlds.updated_at` bump. Motion-class field'lar (viewport pan/zoom,
  /// scroll position, ephemeral UI state) için — local Drift yazılır,
  /// outbox'a girmez. Cihaz dünyayı yeniden açtığında default viewport ile
  /// başlar; bilinçli karar — DM'in pan'ı oyuncuya yansımasın, başka cihazda
  /// ekran sıçramasın.
  ///
  /// `touchWorld: false` kritik: bu yol `_repo.saveSettingsPatch`'i çağırdığı
  /// için mindmap'te sadece pan/zoom yapmak bile dünyayı "değişti" gösteriyor
  /// ve birleştirmede (LAN eşlemesi, şimdi `.dmtz`) o cihazı LWW kazananı
  /// yapıyordu — hiç içerik düzenlemeyen taraf, karşıdaki gerçek düzenlemeleri eziyordu.
  Future<void> saveSettingsPatchLocalOnly(Map<String, dynamic> patch) async {
    final name = state;
    if (name == null) return;
    await _repo.saveSettingsPatch(name, patch, touchWorld: false);
    // bilerek enqueueWorldSettings çağrılmıyor — local-only motion class
  }

  /// Keys that live in their own typed table or aren't part of the
  /// `world_settings.settings_json` mirror.

  /// Re-reads the active campaign from disk, replaces [_data] in place
  /// (so any cached references — e.g. the wrapped notifier inside
  /// PackageScreen's ProviderScope — observe the new values), and
  /// bumps [campaignRevisionProvider] so downstream providers
  /// (worldSchemaProvider, entityProvider, …) re-read from the fresh
  /// data without a full notifier recreation cascade. Used by the
  /// cloud "restore into the currently open item" flow.
  Future<void> reload() async {
    if (state == null) return;
    final name = state!;
    final fresh = await _repo.load(name);
    if (_data == null) {
      _data = fresh;
    } else {
      _data!
        ..clear()
        ..addAll(fresh);
    }
    _bumpRevision();
  }

  /// Replaces the in-memory data map with [newData] and persists it.
  /// Like [reload], but uses a caller-supplied payload instead of
  /// reading from disk. Used by cloud restore where we already have
  /// the downloaded backup envelope.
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

  /// Replaces the active campaign's worldSchema with [newTemplate], updates
  /// the recorded template hash, and persists. Used by the lazy template-sync
  /// "Update" action from the prompt dialog. The caller is responsible for
  /// invalidating any provider caches that read the world schema.
  ///
  /// Hash bookkeeping:
  ///   - `template_hash` always becomes [newTemplate]'s freshly computed
  ///     current hash (the "synced at this version" marker).
  ///   - `template_original_hash` is set/backfilled to the new template's
  ///     `originalHash`. For campaigns that already had a matching
  ///     lineage hash this is a no-op; for legacy campaigns matched via
  ///     the schemaId fallback this writes the lineage identifier so
  ///     future drift checks can use the preferred lookup path.
  ///
  /// Note: we mutate `_data` in place but `state` (the campaign name) stays
  /// the same — Riverpod's StateNotifier only fires listeners on `state`
  /// changes, so widgets watching `activeCampaignProvider` would not
  /// rebuild on their own. We force a notification by toggling state via
  /// the same name, which makes any `ref.watch(activeCampaignProvider)`
  /// downstream (e.g., `worldSchemaProvider`) re-execute.
  Future<void> applyTemplateUpdate(WorldSchema newTemplate) async {
    if (state == null || _data == null) return;
    final currentHash = computeWorldSchemaContentHash(newTemplate);
    final prevHash = _data!['template_hash'];
    final prevTemplateId = _data!['template_id'];
    // Hash gate: skip the expensive deepCopyJson(toJson()) when the schema
    // is already at this exact version. Bookkeeping (dismiss/mute clear) +
    // save still run so the caller's intent — "user accepted this template" —
    // is honoured even on a no-op content match.
    if (prevHash != currentHash || prevTemplateId != newTemplate.schemaId) {
      final old = _data!['world_schema'];
      final schema = old is Map
          ? keepingMapImages(
              newTemplate,
              WorldSchema.fromJson(deepCopyJson(Map<String, dynamic>.from(old))),
            )
          : newTemplate;
      _data!['world_schema'] = deepCopyJson(schema.toJson());
      _data!['template_id'] = newTemplate.schemaId;
      _data!['template_hash'] = currentHash;
    }
    if (newTemplate.originalHash != null) {
      _data!['template_original_hash'] = newTemplate.originalHash;
    }
    // Clear any previous dismiss/mute so the next drift check doesn't skip.
    _data!.remove('template_dismissed_hash');
    _data!.remove('template_updates_muted');
    await _repo.save(state!, _data!);
    _bumpRevision();
  }

  /// Adds [category] to the open world's schema when no category has its slug
  /// yet (the battle map's image library, in any template and in worlds made
  /// before it existed).
  Future<void> ensureCategory(EntityCategorySchema category) async {
    final worldId = state;
    final schema = _data?['world_schema'];
    if (worldId == null || schema is! Map) return;
    final categories = (schema['categories'] as List?) ?? const [];
    if (categories.any((c) => c is Map && c['slug'] == category.slug)) return;
    // A new map, not an edit in place: the schema provider caches by identity.
    _data!['world_schema'] = <String, dynamic>{
      ...Map<String, dynamic>.from(schema),
      'categories': [
        ...categories,
        deepCopyJson(
            category.copyWith(orderIndex: categories.length).toJson()),
      ],
    };
    _bumpRevision();
    await _repo.save(worldId, _data!);
  }

  /// Persists the user's "ignore this template version" choice. The
  /// dismissed hash is stored in `state_json` (not a typed column) so no
  /// DB migration is needed. If the template is edited again (new hash),
  /// the mismatch with the dismissed hash causes the prompt to reappear.
  Future<void> dismissTemplateUpdate(String templateHash) async {
    if (state == null || _data == null) return;
    _data!['template_dismissed_hash'] = templateHash;
    await _repo.save(state!, _data!);
  }

  /// Permanently suppresses template-update prompts for this campaign.
  /// Stores `template_updates_muted: true` in the campaign's state_json.
  Future<void> muteTemplateUpdates() async {
    if (state == null || _data == null) return;
    _data!['template_updates_muted'] = true;
    await _repo.save(state!, _data!);
  }

  Future<void> delete(String worldId) async {
    // Karakter bağını kopar (önce orphan): bkz. eski yorum bloğu.
    Map<String, dynamic>? data;
    try {
      if (state == worldId && _data != null) {
        data = _data;
      } else {
        data = await _repo.load(worldId);
      }
    } catch (e, st) {
      debugPrint('orphan-before-delete load error: $e\n$st');
    }
    final worldName = (data?['world_name'] as String?) ?? worldId;
    final entitiesRaw = data?['entities'];
    final entitiesMap = entitiesRaw is Map<String, dynamic>
        ? entitiesRaw
        : (entitiesRaw is Map ? Map<String, dynamic>.from(entitiesRaw) : null);
    try {
      await _ref
          .read(characterListProvider.notifier)
          .orphanForWorld(worldId, entitiesMap);
    } catch (e, st) {
      debugPrint('orphan-before-delete error: $e\n$st');
    }
    // Yeni sıra: cloud önce, sonra lokal. Cloud silinmezse rethrow et —
    // UI lokal silmeyi iptal eder, refresh ile dünyanın geri gelmesini
    // önler.
    await _cloudDeleteWorld(worldId);
    await _repo.delete(worldId);
    if (state == worldId) {
      _data = null;
      state = null;
    }
    _cleanupCloudMedia(
      worldId: worldId,
      worldName: worldName,
      worldData: data,
    );
    _cleanupMarketplace(worldId);
    _ref.read(uiStateProvider.notifier).forgetWorld(worldId);
  }

  /// Hard delete — bypasses trash. Used when the user leaves an online
  /// world (or gets kicked): the local mirror is wiped immediately, the
  /// world disappears from the hub, and there is no `.trash/` entry to
  /// restore from later.
  ///
  /// Before wiping, walks every local character bound to this world and
  /// rewrites their SRD-derived entity refs (species/class/trait/action/…)
  /// from this world's UUIDs to the bundled builtin-SRD stable UUIDs. The
  /// world's SRD copies share (slug, name) with the builtin pack, so the
  /// stable v5 id derived from that pair re-anchors the character's refs
  /// to a map that survives the purge. Custom DM-authored entities have
  /// no builtin counterpart and are left as unresolvable orphans.
  Future<void> purge(String worldId) async {
    Map<String, dynamic>? data;
    try {
      if (state == worldId && _data != null) {
        data = _data;
      } else {
        data = await _repo.load(worldId);
      }
    } catch (e, st) {
      debugPrint('orphan-before-purge load error: $e\n$st');
    }
    final worldName = (data?['world_name'] as String?) ?? worldId;
    final entitiesRaw = data?['entities'];
    final entitiesMap = entitiesRaw is Map<String, dynamic>
        ? entitiesRaw
        : (entitiesRaw is Map ? Map<String, dynamic>.from(entitiesRaw) : null);
    try {
      await _ref
          .read(characterListProvider.notifier)
          .orphanForWorld(worldId, entitiesMap);
    } catch (e, st) {
      debugPrint('orphan-before-purge error: $e\n$st');
    }
    await _repo.purge(worldId);
    if (state == worldId) {
      _data = null;
      state = null;
    }
    await _cloudDeleteWorld(worldId);
    _cleanupCloudMedia(
      worldId: worldId,
      worldName: worldName,
      worldData: data,
    );
    _cleanupMarketplace(worldId);
    _ref.read(uiStateProvider.notifier).forgetWorld(worldId);
  }

  // ── CDC self-contained world-removal entry points ────────────────────
  //
  // A CDC applier (`WorldMirrorApplier`) is hosted by a FutureProvider that
  // watches `currentWorldRoleProvider`. The instant that provider is
  // invalidated, the applier's `ref` is dead (`_didChangeDependency`
  // assertion). So world-removal driven by CDC must run through *this*
  // notifier's ref (`activeCampaignProvider` is a stable top-level provider
  // that does not watch the role/list providers, so its ref survives).

  /// Refreshes role + hub-list caches after a membership/world change.
  ///
  /// Routed through [_worldCacheInvalidatorProvider]: this notifier's own ref
  /// belongs to `activeCampaignProvider`, and `currentWorldRoleProvider`
  /// transitively depends on it — invalidating it from `_ref` trips
  /// Riverpod's `_debugAssertCanDependOn` cycle check (`CircularDependencyError`).
  /// The invalidator provider watches nothing, so its ref can do it safely.
  void refreshWorldCaches(String worldId) {
    _ref.read(_worldCacheInvalidatorProvider)(worldId);
  }

  /// Hub liste + per-world metadata cache'lerini tazeler — synced settings
  /// (cover/metadata) Drift'e yazıldıktan sonra cover'ın canlı görünmesi
  /// için. `refreshWorldCaches`'ten farkı: rol provider'larına dokunmaz
  /// (CDC applier host'unu teardown etmesin).
  void refreshWorldMetadataCaches(String worldId) {
    _ref.invalidate(campaignInfoListProvider);
    _ref.invalidate(campaignMetadataProvider(worldId));
  }

  /// Cached role snapshot for [worldId] (synchronous, no network).
  WorldRole cachedWorldRole(String worldId) =>
      _ref.read(worldRoleProvider(worldId)).valueOrNull ?? WorldRole.none;

  /// Live role re-check for [worldId] (network round-trip).
  Future<WorldRole> recheckWorldRole(String worldId) =>
      _ref.read(worldRoleProvider(worldId).future);

  void _afterWorldRemoved(String worldId) {
    _ref.read(onlineWorldIdsProvider.notifier).remove(worldId);
    refreshWorldCaches(worldId);
    // World leave/purge may have removed materialized packages from the local
    // library — refresh the standalone package list.
    _ref.invalidate(packageListProvider);
  }

  /// Make Offline yolu: cloud `worlds`/`world_members` satırları kasıtlı
  /// silindi. TÜM lokal Drift verisini KORU — yalnızca online artefaktları
  /// (üyeler, davetler) temizle ki dünya normal bir offline dünyaya dönsün.
  Future<void> handleExpectedUnpublish(String worldId) async {
    _ref.read(onlineWorldIdsProvider.notifier).remove(worldId);
    refreshWorldCaches(worldId);
    // Cloud karşılığı kalmayan online-only lokal satırları düşür.
    try {
      final db = _ref.read(appDatabaseProvider);
      await db.worldMembersDao.deleteByWorld(worldId);
      await db.worldInvitesDao.deleteByWorld(worldId);
    } catch (err) {
      debugPrint('handleExpectedUnpublish local cleanup error: $err');
    }
    // Guard'ı BURADA temizleme: unpublish tek bir event değil, cascade.
    // `world_members` DELETE'i `worlds` DELETE'inden önce gelirse guard
    // düşer ve ikinci event lokal dünyayı purge eder. Kendiliğinden
    // expire etmesini bekle (_unpublishGuardMs) — cleanup idempotent.
  }

  /// CDC entry point: hard-purge the local mirror of [worldId] (deleted on
  /// the server, or membership lost as a player). Self-contained — safe to
  /// drive from a short-lived CDC applier.
  Future<bool> purgeWorldById(String worldId) async {
    final db = _ref.read(appDatabaseProvider);
    if (await db.worldsDao.getById(worldId) == null) return false;
    await purge(worldId);
    _afterWorldRemoved(worldId);
    return true;
  }

  /// CDC entry point: soft-delete (trash) the local mirror of [worldId] —
  /// the DM cross-device delete echo, so the user can still restore.
  Future<bool> trashWorldById(String worldId) async {
    await delete(worldId);
    _afterWorldRemoved(worldId);
    return true;
  }

  /// Best-effort: dünya silindiğinde dünyaya bağlı cloud medyayı (kapak +
  /// entity resimleri + battle map'ler) temizler. Hayatta kalan karakterlerin
  /// kullandığı ref'ler korunur; local cache silinmez. Bkz.
  /// [EntityMediaCleanupService].
  void _cleanupCloudMedia({
    required String worldId,
    required String worldName,
    Map<String, dynamic>? worldData,
  }) {
    if (_ref.read(authProvider) == null) return;
    final svc = _ref.read(entityMediaCleanupServiceProvider);
    if (svc == null) return;
    // ignore: discarded_futures
    svc
        .cleanupWorld(
          worldId: worldId,
          // Eski `asset_refs` satırlarının scope'u dünya ADI olabiliyor —
          // isim hâlâ ikinci scope olarak geçiyor ki bırakılmasınlar.
          campaignName: worldName,
          worldData: worldData,
        )
        .catchError(
          (Object e) => debugPrint('world media cleanup error: $e'),
        );
  }

  /// Best-effort: dünya silindiğinde bu dünyadan publish edilmiş tüm
  /// marketplace listing'lerini siler. Bkz. [MarketplaceCleanupService].
  void _cleanupMarketplace(String worldId) {
    if (_ref.read(authProvider) == null) return;
    final svc = _ref.read(marketplaceCleanupServiceProvider);
    if (svc == null) return;
    // ignore: discarded_futures
    svc
        .cleanupItem(itemType: 'world', localId: worldId)
        .catchError(
          (Object e) => debugPrint('world marketplace cleanup error: $e'),
        );
  }

  /// Removes the world's footprint from Supabase: drops the `worlds` row
  /// (cascade clears every mirror table) when the world was online, and
  /// enqueues a `cloud_backup_world` delete so the manual snapshot (if
  /// any) is removed too. Best-effort — failures don't block the local
  /// delete that already happened.
  Future<void> _cloudDeleteWorld(String wid) async {
    if (_ref.read(authProvider) == null) return;
    final wasOnline = _ref.read(onlineWorldIdsProvider).contains(wid);
    // Cloud row var mı diye kontrol et — wasOnline set'i stale olabilir
    // (publish edildi ama set güncellenmedi). Cloud'da satır varsa
    // silmeyi zorla dene; yoksa skip.
    final hasCloudRow = wasOnline || await _cloudHasWorld(wid);
    if (!hasCloudRow) return;
    // Başarısız olursa rethrow — caller lokal silmeyi iptal eder.
    await _ref.read(worldMembershipServiceProvider).unpublishWorld(wid);
    _ref.read(onlineWorldIdsProvider.notifier).remove(wid);
  }

  Future<bool> _cloudHasWorld(String worldId) async {
    if (!SupabaseConfig.isConfigured) return false;
    try {
      final row = await Supabase.instance.client
          .from('worlds')
          .select('id')
          .eq('id', worldId)
          .maybeSingle();
      return row != null;
    } catch (e) {
      debugPrint('cloud-has-world check error: $e');
      return false;
    }
  }
}

final activeCampaignProvider =
    StateNotifierProvider<ActiveCampaignNotifier, String?>((ref) {
      return ActiveCampaignNotifier(ref.watch(campaignRepositoryProvider), ref);
    });

/// Aktif dünyanın **görünen adı**. `activeCampaignProvider` kimlik tutuyor,
/// bu da etiket: başlıkta/menüde ad gösteren her yer buradan okur.
///
/// Yüklenmiş payload'daki ad hızlı yol; dünya henüz açılmadıysa (paket
/// ekranının override'ı dahil, orada anahtar zaten paket adıdır) hub
/// listesinden çözülür.
final activeWorldNameProvider = FutureProvider<String?>((ref) async {
  final key = ref.watch(activeCampaignProvider);
  if (key == null) return null;
  ref.watch(campaignRevisionProvider);
  final loaded =
      ref.read(activeCampaignProvider.notifier).data?['world_name'];
  if (loaded is String && loaded.isNotEmpty) return loaded;
  final list = await ref.watch(campaignInfoListProvider.future);
  return list.where((c) => c.id == key).firstOrNull?.name ?? key;
});

/// Ref-holder used purely to invalidate role/hub caches from CDC-driven
/// flows. `ActiveCampaignNotifier`'s own ref belongs to `activeCampaignProvider`,
/// which `currentWorldRoleProvider` transitively depends on — invalidating it
/// from that ref throws `CircularDependencyError`. This provider watches
/// nothing, so its ref can legally invalidate those caches. Non-autoDispose,
/// so the captured ref stays valid for the app's lifetime.
final _worldCacheInvalidatorProvider = Provider<void Function(String)>((ref) {
  return (String worldId) {
    ref.invalidate(worldRoleProvider(worldId));
    ref.invalidate(currentWorldRoleProvider);
    ref.invalidate(campaignInfoListProvider);
  };
});

/// Trash'teki silinen kampanyalar + paketler + karakterler. v12: Drift
/// `trash_items` tablosu — kind ∈ {'world','package','character'}.
final trashListProvider = FutureProvider<List<TrashItem>>((ref) async {
  final db = ref.watch(appDatabaseProvider);
  final rows = <drift_db.TrashItem>[
    ...await db.trashDao.getByKind('world'),
    ...await db.trashDao.getByKind('package'),
    ...await db.trashDao.getByKind('character'),
  ];
  rows.sort((a, b) => b.deletedAt.compareTo(a.deletedAt));
  return rows.map((r) {
    Map<String, dynamic> payload = const {};
    try {
      final decoded = jsonDecode(r.payloadJson);
      if (decoded is Map) payload = Map<String, dynamic>.from(decoded);
    } catch (_) {}
    String originalName;
    switch (r.kind) {
      case 'character':
        originalName = (payload['_original_name'] as String?) ??
            ((payload['entity'] as Map<String, dynamic>?)?['name']
                as String?) ??
            r.sourceId;
      case 'package':
        originalName = (payload['_original_name'] as String?) ??
            (payload['package_name'] as String?) ??
            r.sourceId;
      default:
        originalName = (payload['world_name'] as String?) ??
            (payload['name'] as String?) ??
            r.sourceId;
    }
    final type = switch (r.kind) {
      'world' => 'World',
      'package' => 'Package',
      'character' => 'Character',
      _ => r.kind,
    };
    return TrashItem(
      id: r.id,
      originalName: originalName,
      type: type,
      deletedAt: r.deletedAt,
      kind: r.kind,
      payload: payload,
    );
  }).toList();
});
