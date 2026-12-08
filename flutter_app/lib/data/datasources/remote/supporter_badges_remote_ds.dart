import 'package:supabase_flutter/supabase_flutter.dart';

/// Badge kinds (migration 119/120/122/123), in display order. member /
/// mystery / ultra come from Patreon; stargazer (starred the repo),
/// pathfinder (forked it) and contributor (2+ issues closed as completed)
/// from GitHub. Any of them can also be manual.
enum SupporterTier { member, mystery, ultra, stargazer, pathfinder, contributor, herald }

SupporterTier? supporterTierFromString(String? s) =>
    SupporterTier.values.where((t) => t.name == s).firstOrNull;

/// Where a badge came from: an admin, or one of the automations.
enum BadgeSource { manual, patreon, github, newsletter }

/// One badge a user holds; [shown] = the user chose to display it (migration 124).
typedef HeldBadge = ({SupporterTier tier, BadgeSource source, bool shown});

List<HeldBadge> _parseBadges(Iterable<dynamic> rows) => [
  for (final b in rows.cast<Map>())
    if (supporterTierFromString(b['tier']?.toString()) case final tier?)
      (
        tier: tier,
        source: BadgeSource.values
                .where((s) => s.name == b['source'])
                .firstOrNull ??
            BadgeSource.manual,
        shown: b['shown'] != false,
      ),
]..sort((a, b) => a.tier.index.compareTo(b.tier.index));

/// A profile with the badges it holds (possibly none).
class SupporterBadgeRow {
  final String userId;
  final String username;
  final String? displayName;
  final String? avatarUrl;
  final List<HeldBadge> badges;

  const SupporterBadgeRow({
    required this.userId,
    required this.username,
    this.displayName,
    this.avatarUrl,
    this.badges = const [],
  });
}

/// `supporter_badges` (one row per user and badge): anyone reads shown badges
/// (hidden ones only their owner and admins), writes only
/// via `admin_set_supporter_badge` (admin-only, audit-logged) and the
/// Patreon / GitHub automations.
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
          'supporter_badges(tier, source, shown)',
        )
        .ilike('username', '%$q%')
        .order('username')
        .limit(30);
    return rows
        .map(
          (r) => SupporterBadgeRow(
            userId: r['user_id'].toString(),
            username: (r['username'] ?? '').toString(),
            displayName: r['display_name']?.toString(),
            avatarUrl: r['avatar_url']?.toString(),
            badges: _parseBadges((r['supporter_badges'] as List?) ?? const []),
          ),
        )
        .toList();
  }

  /// Everyone who holds a badge, most recent grant first.
  Future<List<SupporterBadgeRow>> listHolders() async {
    final rows = await _client
        .from('supporter_badges')
        .select(
          'user_id, tier, source, shown, '
          'profiles(username, display_name, avatar_url)',
        )
        .order('granted_at', ascending: false);
    final byUser = <String, List<Map<String, dynamic>>>{};
    for (final r in rows) {
      (byUser[r['user_id'].toString()] ??= []).add(r);
    }
    return [
      for (final MapEntry(key: userId, value: held) in byUser.entries)
        SupporterBadgeRow(
          userId: userId,
          username: ((held.first['profiles'] as Map?)?['username'] ?? '')
              .toString(),
          displayName: (held.first['profiles'] as Map?)?['display_name']
              ?.toString(),
          avatarUrl: (held.first['profiles'] as Map?)?['avatar_url']
              ?.toString(),
          badges: _parseBadges(held),
        ),
    ];
  }

  /// Gives ([grant]) or takes away one badge. A granted badge is manual.
  Future<void> setBadge(
    String userId,
    SupporterTier tier, {
    required bool grant,
  }) => _client.rpc(
    'admin_set_supporter_badge',
    params: {'p_target': userId, 'p_tier': tier.name, 'p_grant': grant},
  );

  /// Shows or hides one of the signed-in user's own badges.
  Future<void> setMyBadgeShown(SupporterTier tier, bool shown) => _client.rpc(
    'set_my_badge_shown',
    params: {'p_tier': tier.name, 'p_shown': shown},
  );
}
