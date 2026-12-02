import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config/supabase_config.dart';
import '../../data/datasources/remote/supporter_badges_remote_ds.dart';
import 'auth_provider.dart';
import 'connectivity_provider.dart';

final supporterBadgesDataSourceProvider =
    Provider<SupporterBadgesRemoteDataSource>(
      (ref) => SupporterBadgesRemoteDataSource(),
    );

/// userId → badges (display order; hidden ones only for the signed-in user,
/// or everyone's for an admin) for every holder,
/// read by the in-app badges and the settings badge picker. One query kept
/// for the session; re-runs on reconnect and after an admin edit.
// ponytail: whole holder set in memory; embed tier per profile query if
// holders ever reach the thousands.
final supporterTiersProvider =
    FutureProvider<Map<String, List<HeldBadge>>>((
  ref,
) async {
  if (!SupabaseConfig.isConfigured) return const {};
  ref.watch(connectivityStreamProvider.select((v) => v.valueOrNull));
  // RLS returns hidden badges only to their owner (and admins): refetch per user.
  ref.watch(authProvider.select((a) => a?.uid));
  final rows = await guardedNetwork(
    ref,
    () => ref.read(supporterBadgesDataSourceProvider).listHolders(),
  );
  return {for (final r in rows) r.userId: r.badges};
});

/// Current badge holders (admin panel); empty in an offline build.
final supporterBadgeHoldersProvider =
    FutureProvider.autoDispose<List<SupporterBadgeRow>>((ref) async {
      if (!SupabaseConfig.isConfigured) return const [];
      return ref.watch(supporterBadgesDataSourceProvider).listHolders();
    });

/// Username search for the badges admin tab.
final supporterBadgeSearchProvider = FutureProvider.autoDispose
    .family<List<SupporterBadgeRow>, String>((ref, query) async {
      if (!SupabaseConfig.isConfigured) return const [];
      return ref.watch(supporterBadgesDataSourceProvider).searchUsers(query);
    });
