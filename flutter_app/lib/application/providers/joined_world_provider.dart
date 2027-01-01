import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/joined_world.dart';
import '../../data/database/database_provider.dart';
import 'package_provider.dart';
import '../services/content_store.dart';
import '../services/seal_joined_content.dart';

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

/// Katılınan dünya kümesi belli olunca (oturumun veritabanı açıldı, hub
/// rolleri işaretledi) önceden inmiş düz içeriği mühürler. Koşular sıraya
/// girer; kalan iş yoksa birkaç sorgudur.
final joinedContentSealProvider = Provider<void>((ref) {
  final joined = ref.watch(joinedWorldIdsProvider).valueOrNull;
  if (joined == null || joined.isEmpty) return;
  final db = ref.read(appDatabaseProvider);
  final store = ref.read(contentStoreProvider);
  _sealing = _sealing.then((_) => sealJoinedContent(db, store));
});

Future<void> _sealing = Future.value();
