import 'package:supabase_flutter/supabase_flutter.dart';

/// Patreon supporter badge tiers (migration 119, member: 120). Free and Base Supporter get member.
enum SupporterTier { member, mystery, ultra }

SupporterTier? supporterTierFromString(String? s) =>
    SupporterTier.values.where((t) => t.name == s).firstOrNull;

/// A profile with its badge, if it has one.
class SupporterBadgeRow {
  final String userId;
  final String username;
  final String? displayName;
  final String? avatarUrl;
  final SupporterTier? tier;

  /// Badge came from the Patreon automation (migration 120), not an admin.
  final bool fromPatreon;

  const SupporterBadgeRow({
    required this.userId,
    required this.username,
    this.displayName,
    this.avatarUrl,
    this.tier,
    this.fromPatreon = false,
  });
}

/// `supporter_badges`: anyone reads, writes only via
/// `admin_set_supporter_badge` (admin-only, audit-logged).
class SupporterBadgesRemoteDataSource {
  SupabaseClient get _client => Supabase.instance.client;

  /// Profiles whose username contains [query].
  Future<List<SupporterBadgeRow>> searchUsers(String query) async {
    final q = query.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9_]'), '');
    if (q.isEmpty) return const [];
    final rows = await _client
        .from('profiles')
        .select(
          'user_id, username, display_name, avatar_url, '
          'supporter_badges(tier, source)',
        )
        .ilike('username', '%$q%')
        .order('username')
        .limit(30);
    return rows.map((r) {
      // One-to-one embed: PostgREST may return an object or a list.
      final b = r['supporter_badges'];
      final badge = b is List ? (b.isEmpty ? null : b.first) : b;
      return SupporterBadgeRow(
        userId: r['user_id'].toString(),
        username: (r['username'] ?? '').toString(),
        displayName: r['display_name']?.toString(),
        avatarUrl: r['avatar_url']?.toString(),
        tier: supporterTierFromString((badge as Map?)?['tier']?.toString()),
        fromPatreon: badge?['source'] == 'patreon',
      );
    }).toList();
  }

  /// Everyone who currently holds a badge, newest grant first.
  Future<List<SupporterBadgeRow>> listHolders() async {
    final rows = await _client
        .from('supporter_badges')
        .select('user_id, tier, source, profiles(username, display_name, avatar_url)')
        .order('granted_at', ascending: false);
    return rows.map((r) {
      final p = (r['profiles'] as Map?) ?? const {};
      return SupporterBadgeRow(
        userId: r['user_id'].toString(),
        username: (p['username'] ?? '').toString(),
        displayName: p['display_name']?.toString(),
        avatarUrl: p['avatar_url']?.toString(),
        tier: supporterTierFromString(r['tier']?.toString()),
        fromPatreon: r['source'] == 'patreon',
      );
    }).toList();
  }

  /// [tier] null removes the badge.
  Future<void> setBadge(String userId, SupporterTier? tier) => _client.rpc(
    'admin_set_supporter_badge',
    params: {'p_target': userId, 'p_tier': tier?.name},
  );
}
