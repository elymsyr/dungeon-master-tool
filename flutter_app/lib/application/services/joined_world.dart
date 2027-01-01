import '../../data/database/app_database.dart';

/// Oyuncu olarak katılınan dünyanın içeriği DM'indir: kopyalanmaz, `.dmtz`
/// olarak dışa aktarılmaz, yayınlanmaz. DM'in o dünyaya paylaştığı paketler
/// de aynı.
///
/// İşaret yerel `world_members` satırıdır (rol `player`), yani çevrimdışıyken
/// de geçerli. Dünyadan ayrılınca satır dünyayla birlikte silinir.
Future<void> markJoinedWorld(AppDatabase db, String worldId, String userId) =>
    db.worldMembersDao.into(db.worldMembers).insertOnConflictUpdate(
        WorldMembersCompanion.insert(
            worldId: worldId, userId: userId, role: 'player'));

Future<bool> isJoinedWorld(AppDatabase db, String worldId) async =>
    (await db.worldMembersDao.playerWorldIds().get()).contains(worldId);

/// Yerel paket adları arasında, katıldığım bir dünyadan gelenler.
Future<Set<String>> sharedToMePackageNames(AppDatabase db) async {
  final joined = (await db.worldMembersDao.playerWorldIds().get()).toSet();
  if (joined.isEmpty) return const {};
  return {
    for (final r in await db.worldPackagesDao.getAll())
      if (joined.contains(r.worldId)) r.packageName,
  };
}

/// [type] (`world` / `package`) [idOrName] dışarı verilemez mi? Dışa aktarma,
/// kopyalama ve yayın yollarının ortak kapısı; diğer türlere dokunmaz.
Future<bool> isNotMineToShare(
        AppDatabase db, String type, String idOrName) async =>
    switch (type) {
      'world' => isJoinedWorld(db, idOrName),
      'package' => (await sharedToMePackageNames(db)).contains(idOrName),
      _ => false,
    };
