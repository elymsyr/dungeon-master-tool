import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/utils/parse_utils.dart';

class AdminUserSummary {
  final String userId;
  final String? email;
  final String? username;
  final String provider;
  final DateTime createdAt;
  final bool isBanned;
  final int storageBytes;
  final DateTime? lastActiveAt;
  final String? appVersion;
  final String? platform;
  final bool onlineRestricted;
  final String? onlineRestrictedReason;

  const AdminUserSummary({
    required this.userId,
    required this.email,
    required this.username,
    required this.provider,
    required this.createdAt,
    required this.isBanned,
    required this.storageBytes,
    required this.lastActiveAt,
    this.appVersion,
    this.platform,
    this.onlineRestricted = false,
    this.onlineRestrictedReason,
  });

  factory AdminUserSummary.fromRow(Map<String, dynamic> row) => AdminUserSummary(
        userId: row['user_id'] as String,
        email: row['email'] as String?,
        username: row['username'] as String?,
        provider: (row['provider'] as String?) ?? 'email',
        createdAt: parseIsoOrNow(row['created_at']),
        isBanned: row['is_banned'] as bool? ?? false,
        storageBytes: (row['storage_bytes'] as num?)?.toInt() ?? 0,
        lastActiveAt: parseIsoOrNull(row['last_active_at']),
        appVersion: row['app_version'] as String?,
        platform: row['platform'] as String?,
        onlineRestricted: row['online_restricted'] as bool? ?? false,
        onlineRestrictedReason: row['online_restricted_reason'] as String?,
      );
}

class BannedUserEntry {
  final String userId;
  final String? email;
  final String? username;
  final String? reason;
  final DateTime bannedAt;

  const BannedUserEntry({
    required this.userId,
    required this.email,
    required this.username,
    required this.reason,
    required this.bannedAt,
  });

  factory BannedUserEntry.fromRow(Map<String, dynamic> row) => BannedUserEntry(
        userId: row['user_id'] as String,
        email: row['email'] as String?,
        username: row['username'] as String?,
        reason: row['reason'] as String?,
        bannedAt: parseIsoOrNow(row['banned_at']),
      );
}

class NewsletterSubscriber {
  final String id;
  final String email;
  final String source;
  final DateTime createdAt;

  const NewsletterSubscriber({
    required this.id,
    required this.email,
    required this.source,
    required this.createdAt,
  });

  factory NewsletterSubscriber.fromRow(Map<String, dynamic> row) =>
      NewsletterSubscriber(
        id: row['id'] as String,
        email: row['email'] as String,
        source: row['source'] as String,
        createdAt: parseIsoOrNow(row['created_at']),
      );
}

class RestrictedUserEntry {
  final String userId;
  final String? email;
  final String? username;
  final String? reason;
  final DateTime? restrictedAt;

  const RestrictedUserEntry({
    required this.userId,
    required this.email,
    required this.username,
    required this.reason,
    required this.restrictedAt,
  });

  factory RestrictedUserEntry.fromRow(Map<String, dynamic> row) =>
      RestrictedUserEntry(
        userId: row['user_id'] as String,
        email: row['email'] as String?,
        username: row['username'] as String?,
        reason: row['reason'] as String?,
        restrictedAt: parseIsoOrNull(row['restricted_at']),
      );
}

class StorageBucketStat {
  final String bucketId;
  final int objectCount;
  final int usedBytes;

  const StorageBucketStat({
    required this.bucketId,
    required this.objectCount,
    required this.usedBytes,
  });

  factory StorageBucketStat.fromRow(Map<String, dynamic> row) => StorageBucketStat(
        bucketId: row['bucket_id'] as String,
        objectCount: (row['object_count'] as num).toInt(),
        usedBytes: (row['used_bytes'] as num).toInt(),
      );
}

/// R2'nin anlık durumu — `get_r2_pool_stats()` (099). İki kullanıcı tek
/// toplam tavanı paylaşıyor: marketplace (`pub/`) ve dünya medyası
/// (`worlds/`). Supabase `storage.objects`'i sayan [StorageBucketStat]'ın R2
/// karşılığı; admin Storage sekmesi ikisini yan yana gösterir.
class R2PoolStats {
  const R2PoolStats({
    required this.capBytes,
    required this.pinnedUsed,
    required this.pinnedObjects,
    required this.dedupSavedBytes,
    required this.worldMediaUsed,
    required this.worldMediaObjects,
    required this.worldCount,
    required this.evictQueueDepth,
  });

  final int capBytes;
  final int pinnedUsed;
  final int pinnedObjects;
  final int dedupSavedBytes;
  final int worldMediaUsed;
  final int worldMediaObjects;
  final int worldCount;
  final int evictQueueDepth;

  factory R2PoolStats.fromJson(Map<String, dynamic> j) {
    final pinned = (j['pinned'] as Map?)?.cast<String, dynamic>() ?? const {};
    final wm = (j['world_media'] as Map?)?.cast<String, dynamic>() ?? const {};
    int n(Object? v) => (v as num?)?.toInt() ?? 0;
    return R2PoolStats(
      capBytes: n(j['cap_bytes']),
      pinnedUsed: n(pinned['used_bytes']),
      pinnedObjects: n(pinned['object_count']),
      dedupSavedBytes: n(pinned['dedup_saved_bytes']),
      worldMediaUsed: n(wm['used_bytes']),
      worldMediaObjects: n(wm['object_count']),
      worldCount: n(wm['world_count']),
      evictQueueDepth: n(j['evict_queue_depth']),
    );
  }
}

/// Mevcut kullanıcının online restriction durumu. `am_i_online_restricted` RPC
/// sonucundan türetilir.
class OnlineRestriction {
  final bool restricted;
  final String? reason;
  final DateTime? restrictedAt;
  const OnlineRestriction({
    required this.restricted,
    this.reason,
    this.restrictedAt,
  });

  static const none = OnlineRestriction(restricted: false);
}

/// Admin moderation dashboard'u için post/listing satırları.
class AdminPostRow {
  final String id;
  final String authorId;
  final String authorName;
  final String? body;
  final String? imageUrl;
  final int sizeBytes;
  final DateTime createdAt;

  const AdminPostRow({
    required this.id,
    required this.authorId,
    required this.authorName,
    required this.body,
    required this.imageUrl,
    required this.sizeBytes,
    required this.createdAt,
  });

  factory AdminPostRow.fromRow(Map<String, dynamic> row) => AdminPostRow(
        id: row['id'] as String,
        authorId: row['author_id'] as String,
        authorName: (row['author_name'] as String?) ?? '',
        body: row['body'] as String?,
        imageUrl: row['image_url'] as String?,
        sizeBytes: (row['size_bytes'] as num?)?.toInt() ?? 0,
        createdAt: parseIsoOrNow(row['created_at']),
      );
}

class AdminGameListingRow {
  final String id;
  final String ownerId;
  final String ownerName;
  final String title;
  final String? system;
  final bool isOpen;
  final DateTime createdAt;

  const AdminGameListingRow({
    required this.id,
    required this.ownerId,
    required this.ownerName,
    required this.title,
    required this.system,
    required this.isOpen,
    required this.createdAt,
  });

  factory AdminGameListingRow.fromRow(Map<String, dynamic> row) =>
      AdminGameListingRow(
        id: row['id'] as String,
        ownerId: row['owner_id'] as String,
        ownerName: (row['owner_name'] as String?) ?? '',
        title: (row['title'] as String?) ?? '',
        system: row['system'] as String?,
        isOpen: row['is_open'] as bool? ?? true,
        createdAt: parseIsoOrNow(row['created_at']),
      );
}

class AdminMarketplaceListingRow {
  final String id;
  final String ownerId;
  final String ownerName;
  final String itemType;
  final String title;
  final String? language;
  final int sizeBytes;
  final DateTime createdAt;

  const AdminMarketplaceListingRow({
    required this.id,
    required this.ownerId,
    required this.ownerName,
    required this.itemType,
    required this.title,
    required this.language,
    required this.sizeBytes,
    required this.createdAt,
  });

  factory AdminMarketplaceListingRow.fromRow(Map<String, dynamic> row) =>
      AdminMarketplaceListingRow(
        id: row['id'] as String,
        ownerId: row['owner_id'] as String,
        ownerName: (row['owner_name'] as String?) ?? '',
        itemType: (row['item_type'] as String?) ?? '',
        title: (row['title'] as String?) ?? '',
        language: row['language'] as String?,
        sizeBytes: (row['size_bytes'] as num?)?.toInt() ?? 0,
        createdAt: parseIsoOrNow(row['created_at']),
      );
}

class AdminAuditLogEntry {
  final int id;
  final String? adminId;
  final String? adminName;
  final String action;
  final String? targetUserId;
  final String? targetUserName;
  final String? targetEntityId;
  final String? reason;
  final DateTime createdAt;

  const AdminAuditLogEntry({
    required this.id,
    required this.adminId,
    required this.adminName,
    required this.action,
    required this.targetUserId,
    required this.targetUserName,
    required this.targetEntityId,
    required this.reason,
    required this.createdAt,
  });

  factory AdminAuditLogEntry.fromRow(Map<String, dynamic> row) =>
      AdminAuditLogEntry(
        id: (row['id'] as num).toInt(),
        adminId: row['admin_id'] as String?,
        adminName: row['admin_name'] as String?,
        action: (row['action'] as String?) ?? '',
        targetUserId: row['target_user_id'] as String?,
        targetUserName: row['target_user_name'] as String?,
        targetEntityId: row['target_entity_id'] as String?,
        reason: row['reason'] as String?,
        createdAt: parseIsoOrNow(row['created_at']),
      );
}

/// Admin paneli için user listesi, ban yönetimi, online restriction ve
/// içerik moderasyonu. Tüm RPC'ler server tarafında `is_admin()` ile korunur.
class AdminUsersRemoteDataSource {
  SupabaseClient get _client => Supabase.instance.client;

  Future<List<AdminUserSummary>> fetchAllUsers() async {
    final res = await _client.rpc('get_all_users_summary');
    return (res as List).cast<Map<String, dynamic>>().map(AdminUserSummary.fromRow).toList();
  }

  Future<List<AdminUserSummary>> searchUsers(String query) async {
    final res = await _client.rpc('search_users', params: {'p_query': query});
    return (res as List).cast<Map<String, dynamic>>().map(AdminUserSummary.fromRow).toList();
  }

  Future<void> banUser(String userId, String? reason) async {
    // 1) RPC: ban kaydı + tüm online veri cleanup (posts/messages/likes/follows/
    //    game listings/marketplace listings/bug reports). Profil kaydı
    //    korunur ama anonimleştirilir. Detay: migration 023.
    await _client.rpc('ban_user', params: {
      'p_target': userId,
      'p_reason': reason ?? '',
    });
    // 2) Storage temizliği — Supabase storage.objects üzerinde doğrudan SQL
    //    DELETE'i engellediği için Storage API üzerinden yapılır.
    //    Migration 008 admin kullanıcılara campaign-backups için DELETE izni verir.
    try {
      final storage = _client.storage.from('campaign-backups');
      final objects = await storage.list(path: userId);
      if (objects.isNotEmpty) {
        final paths = objects.map((o) => '$userId/${o.name}').toList();
        await storage.remove(paths);
      }
    } catch (e) {
      // Storage cleanup best-effort; ban kaydı yine de açılmış olacak.
      debugPrint('Ban storage cleanup warning for $userId: $e');
    }
  }

  Future<void> unbanUser(String userId) async {
    await _client.rpc('unban_user', params: {'p_target': userId});
  }

  /// Bülten (116) — admin listesi / silme.
  Future<List<NewsletterSubscriber>> fetchNewsletterSubscribers() async {
    final res = await _client.rpc('get_newsletter_subscribers');
    return (res as List).cast<Map<String, dynamic>>().map(NewsletterSubscriber.fromRow).toList();
  }

  Future<void> removeNewsletterSubscriber(String id) async {
    await _client.rpc('remove_newsletter_subscriber', params: {'p_id': id});
  }

  /// Bülten — oturum açık kullanıcının kendi aboneliği.
  Future<bool> myNewsletterStatus() async =>
      await _client.rpc('newsletter_status_self') == true;

  Future<void> setMyNewsletter(bool subscribed) async {
    await _client.rpc(subscribed ? 'newsletter_subscribe_self' : 'newsletter_unsubscribe_self');
  }

  Future<List<BannedUserEntry>> fetchBannedUsers() async {
    final res = await _client.rpc('get_banned_users');
    return (res as List).cast<Map<String, dynamic>>().map(BannedUserEntry.fromRow).toList();
  }

  Future<List<StorageBucketStat>> fetchStorageStats() async {
    final res = await _client.rpc('get_system_storage_stats');
    return (res as List).cast<Map<String, dynamic>>().map(StorageBucketStat.fromRow).toList();
  }

  /// R2 istatistikleri (`pinned` / `world_media`) — admin Storage sekmesi.
  Future<R2PoolStats> fetchR2PoolStats() async {
    final res = await _client.rpc('get_r2_pool_stats');
    return R2PoolStats.fromJson((res as Map).cast<String, dynamic>());
  }

  // ── Online restriction ────────────────────────────────────────────────────

  /// Kullanıcıya online yasağı koy / kaldır.
  Future<void> setOnlineRestriction({
    required String userId,
    required bool restricted,
    String? reason,
  }) async {
    await _client.rpc('set_online_restriction', params: {
      'p_target': userId,
      'p_restricted': restricted,
      'p_reason': reason,
    });
  }

  /// Restricted users listesi.
  Future<List<RestrictedUserEntry>> fetchRestrictedUsers() async {
    final res = await _client.rpc('get_restricted_users');
    return (res as List)
        .cast<Map<String, dynamic>>()
        .map(RestrictedUserEntry.fromRow)
        .toList();
  }

  /// Mevcut oturumun restrict durumu (kullanıcı tarafı).
  Future<OnlineRestriction> amIOnlineRestricted() async {
    try {
      final res = await _client.rpc('am_i_online_restricted');
      final rows = (res as List?) ?? const [];
      if (rows.isEmpty) return OnlineRestriction.none;
      final row = rows.first as Map<String, dynamic>;
      final flag = row['is_restricted'] as bool? ?? false;
      if (!flag) return OnlineRestriction.none;
      return OnlineRestriction(
        restricted: true,
        reason: row['reason'] as String?,
        restrictedAt: parseIsoOrNull(row['restricted_at']),
      );
    } catch (_) {
      return OnlineRestriction.none;
    }
  }

  // ── Admin moderation: içerik silme ────────────────────────────────────────

  Future<void> adminDeletePost(String postId) async {
    await _client.rpc('admin_delete_post', params: {'p_post': postId});
  }

  Future<void> adminDeleteMarketplaceListing({
    required String listingId,
    String? payloadPath,
  }) async {
    await _client
        .rpc('admin_delete_marketplace_listing', params: {'p_listing': listingId});
    if (payloadPath != null && payloadPath.isNotEmpty) {
      try {
        await _client.storage.from('shared-payloads').remove([payloadPath]);
      } catch (_) {
        // Best-effort storage cleanup.
      }
    }
  }

  Future<void> adminDeleteGameListing(String listingId) async {
    await _client
        .rpc('admin_delete_game_listing', params: {'p_listing': listingId});
  }

  Future<void> adminDeleteMessage(String messageId) async {
    await _client.rpc('admin_delete_message', params: {'p_message': messageId});
  }

  // ── Admin listelemeler ────────────────────────────────────────────────────

  Future<List<AdminPostRow>> fetchAllPosts({int limit = 200}) async {
    final res = await _client.rpc('admin_list_posts', params: {'p_limit': limit});
    return (res as List)
        .cast<Map<String, dynamic>>()
        .map(AdminPostRow.fromRow)
        .toList();
  }

  Future<List<AdminGameListingRow>> fetchAllGameListings({int limit = 200}) async {
    final res = await _client
        .rpc('admin_list_game_listings', params: {'p_limit': limit});
    return (res as List)
        .cast<Map<String, dynamic>>()
        .map(AdminGameListingRow.fromRow)
        .toList();
  }

  Future<List<AdminMarketplaceListingRow>> fetchAllMarketplaceListings({
    int limit = 200,
  }) async {
    final res = await _client.rpc('admin_list_marketplace_listings', params: {
      'p_limit': limit,
    });
    return (res as List)
        .cast<Map<String, dynamic>>()
        .map(AdminMarketplaceListingRow.fromRow)
        .toList();
  }

  Future<List<AdminAuditLogEntry>> fetchAuditLog({
    String? action,
    int limit = 200,
  }) async {
    final res = await _client.rpc('admin_list_audit_log', params: {
      'p_limit': limit,
      'p_action': action,
    });
    return (res as List)
        .cast<Map<String, dynamic>>()
        .map(AdminAuditLogEntry.fromRow)
        .toList();
  }
}
