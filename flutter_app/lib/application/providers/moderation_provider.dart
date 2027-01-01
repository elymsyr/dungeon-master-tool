import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config/supabase_config.dart';
import '../../core/utils/cached_provider.dart';
import '../../data/datasources/remote/moderation_remote_ds.dart';
import 'auth_provider.dart';
import 'follows_provider.dart';
import 'marketplace_listing_provider.dart';
import 'profile_provider.dart';
import 'social_providers.dart';

final moderationDsProvider = Provider<ModerationRemoteDataSource>(
    (_) => ModerationRemoteDataSource());

/// Engellediklerim: userId → kullanıcı adı. Gönderi/ilan/mesaj süzmesini
/// sunucu yapar (migration 135); bu liste düğmeler, arama ve sohbet listesi
/// için.
final blockedUsersProvider = FutureProvider<Map<String, String>>((ref) async {
  if (!SupabaseConfig.isConfigured) return const {};
  if (ref.watch(authProvider) == null) return const {};
  try {
    return await ref.read(moderationDsProvider).blockedUsers();
  } catch (_) {
    // Çevrimdışı ya da migration henüz yok: liste boş kabul edilir.
    return const {};
  }
});

/// Engelle / engeli kaldır, sonra süzülmüş listeleri tazele.
Future<void> setUserBlocked(
  WidgetRef ref,
  String userId, {
  required bool blocked,
}) async {
  final ds = ref.read(moderationDsProvider);
  blocked ? await ds.block(userId) : await ds.unblock(userId);
  for (final prefix in const [
    'feed:',
    'marketplace:',
    'gameListings:',
    'userPosts:',
    'profileSearch:',
    'userListings:',
    'userGameListings:',
    'discover:',
    'profile:',
  ]) {
    invalidateCachePrefix(prefix);
  }
  for (final key in const [
    'conversations',
    'totalUnread',
    'suggestedUsers',
    'marketplacePlayers',
    'packageListingsByName',
    'currentProfile',
  ]) {
    invalidateCache(key);
  }
  ref
    ..invalidate(blockedUsersProvider)
    ..invalidate(feedProvider)
    ..invalidate(marketplaceProvider)
    ..invalidate(openGameListingsProvider)
    ..invalidate(userPostsProvider)
    ..invalidate(userMarketplaceListingsProvider)
    ..invalidate(userGameListingsProvider)
    ..invalidate(myConversationsProvider)
    ..invalidate(totalUnreadCountProvider)
    ..invalidate(suggestedUsersProvider)
    ..invalidate(profileSearchProvider)
    ..invalidate(discoverPeopleProvider)
    ..invalidate(marketplacePlayersProvider)
    ..invalidate(isFollowingProvider)
    ..invalidate(currentProfileProvider)
    ..invalidate(profileByIdProvider);
}

/// Admin paneli. Parametre: `'open'` ya da null (hepsi).
final adminReportsProvider = FutureProvider.autoDispose
    .family<List<ContentReport>, String?>((ref, status) {
  return ref.read(moderationDsProvider).adminReports(status);
});
