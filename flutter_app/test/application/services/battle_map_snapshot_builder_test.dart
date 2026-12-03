// RAPOR-3 #1 — oyuncuya giden savaş haritası anlık görüntüsünde DM'e özel
// hiçbir şey yok: GM katmanı, ham sahne blobu, gizli token, gizli HP.
//
//   flutter test test/application/services/battle_map_snapshot_builder_test.dart --concurrency=1
//
// Anlık görüntü `world_projection` satırına olduğu gibi yazılır ve dünyanın her
// üyesi okuyabilir; oyuncu ekranının `???` yazması yetmez, sayı satırda
// durmamalı.

import 'dart:convert';

import 'package:dungeon_master_tool/application/services/battle_map_snapshot_builder.dart';
import 'package:dungeon_master_tool/domain/entities/entity.dart';
import 'package:dungeon_master_tool/domain/entities/session.dart';
import 'package:dungeon_master_tool/domain/value_objects/map_shape.dart';
import 'package:flutter_test/flutter_test.dart';

const _gmNote = 'gizli kapı: tuzak 4d10';

Encounter _encounter({bool showAllHp = false}) => Encounter(
      id: 'e1',
      combatants: const [
        Combatant(id: 'pc', name: 'Kahraman', entityId: 'pcE', hp: 31, maxHp: 40),
        Combatant(id: 'orc', name: 'Ork', entityId: 'orcE', hp: 7, maxHp: 15),
        Combatant(id: 'ghost', name: 'Gizli', entityId: 'orcE', hp: 99, maxHp: 99),
      ],
      hiddenTokenIds: const ['ghost'],
      showAllHp: showAllHp,
      sceneVectorJson: jsonEncode({
        'v': 1,
        'shapes': [
          const MapShape(
            id: 's-gm',
            kind: ShapeKind.text,
            layer: ShapeLayer.gm,
            points: [Offset(10, 10)],
            text: _gmNote,
            fontSize: 14,
          ).toJson(),
          const MapShape(
            id: 's-obj',
            kind: ShapeKind.rect,
            layer: ShapeLayer.object,
            points: [Offset(0, 0), Offset(50, 50)],
          ).toJson(),
        ],
      }),
    );

const _entities = {
  'pcE': Entity(id: 'pcE', categorySlug: 'player-character'),
  'orcE': Entity(id: 'orcE', categorySlug: 'monster'),
};

void main() {
  test('GM katmanı ve ham sahne blobu oyuncuya gitmez', () {
    final snap = BattleMapSnapshotBuilder.build(
        encounter: _encounter(), entities: _entities);

    expect(snap.sceneVectorJson, isEmpty);
    expect(snap.shapes.map((s) => s.layer), [ShapeLayer.object.index]);
    final wire = jsonEncode(snap.toJson());
    expect(wire, isNot(contains(_gmNote)));
    expect(wire, isNot(contains('sceneVectorJson')));
  });

  test('gizli token ne tokens ne boyut tablosunda yer alır', () {
    final snap = BattleMapSnapshotBuilder.build(
        encounter: _encounter(), entities: _entities);

    expect(snap.tokens.map((t) => t.id), ['pc', 'orc']);
    expect(snap.tokenSizeMultipliers.keys, isNot(contains('ghost')));
    expect(jsonEncode(snap.toJson()), isNot(contains('ghost')));
  });

  test('"tüm HP"ler kapalıyken canavar HP\'si sıfır, oyuncu karakterininki durur',
      () {
    final snap = BattleMapSnapshotBuilder.build(
        encounter: _encounter(), entities: _entities);

    final pc = snap.tokens.firstWhere((t) => t.id == 'pc');
    final orc = snap.tokens.firstWhere((t) => t.id == 'orc');
    expect((pc.hp, pc.maxHp), (31, 40));
    expect((orc.hp, orc.maxHp), (0, 0));
  });

  test('"tüm HP"ler açıkken canavar HP\'si gider', () {
    final snap = BattleMapSnapshotBuilder.build(
        encounter: _encounter(showAllHp: true), entities: _entities);

    final orc = snap.tokens.firstWhere((t) => t.id == 'orc');
    expect((orc.hp, orc.maxHp), (7, 15));
    expect(snap.showAllHp, isTrue);
  });
}
