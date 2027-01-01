import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/config/app_paths.dart';
import '../../core/config/supabase_config.dart';
import '../../core/utils/cached_provider.dart';
import '../../core/utils/id_gen.dart';
import '../../data/datasources/local/marketplace_links_local_ds.dart';
import '../../data/datasources/remote/marketplace_listings_remote_ds.dart';
import '../../data/network/network_providers.dart';
import '../../domain/entities/audio/world_soundpad.dart';
import '../../domain/entities/character.dart';
import '../../domain/entities/marketplace_listing.dart';
import '../../domain/entities/marketplace_source.dart';
import '../../domain/entities/payload_hash.dart';
import '../../domain/value_objects/asset_ref.dart';
import '../../domain/value_objects/media_kind.dart';
import '../services/asset_ref_resolver.dart';
import '../services/cover_image_bundler.dart';
import '../services/listing_content_summary.dart';
import '../services/marketplace_cover_encoder.dart';
import '../services/publish_media_pinner.dart';
import 'auth_provider.dart';
import 'social_providers.dart' show profilesRemoteDsProvider;
import 'campaign_provider.dart';
import 'character_provider.dart';
import 'connectivity_provider.dart';
import 'package_provider.dart';
import 'template_provider.dart';
import '../services/joined_world.dart';
import '../../data/database/database_provider.dart';

final marketplaceListingsRemoteDsProvider =
    Provider<MarketplaceListingsRemoteDataSource>(
        (_) => MarketplaceListingsRemoteDataSource());

final marketplaceLinksLocalDsProvider =
    Provider<MarketplaceLinksLocalDataSource>(
        (_) => MarketplaceLinksLocalDataSource());

/// Owner-side: all listings the user has published from this local item,
/// newest first. Populates the "My Snapshots" panel.
final ownedSnapshotsProvider = FutureProvider.family<List<MarketplaceListing>,
    ({String itemType, String localId})>((ref, key) async {
  if (!SupabaseConfig.isConfigured) return const [];
  if (ref.watch(authProvider) == null) return const [];
  final store = ref.read(marketplaceLinksLocalDsProvider);
  final ids = await store.getOwnedListingIds(key.itemType, key.localId);
  if (ids.isEmpty) return const [];
  // Stored oldest-first; UI wants newest-first.
  final reversed = ids.reversed.toList();
  return guardedNetwork(
      ref,
      () => ref
          .read(marketplaceListingsRemoteDsProvider)
          .fetchListingsByIds(reversed));
});

/// Current marketplace listings owned by [userId]. Used by the profile
/// screen's "Items" tab — anyone can view a user's public listings, the
/// owner additionally sees delete controls.
final userMarketplaceListingsProvider =
    FutureProvider.family<List<MarketplaceListing>, String>(
        (ref, userId) async {
  if (!SupabaseConfig.isConfigured) return const [];
  return cachedFetch(
    ref: ref,
    cacheKey: 'userListings:$userId',
    ttl: const Duration(minutes: 5),
    fetch: () => guardedNetwork(
        ref,
        () => ref
            .read(marketplaceListingsRemoteDsProvider)
            .listCurrentByOwner(userId)),
  );
});

/// All current package listings keyed by lowercased title, used to link a
/// world's imported packages to their marketplace entry (the marketplace has
/// no name search, so we fetch + match client-side). Empty when Supabase is
/// unconfigured / signed out / offline.
final packageListingsByNameProvider =
    FutureProvider<Map<String, MarketplaceListing>>((ref) async {
  if (!SupabaseConfig.isConfigured) return const {};
  if (ref.watch(authProvider) == null) return const {};
  final listings = await cachedFetch(
    ref: ref,
    cacheKey: 'packageListingsByName',
    ttl: const Duration(minutes: 5),
    fetch: () => guardedNetwork(
      ref,
      () => ref
          .read(marketplaceListingsRemoteDsProvider)
          .listAllCurrent(itemType: 'package'),
    ),
  );
  return {for (final l in listings) l.title.trim().toLowerCase(): l};
});

/// Reader-side: the marketplace_source metadata of a downloaded local copy,
/// if any. Used by settings panels to render the "imported from marketplace"
/// badge.
final marketplaceSourceProvider =
    FutureProvider.family<MarketplaceSource?, ({String itemType, String localId})>(
        (ref, key) async {
  return ref
      .read(marketplaceLinksLocalDsProvider)
      .getSource(key.itemType, key.localId);
});

/// [marketplaceSourceProvider] + yayıncının kimliği. `owner_id` taşımayan eski
/// indirmelerde listing'den, o silinmişse kullanıcı adından bulunur.
final contentOwnerProvider = FutureProvider.family<MarketplaceSource?,
    ({String itemType, String localId})>((ref, key) async {
  final source = await ref.watch(marketplaceSourceProvider(key).future);
  if (source == null || source.ownerId != null || !SupabaseConfig.isConfigured) {
    return source;
  }
  try {
    final listing = await ref
        .read(marketplaceListingsRemoteDsProvider)
        .fetchListing(source.listingId);
    if (listing != null) {
      return source.copyWith(
        ownerId: listing.ownerId,
        ownerUsername: listing.ownerUsername,
        title: listing.title,
      );
    }
    final name = source.ownerUsername;
    if (name == null) return source;
    return source.copyWith(
      ownerId: await ref.read(profilesRemoteDsProvider).idByUsername(name),
    );
  } catch (_) {
    return source;
  }
});

class MarketplaceListingNotifier extends StateNotifier<AsyncValue<void>> {
  final Ref _ref;
  MarketplaceListingNotifier(this._ref) : super(const AsyncValue.data(null));

  /// Publish a fresh immutable snapshot of [localId]. Each publish is a
  /// standalone listing; the id is appended to the local "owned listings"
  /// index so the owner can find it later in the "My Snapshots" panel.
  Future<MarketplaceListing?> publishSnapshot({
    required String itemType,
    required String localId,
    required String title,
    String? description,
    String? language,
    List<String> tags = const [],
    String? changelog,
    String contentRating = 'all',
    // true: mağazaya koymadan, yalnız paylaşım linki için snapshot.
    bool unlisted = false,
  }) async {
    // Publishing needs an account. That is enforced authoritatively by the
    // `publish_listing_snapshot` RPC and the `auth.uid() = owner_id` RLS
    // check, not here — the pre-check in `marketplace_panel.dart` exists only
    // to show a nicer message. No gate is duplicated in this method: let the
    // RPC decide and surface its error through the dialog's catch.
    // Başkasının dünyası (ve oradan gelen paket) yayınlanamaz; bunu sunucu
    // bilemez, yalnız bu cihaz bilir.
    if (await isNotMineToShare(
        _ref.read(appDatabaseProvider), itemType, localId)) {
      throw StateError('Content of a joined world cannot be published');
    }
    state = const AsyncValue.loading();
    // Listing id'yi burada üretiyoruz: pinned medyanın refcount sahibi
    // (`pub_asset_refs.ref_key`) listing id'dir, yani yayından ÖNCE gerekli.
    final listingId = newId();
    try {
      var payload = await _loadPayload(itemType, localId);
      // Dünyanın ortak ses listesi yayına girmez: yayınlayanın kendi sesleri
      // başkasına dağıtılmaz (mağazaya ses yükleme henüz yok).
      if (itemType == 'world') payload.remove(kWorldSoundpadKey);

      // Tüm medyayı `pub/{sha}` pinned sınıfına taşı (media-storage-redesign
      // → "Marketplace"). Hash bundan SONRA hesaplanır — yayınlanan ref'ler
      // pinned olanlardır, aynı içerik iki kez yayınlanırsa hash de eşleşir
      // (`pub/` key'i içerik-adresli, kullanıcıdan bağımsız).
      final assets = _ref.read(assetServiceProvider);
      if (assets != null) {
        final res = await PublishMediaPinner(
          assets,
          _ref.read(assetRefResolverProvider),
        ).pin(
          payload: payload,
          refKey: listingId,
          kind: itemType == 'package'
              ? MediaKind.packageEntityImage
              : MediaKind.worldEntityImage,
        );
        payload = res.payload;
        // Pinlenemeyen ref payload'da ESKİ hâliyle kalıyor — yani yayıncının
        // local dosya yolu. Öyle bir listing indirende kırık açılır, üstelik
        // sessizce: yayın "başarılı" görünür. Yarım yayın yapmaktansa
        // patlat; catch bloğu pinlenmiş ref'leri zaten geri bırakıyor.
        if (res.failures.isNotEmpty) {
          debugPrint('publish: ${res.failures.length} medya pinlenemedi '
              '— ${res.failures.take(3)}');
          throw PublishMediaPinFailure(res.failures.length);
        }
      }

      final hash = computePayloadContentHash(payload);
      final coverB64 = await _readLocalCoverBase64(itemType, localId);
      final summary = buildListingContentSummary(payload);

      // For worlds, surface the imported packages (id/name/version) on the
      // listing so the preview lists packs instead of every entity. The
      // built-in SRD core pack is excluded by the repository.
      if (itemType == 'world' && summary != null) {
        final packages = await _ref
            .read(campaignRepositoryProvider)
            .installedPackages(localId);
        if (packages.isNotEmpty) summary['packages'] = packages;
      }

      final remote = _ref.read(marketplaceListingsRemoteDsProvider);
      final listing = await remote.publishSnapshot(
        listingId: listingId,
        itemType: itemType,
        title: title,
        description: description,
        language: language,
        tags: tags,
        changelog: changelog,
        contentHash: hash,
        payload: payload,
        coverImageB64: coverB64,
        templateName: summary?['template'] as String?,
        contentSummary: unlisted
            ? {...?summary, 'unlisted': true, 'local_id': localId}
            : summary,
        contentRating: contentRating,
      );

      // Sunucu gizlemediyse (eski RPC yoluna düşüldüyse) herkese açık
      // kalmasın.
      if (unlisted && !listing.unlisted) {
        await remote.deleteListing(
          listingId: listing.id,
          payloadPath: listing.payloadPath,
        );
        throw StateError('link-only publish is not available');
      }

      if (!unlisted) {
        await _ref.read(marketplaceLinksLocalDsProvider).addOwnedListingId(
              itemType: itemType,
              localId: localId,
              listingId: listing.id,
            );
        _ref.invalidate(
          ownedSnapshotsProvider((itemType: itemType, localId: localId)),
        );
      }
      await _moveShareLink(itemType, localId, listing.id);
      await _dropUnlisted(localId, keep: listing.id);

      state = const AsyncValue.data(null);
      return listing;
    } catch (e, st) {
      debugPrint('publishSnapshot error: $e\n$st');
      // Yayın yarıda kaldı: pinlenmiş medyanın refcount'unu bırak, yoksa
      // hiç var olmamış bir listing pinned havuzda kalıcı yer tutar.
      try {
        await Supabase.instance.client
            .rpc('pub_asset_release', params: {'_ref_key': listingId});
      } catch (_) {}
      state = AsyncValue.error(e, st);
      rethrow;
    }
  }

  /// Owner deletes a single listing. Removes the DB row and the storage
  /// blob. When [itemType]/[localId] are provided, the local owned-ids
  /// entry is also cleaned up and the corresponding provider is invalidated;
  /// callers that delete from a context without that link (profile screen)
  /// can omit them.
  Future<void> deleteListing({
    required MarketplaceListing listing,
    String? itemType,
    String? localId,
  }) async {
    state = const AsyncValue.loading();
    try {
      await _ref.read(marketplaceListingsRemoteDsProvider).deleteListing(
            listingId: listing.id,
            payloadPath: listing.payloadPath,
          );
      if (itemType != null && localId != null) {
        await _ref.read(marketplaceLinksLocalDsProvider).removeOwnedListingId(
              itemType: itemType,
              localId: localId,
              listingId: listing.id,
            );
        _ref.invalidate(
          ownedSnapshotsProvider((itemType: itemType, localId: localId)),
        );
        final rest = await _ref
            .read(marketplaceLinksLocalDsProvider)
            .getOwnedListingIds(itemType, localId);
        if (rest.isNotEmpty) {
          await _moveShareLink(itemType, localId, rest.last);
        }
      }
      state = const AsyncValue.data(null);
    } catch (e, st) {
      debugPrint('deleteListing error: $e\n$st');
      state = AsyncValue.error(e, st);
      rethrow;
    }
  }

  /// Linkin artık göstermediği eski "yalnız link" snapshot'ları yer tutmasın.
  /// Best-effort.
  Future<void> _dropUnlisted(String localId, {required String keep}) async {
    try {
      final remote = _ref.read(marketplaceListingsRemoteDsProvider);
      for (final old in await remote.listOwnUnlisted(localId)) {
        if (old.id == keep) continue;
        await remote.deleteListing(
          listingId: old.id,
          payloadPath: old.payloadPath,
        );
      }
    } catch (e) {
      debugPrint('old link snapshot cleanup failed: $e');
    }
  }

  /// Sabit paylaşım linkini (varsa) en güncel snapshot'a taşır. Best-effort:
  /// yayın / silme bunun yüzünden başarısız sayılmaz; "Share link" düğmesi
  /// linki zaten yeniden bağlar.
  Future<void> _moveShareLink(
      String itemType, String localId, String listingId) async {
    try {
      await _ref.read(marketplaceListingsRemoteDsProvider).upsertShareLink(
            itemType: itemType,
            localId: localId,
            listingId: listingId,
            create: false,
          );
    } catch (e) {
      debugPrint('share link move failed: $e');
    }
  }

  /// Reader: download a listing as a brand new local item. Returns the new
  /// local id (campaign name / template schemaId / package name).
  ///
  /// Gezinme herkese açık ama İNDİRME hesap ister: `shared-payloads` bucket'ı
  /// `authenticated` politikası altında. Burada erkenden durmak, guest'e
  /// anlamsız bir storage hatası göstermek yerine net bir mesaj verir.
  /// (Resmi katalog bu yoldan geçmez — o R2'den herkese açık iner.)
  Future<String> downloadAsNewCopy(MarketplaceListing listing) async {
    if (_ref.read(authProvider) == null) {
      throw StateError('account required to download community content');
    }
    state = const AsyncValue.loading();
    try {
      final remote = _ref.read(marketplaceListingsRemoteDsProvider);
      final payload = await remote.downloadPayload(
        listingId: listing.id,
        payloadPath: listing.payloadPath,
      );
      final newLocalId = await _importPayload(
        listing.itemType,
        listing.title,
        payload,
        listing.coverImageB64,
      );
      await _prefetchMedia(payload);

      await _ref.read(marketplaceLinksLocalDsProvider).setSource(
            itemType: listing.itemType,
            localId: newLocalId,
            source: MarketplaceSource(
              listingId: listing.id,
              syncedHash: listing.contentHash,
              syncedAt: DateTime.now().toUtc(),
              ownerUsername: listing.ownerUsername,
              ownerId: listing.ownerId,
              title: listing.title,
            ),
          );
      _ref.invalidate(marketplaceSourceProvider(
        (itemType: listing.itemType, localId: newLocalId),
      ));
      switch (listing.itemType) {
        case 'world':
          _ref.invalidate(campaignInfoListProvider);
        case 'template':
          _ref.invalidate(customTemplatesProvider);
          _ref.invalidate(allTemplatesProvider);
        case 'package':
          _ref.invalidate(packageListProvider);
        case 'character':
          _ref.invalidate(characterListProvider);
      }

      state = const AsyncValue.data(null);
      return newLocalId;
    } catch (e, st) {
      debugPrint('downloadAsNewCopy error: $e\n$st');
      state = AsyncValue.error(e, st);
      rethrow;
    }
  }

  /// İndirilen payload'daki bütün uzak medyayı **kurulum anında** diske çeker.
  ///
  /// Öncesinde medya tembeldi: ref payload'da duruyordu, bayt ancak kart ilk
  /// kez çizilirken iniyordu. Yani "indirdim" diyen kullanıcı uçağa bindiğinde
  /// dünyasını görselsiz açıyordu. Resmî katalog bunu zaten kurulumda hallediyor
  /// ([FirstPartyArtService.prefetchBundle]); community yolu etmiyordu.
  ///
  /// Kısmi başarı kasıtlı olarak zararsız: çözülemeyen ref eskisi gibi çizim
  /// anında yeniden denenir, indirme başarısız sayılmaz.
  Future<void> _prefetchMedia(Map<String, dynamic> payload) async {
    final refs = remoteMediaRefs(payload);
    if (refs.isEmpty) return;

    final progress = _ref.read(marketplaceDownloadProgressProvider.notifier);
    progress.state = (done: 0, total: refs.length);
    final resolver = _ref.read(assetRefResolverProvider);
    var done = 0, failed = 0;
    // 4'erli: tek tek 75 dosya gereksiz yavaş, hepsini birden açmak worker'ın
    // rate limit'ine koşar.
    for (var i = 0; i < refs.length; i += 4) {
      final slice = refs.sublist(i, (i + 4).clamp(0, refs.length));
      final files = await Future.wait(
        slice.map((r) async {
          try {
            return await resolver.resolve(AssetRef(r));
          } catch (_) {
            return null;
          }
        }),
      );
      failed += files.where((f) => f == null).length;
      done += slice.length;
      progress.state = (done: done, total: refs.length);
    }
    progress.state = null;
    if (failed > 0) {
      debugPrint('[marketplace] $failed/${refs.length} medya inmedi — '
          'kart çizilirken tekrar denenecek');
    }
  }

  // ── Payload (de)serialization helpers ─────────────────────────────────

  /// Resolves the local cover/banner image path for a publishable item,
  /// downsizes it to a marketplace-card thumbnail (~640 px wide), re-encodes
  /// as PNG and returns base64. Returns null when the item has no cover,
  /// the file is missing, or decoding fails.
  Future<String?> _readLocalCoverBase64(
    String itemType,
    String localId,
  ) async {
    final path = await _resolveCoverPath(itemType, localId);
    if (path == null || path.isEmpty) {
      debugPrint('marketplace cover: $itemType/$localId — no local path');
      return null;
    }
    return encodeCoverThumbnailB64(_ref.read(assetRefResolverProvider), path);
  }

  Future<String?> _resolveCoverPath(String itemType, String localId) async {
    switch (itemType) {
      case 'world':
        final data = await _ref.read(campaignRepositoryProvider).load(localId);
        return _coverFromCampaignData(data);
      case 'package':
        final data = await _ref.read(packageRepositoryProvider).load(localId);
        return _coverFromCampaignData(data);
      case 'character':
        final list = await _ref.read(characterRepositoryProvider).loadAll();
        final c = list.where((x) => x.id == localId).firstOrNull;
        return c?.entity.imagePath;
    }
    return null;
  }

  /// Campaign/package payload'larında cover path farklı kanonlarla
  /// saklanabiliyor: top-level `metadata` (settings dialog yazımı),
  /// ya da `world_schema.metadata` (`_saveToDb` kanonu). Hangisinde
  /// dolu değer varsa onu döndür.
  String? _coverFromCampaignData(Map<String, dynamic> data) {
    final topMeta = data['metadata'];
    if (topMeta is Map) {
      final p = topMeta['cover_image_path'];
      if (p is String && p.isNotEmpty) return p;
    }
    final schema = data['world_schema'];
    if (schema is Map) {
      final schemaMeta = schema['metadata'];
      if (schemaMeta is Map) {
        final p = schemaMeta['cover_image_path'];
        if (p is String && p.isNotEmpty) return p;
      }
    }
    return null;
  }

  Future<Map<String, dynamic>> _loadPayload(
    String itemType,
    String localId,
  ) async {
    switch (itemType) {
      case 'world':
        return _ref.read(campaignRepositoryProvider).load(localId);
      case 'package':
        return _ref.read(packageRepositoryProvider).load(localId);
      case 'character':
        final list = await _ref.read(characterRepositoryProvider).loadAll();
        final c = list.where((x) => x.id == localId).firstOrNull;
        if (c == null) throw StateError('Character not found: $localId');
        return {'character': c.toJson()};
    }
    throw ArgumentError('Unknown itemType: $itemType');
  }

  /// Imports a downloaded payload as a *new* local item. Returns the local
  /// id under which it was saved (campaign name / template schemaId /
  /// package name). Conflicting names get a " (imported)" suffix.
  ///
  /// [coverImageB64] — the listing's base64 cover thumbnail. When present it is
  /// materialised to a self-contained local file and set as the imported
  /// item's cover, overriding whatever (stale) `cover_image_path` the payload
  /// carried from the publisher.
  Future<String> _importPayload(
    String itemType,
    String title,
    Map<String, dynamic> payload,
    String? coverImageB64,
  ) async {
    switch (itemType) {
      case 'world':
        final name = await _uniqueCampaignName(title);
        final cover =
            await _materializeCover(coverImageB64, AppPaths.worldsDir);
        if (cover != null) {
          final meta = (payload['metadata'] as Map?)?.cast<String, dynamic>() ??
              <String, dynamic>{};
          meta['cover_image_path'] = cover;
          payload['metadata'] = meta;
        }
        // İndirilen dünya YENİ bir kimlik alır — payload yayıncının
        // `world_id`'sini taşıyor ve kendi dünyasını indiren biri onu
        // kendi kopyasının üstüne yazardı. Kartlar da: aynı ilanı ikinci kez
        // indirmek ya da kendi dünyanı indirmek aynı kart id'lerini getirir.
        final worldId = newId();
        final repo = _ref.read(campaignRepositoryProvider);
        final data = (await repo.claimIds(worldId, payload)).data;
        data['world_id'] = worldId;
        data['world_name'] = name;
        await repo.save(worldId, data);
        return worldId;
      case 'package':
        final name = await _uniquePackageName(title);
        final cover =
            await _materializeCover(coverImageB64, AppPaths.packagesDir);
        if (cover != null) {
          final meta = (payload['metadata'] as Map?)?.cast<String, dynamic>() ??
              <String, dynamic>{};
          meta['cover_image_path'] = cover;
          payload['metadata'] = meta;
        }
        await _ref.read(packageRepositoryProvider).save(name, payload);
        return name;
      case 'character':
        final raw = payload['character'];
        if (raw is! Map<String, dynamic>) {
          throw StateError('Invalid character payload: character missing');
        }
        final imported = Character.fromJson(raw);
        final now = DateTime.now().toUtc().toIso8601String();
        final charId = newId();
        final cover = await _materializeCover(
          coverImageB64,
          AppPaths.charactersDir,
        );
        final entity = imported.entity.copyWith(
          id: newId(),
          imagePath: cover ?? imported.entity.imagePath,
        );
        final fresh = imported.copyWith(
          id: charId,
          worldId: null,
          entity: entity,
          createdAt: now,
          updatedAt: now,
        );
        await _ref.read(characterRepositoryProvider).save(fresh);
        await _ref.read(characterListProvider.notifier).refresh();
        return fresh.id;
    }
    throw ArgumentError('Unknown itemType: $itemType');
  }

  /// Writes the listing's base64 cover thumbnail to a self-contained local
  /// file under [destDir] and returns its path. Best-effort — returns null
  /// when there is no cover or the decode/write fails.
  Future<String?> _materializeCover(
    String? coverImageB64,
    String destDir,
  ) async {
    if (coverImageB64 == null || coverImageB64.isEmpty) return null;
    final tmp = <String, dynamic>{
      'cover_image_data': coverImageB64,
      'cover_image_ext': '.png', // marketplace_cover_encoder always emits PNG.
    };
    return CoverImageBundler.restore(
      metadata: tmp,
      destDir: destDir,
      itemId: newId(), // Unique filename — worldsDir/packagesDir are flat.
    );
  }

  /// Aynı adı taşıyan iki dünya artık teknik olarak sorun değil (kimlik id),
  /// ama hub'da iki özdeş satır kafa karıştırıyor — indirilen dünya yine de
  /// "(imported)" ile ayrışıyor.
  Future<String> _uniqueCampaignName(String desired) async {
    final worlds = await _ref.read(campaignRepositoryProvider).listWorlds();
    return _suffixIfTaken(desired, {for (final w in worlds) w.name});
  }

  Future<String> _uniquePackageName(String desired) async {
    final repo = _ref.read(packageRepositoryProvider);
    final existing = await repo.getAvailable();
    return _suffixIfTaken(desired, existing.toSet());
  }

  String _suffixIfTaken(String desired, Set<String> taken) {
    if (!taken.contains(desired)) return desired;
    var n = 1;
    while (taken.contains('$desired (imported${n == 1 ? '' : ' $n'})')) {
      n++;
    }
    return '$desired (imported${n == 1 ? '' : ' $n'})';
  }
}

/// Payload'daki benzersiz **uzak** medya ref'leri. Anahtar adına değil değerin
/// kendisine bakar — payload şekli world/package/character arasında değişiyor
/// (aynı gerekçe: [PublishMediaPinner.isMediaRef]).
///
/// Sadece cloud + public: local path indirende zaten kırık, `dmt-art://` paket
/// kurulumunda zip ile geliyor, `dmt-content://` dünyanın medyası — yayına
/// giremez.
@visibleForTesting
List<String> remoteMediaRefs(Object? payload) {
  final out = <String>{};
  void walk(Object? node) {
    if (node is Map) {
      for (final v in node.values) {
        walk(v);
      }
    } else if (node is List) {
      for (final v in node) {
        walk(v);
      }
    } else if (node is String && node.isNotEmpty && node.length <= 1024) {
      final ref = AssetRef(node);
      if (ref.isCloud || ref.isPublic) out.add(node);
    }
  }

  walk(payload);
  return out.toList();
}

/// İndirme sırasındaki medya aşamasının ilerlemesi — `(done, total)`.
/// Null: henüz medya çekilmiyor. Sadece UI etiketi için; iş akışını etkilemez.
final marketplaceDownloadProgressProvider =
    StateProvider<({int done, int total})?>((_) => null);

final marketplaceListingNotifierProvider =
    StateNotifierProvider<MarketplaceListingNotifier, AsyncValue<void>>(
  (ref) => MarketplaceListingNotifier(ref),
);
