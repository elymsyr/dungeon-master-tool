// A released database opened by this tree: nothing may be lost. See README.md.
//
//   cd flutter_app && flutter test test/upgrade/database_upgrade_test.dart

import 'dart:io';
import 'dart:typed_data';

import 'package:dungeon_master_tool/application/services/media_seal.dart';
import 'package:dungeon_master_tool/core/config/app_paths.dart';
import 'package:dungeon_master_tool/data/database/app_database.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart' as raw;

import '../support/test_database.dart';

/// table → rows, each row column → value.
typedef _Dump = Map<String, List<Map<String, Object?>>>;

_Dump _dump(raw.Database db) => {
      for (final t in db.select(
          "SELECT name FROM sqlite_master WHERE type = 'table' "
          "AND name NOT LIKE 'sqlite_%'"))
        t['name'] as String: [
          for (final r in db.select('SELECT * FROM "${t['name']}"'))
            Map<String, Object?>.of(r),
        ],
    };

void main() {
  final fixtures = Directory('test/upgrade/fixtures')
      .listSync()
      .whereType<File>()
      .where((f) => f.path.endsWith('.sql'))
      .toList()
    ..sort((a, b) => a.path.compareTo(b.path));

  test('there is a fixture to upgrade from', () {
    expect(fixtures, isNotEmpty);
  });

  for (final fixture in fixtures) {
    test('${p.basename(fixture.path)} opens with nothing lost', () async {
      registerSqliteFallback();
      // The second world in a fixture is a joined one, so the open also runs
      // the sealing pass over its content; no OS keystore under `flutter test`.
      MediaSeal.testInstance = MediaSeal(Uint8List(32)..fillRange(0, 32, 7));
      addTearDown(() => MediaSeal.testInstance = null);
      final tmp = await Directory.systemTemp.createTemp('upgrade');
      addTearDown(() async {
        try {
          await tmp.delete(recursive: true);
        } catch (_) {}
      });
      AppPaths.dataRoot = tmp.path;
      AppPaths.worldsDir = p.join(tmp.path, 'worlds');

      // What the released app left on disk, including the marker it writes.
      final dbDir = Directory(p.join(tmp.path, 'db'))..createSync();
      final file = File(p.join(dbDir.path, 'dmt.sqlite'));
      final seed = raw.sqlite3.open(file.path)
        ..execute(fixture.readAsStringSync())
        // The app drops trash older than 30 days by design; keep it young.
        ..execute('UPDATE trash_items SET deleted_at = '
            '${DateTime.now().millisecondsSinceEpoch ~/ 1000}');
      final before = _dump(seed);
      seed.dispose();
      File(p.join(dbDir.path, '.v12_cut_applied')).writeAsStringSync('fixture');

      final db = AppDatabase.forUser(null);
      // Typed reads: a column added without a migration fails here.
      for (final table in db.allTables) {
        final rows = await db.select(table).get();
        expect(rows.length,
            greaterThanOrEqualTo(before[table.actualTableName]?.length ?? 0),
            reason: '${table.actualTableName}: rows went missing');
      }
      await db.close();

      expect(
          dbDir.listSync().where((e) => e.path.contains('.legacy.')), isEmpty,
          reason: 'the database was set aside and replaced with an empty one');

      final opened = raw.sqlite3.open(file.path);
      final after = _dump(opened);
      opened.dispose();
      for (final MapEntry(key: table, value: rows) in before.entries) {
        expect(after.keys, contains(table), reason: 'table $table dropped');
        for (final row in rows) {
          // A joined world's content is stored sealed after the open.
          expect(
            after[table]!.any((a) =>
                row.entries.every((e) => _same(_opened(a[e.key]), e.value))),
            isTrue,
            reason: '$table lost or changed a row: $row',
          );
        }
      }
    });
  }
}

Object? _opened(Object? v) => v is String ? MediaSeal.openText(v) : v;

bool _same(Object? a, Object? b) =>
    a is List && b is List ? a.join(',') == b.join(',') : a == b;
