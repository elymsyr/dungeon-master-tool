import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/joined_world.dart';
import '../../data/database/database_provider.dart';
import 'package_provider.dart';

/// Oyuncu olarak katıldığım dünyalar ve oradan gelen paketler — hub'ın
/// kopyala / dışa aktar / paylaş düğmeleri bunlara kapalı.
final joinedWorldIdsProvider = StreamProvider<Set<String>>((ref) => ref
    .watch(appDatabaseProvider)
    .worldMembersDao
    .playerWorldIds()
    .watch()
    .map((ids) => ids.toSet()));

final sharedToMePackagesProvider = FutureProvider<Set<String>>((ref) {
  ref.watch(joinedWorldIdsProvider);
  ref.watch(packageListProvider);
  return sharedToMePackageNames(ref.watch(appDatabaseProvider));
});
