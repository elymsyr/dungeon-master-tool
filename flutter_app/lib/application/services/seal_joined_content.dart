import 'dart:io';

import 'package:flutter/foundation.dart';

import '../../data/database/app_database.dart';
import '../../data/database/joined_seal.dart';
import 'content_store.dart';
import 'media_seal.dart';

/// Güncellemeden önce inmiş katılınan dünya içeriğini yerinde mühürler.
/// Hiçbir satır ya da dosya silinmez; her açılışta koşar, işi kalmamışsa
/// birkaç sorgudur.
///
/// Tek istisna: anahtarı kaybolmuş satırlar (telefon yedeğinden dönme) zaten
/// okunamaz; yeniden insin diye düşürülür.
Future<void> sealJoinedContent(AppDatabase db, ContentStore store) async {
  try {
    final seal = await db.sealIfAny('$joinedWorldsSql LIMIT 1');
    if (seal == null) return;
    await _dropForeignRows(db, seal);
    final shas = <String>{};
    var rows = 0;
    for (final t in _targets) {
      rows += await _sealRows(db, seal, t, shas);
    }
    // Kendi kartlarımın da kullandığı görsel açık kalır: kendi dışa
    // aktarmam ve yüklemem onu okuyabilmeli.
    if (shas.isNotEmpty) shas.removeAll(await _ownShas(db));
    var files = 0;
    for (final sha in shas) {
      if (await _sealFile(store, seal, sha)) files++;
    }
    // Eski düz metin boş sayfalarda ve WAL'de kalmasın.
    if (rows > 0) {
      await db.customStatement('VACUUM');
      await db.customStatement('PRAGMA wal_checkpoint(TRUNCATE)');
    }
    if (rows + files > 0) {
      debugPrint('sealJoinedContent: $rows satır, $files dosya mühürlendi');
    }
  } catch (e, st) {
    // Kalan düz satırlar bir sonraki açılışta yeniden denenir.
    debugPrint('sealJoinedContent: $e\n$st');
  }
}

const _cardColumns = [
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

/// (tablo, anahtar kolonu, mühürlenen kolonlar, hangi satırlar)
const _targets = <(String, String, List<String>, String)>[
  (
    'world_entities',
    'id',
    _cardColumns,
    'world_id IN ($joinedWorldsSql)',
  ),
  (
    'package_entities',
    'id',
    _cardColumns,
    'package_id IN ($sharedPackagesSql)',
  ),
  ('packages', 'id', ['state_json'], 'id IN ($sharedPackagesSql)'),
  (
    'world_packages',
    'package_id',
    ['state_json'],
    'world_id IN ($joinedWorldsSql)',
  ),
];

final _mediaRef = RegExp(r'dmt-(?:content|asset)://[^"\\\s)]*?([0-9a-f]{64})');

Future<int> _sealRows(
  AppDatabase db,
  MediaSeal seal,
  (String, String, List<String>, String) target,
  Set<String> shas,
) async {
  final (table, key, columns, where) = target;
  final plain = [
    // Boş varsayılanlar içerik taşımaz; onlar için VACUUM koşulmasın.
    for (final c in columns)
      "($c NOT IN ('', '[]', '{}') AND substr($c, 1, 6) != '${MediaSeal.textPrefix}')",
  ].join(' OR ');
  final rows = await db
      .customSelect('SELECT $key, ${columns.join(', ')} FROM $table '
          'WHERE ($where) AND ($plain)')
      .get();
  for (final r in rows) {
    final values = [for (final c in columns) r.read<String>(c)];
    for (final v in values) {
      shas.addAll(_mediaRef.allMatches(v).map((m) => m.group(1)!));
    }
    await db.customStatement(
      'UPDATE $table SET ${[for (final c in columns) '$c = ?'].join(', ')} '
      'WHERE $key = ?',
      [for (final v in values) seal.sealText(v), r.read<String>(key)],
    );
  }
  return rows.length;
}

Future<Set<String>> _ownShas(AppDatabase db) async {
  final rows = await db
      .customSelect('SELECT image_path || images_json || fields_json AS t '
          'FROM world_entities WHERE world_id NOT IN ($joinedWorldsSql) '
          'UNION ALL SELECT image_path || images_json || fields_json '
          'FROM package_entities WHERE package_id NOT IN ($sharedPackagesSql)')
      .get();
  return {
    for (final r in rows)
      for (final m in _mediaRef.allMatches(r.read<String>('t'))) m.group(1)!,
  };
}

Future<bool> _sealFile(ContentStore store, MediaSeal seal, String sha) async {
  final file = store.binFor(sha);
  if (!await file.exists() || await MediaSeal.isSealed(file)) return false;
  final sealed = await seal.seal(await file.readAsBytes());
  // Yeniden adlandırma atomik: yarıda kalırsa düz dosya yerinde durur.
  final tmp = File('${file.path}.tmp');
  await tmp.writeAsBytes(sealed, flush: true);
  await tmp.rename(file.path);
  return true;
}

Future<void> _dropForeignRows(AppDatabase db, MediaSeal seal) async {
  if (!seal.durable) return;
  for (final (table, key, columns, where) in _targets) {
    final column = columns.last;
    final rows = await db
        .customSelect('SELECT $key, $column FROM $table WHERE ($where) '
            "AND substr($column, 1, 6) = '${MediaSeal.textPrefix}'")
        .get();
    for (final r in rows) {
      if (!seal.isForeignText(r.read<String>(column))) continue;
      await db.customStatement(
          'DELETE FROM $table WHERE $key = ?', [r.read<String>(key)]);
    }
  }
}
