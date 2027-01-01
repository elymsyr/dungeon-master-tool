import 'package:drift/drift.dart';

import '../../application/services/media_seal.dart';
import 'app_database.dart';

/// Oyuncu olarak katıldığım dünyalar.
const joinedWorldsSql =
    "SELECT world_id FROM world_members WHERE role = 'player'";

/// O dünyalara paylaşılan paketlerin yerel satır id'leri.
const sharedPackagesSql = 'SELECT p.id FROM packages p '
    'JOIN world_packages wp ON wp.package_name = p.name '
    'WHERE wp.world_id IN ($joinedWorldsSql)';

/// DAO'ların mühür kararı: satır DM'in içeriği ise mühür, değilse null.
extension JoinedSeal on AppDatabase {
  Future<MediaSeal?> sealIfAny(String sql, [String? arg]) async {
    final hit = await customSelect(
      sql,
      variables: [if (arg != null) Variable<String>(arg)],
    ).get();
    return hit.isEmpty ? null : MediaSeal.instance();
  }

  Future<MediaSeal?> worldSeal(String worldId) =>
      sealIfAny('$joinedWorldsSql AND world_id = ?', worldId);

  Future<MediaSeal?> packageSeal(String packageId) =>
      sealIfAny('$sharedPackagesSql AND p.id = ?', packageId);

  Future<MediaSeal?> packageNameSeal(String name) => sealIfAny(
      'SELECT 1 FROM world_packages WHERE package_name = ? '
      'AND world_id IN ($joinedWorldsSql)',
      name);
}

/// Ham SQL ile yazılan kart satırı için aynı kolonlar.
const sealedCardColumns = [
  'name',
  'source',
  'description',
  'image_path',
  'images_json',
  'tags_json',
  'dm_notes',
  'pdfs_json',
  'fields_json',
];

Map<String, Object?> sealCardRow(MediaSeal seal, Map<String, Object?> row) => {
      for (final e in row.entries)
        e.key: sealedCardColumns.contains(e.key) && e.value is String
            ? seal.sealText(e.value as String)
            : e.value,
    };

Value<String> _sealed(MediaSeal seal, Value<String> v) =>
    v.present ? Value(seal.sealText(v.value)) : v;

WorldEntitiesCompanion sealWorldEntity(
        MediaSeal seal, WorldEntitiesCompanion r) =>
    r.copyWith(
      name: _sealed(seal, r.name),
      source: _sealed(seal, r.source),
      description: _sealed(seal, r.description),
      imagePath: _sealed(seal, r.imagePath),
      imagesJson: _sealed(seal, r.imagesJson),
      tagsJson: _sealed(seal, r.tagsJson),
      dmNotes: _sealed(seal, r.dmNotes),
      pdfsJson: _sealed(seal, r.pdfsJson),
      fieldsJson: _sealed(seal, r.fieldsJson),
    );

PackageEntitiesCompanion sealPackageEntity(
        MediaSeal seal, PackageEntitiesCompanion r) =>
    r.copyWith(
      name: _sealed(seal, r.name),
      source: _sealed(seal, r.source),
      description: _sealed(seal, r.description),
      imagePath: _sealed(seal, r.imagePath),
      imagesJson: _sealed(seal, r.imagesJson),
      tagsJson: _sealed(seal, r.tagsJson),
      dmNotes: _sealed(seal, r.dmNotes),
      pdfsJson: _sealed(seal, r.pdfsJson),
      fieldsJson: _sealed(seal, r.fieldsJson),
    );

PackagesCompanion sealPackage(MediaSeal seal, PackagesCompanion r) =>
    r.copyWith(stateJson: _sealed(seal, r.stateJson));

WorldPackagesCompanion sealWorldPackage(
        MediaSeal seal, WorldPackagesCompanion r) =>
    r.copyWith(stateJson: _sealed(seal, r.stateJson));
