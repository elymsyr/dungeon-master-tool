import 'dart:io';
import 'dart:ui' as ui;

import 'package:dungeon_master_tool/domain/entities/schema/default_dnd5e_schema.dart';
import 'package:dungeon_master_tool/application/providers/combat_provider.dart';
import 'package:dungeon_master_tool/application/services/asset_ref_resolver.dart';
import 'package:dungeon_master_tool/domain/value_objects/asset_ref.dart';
import 'package:dungeon_master_tool/application/services/battle_map_snapshot_builder.dart';
import 'package:dungeon_master_tool/application/services/event_bus.dart';
import 'package:dungeon_master_tool/domain/entities/projection/battle_map_snapshot.dart';
import 'package:dungeon_master_tool/domain/entities/session.dart';
import 'package:dungeon_master_tool/domain/value_objects/map_image.dart';
import 'package:dungeon_master_tool/domain/value_objects/map_shape.dart';
import 'package:dungeon_master_tool/presentation/screens/battle_map/battle_map_notifier.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _LocalFiles implements AssetRefResolver {
  @override
  Future<File?> resolve(AssetRef ref) async {
    final file = File(ref.raw);
    return await file.exists() ? file : null;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// A real combat notifier over an in-memory world: saves land in [data].
class _Harness {
  final data = <String, dynamic>{'world_id': 'w'};
  late final ProviderContainer container;
  late final String encounterId;
  late final BattleMapNotifier map;

  _Harness() {
    container = ProviderContainer(overrides: [
      assetRefResolverProvider.overrideWithValue(_LocalFiles()),
      combatProvider.overrideWith((_) => CombatNotifier(
            () => {},
            () => generateDefaultDnd5eSchema(),
            () => [],
            () => data,
            AppEventBus(),
            (_) async {},
            (_) async {},
            () => true,
          )),
    ]);
    addTearDown(container.dispose);
    combat.createEncounter('e');
    encounterId = encounter.id;
    final sub = container.listen(battleMapProvider(encounterId), (_, _) {});
    addTearDown(sub.close);
    map = container.read(battleMapProvider(encounterId).notifier);
    // What the screen does: every encounter change is offered to the notifier.
    final echo = container.listen(
      combatProvider.select((s) => s.activeEncounter),
      (_, next) => map.syncFromEncounter(next!),
    );
    addTearDown(echo.close);
  }

  CombatNotifier get combat => container.read(combatProvider.notifier);
  Encounter get encounter => container.read(combatProvider).activeEncounter!;
  BattleMapState get state => container.read(battleMapProvider(encounterId));
}

Future<String> _png(Directory dir, int w, int h) async {
  final recorder = ui.PictureRecorder();
  Canvas(recorder).drawRect(Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()),
      Paint()..color = Colors.red);
  final img = await recorder.endRecording().toImage(w, h);
  final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
  final file = File('${dir.path}/token.png');
  await file.writeAsBytes(bytes!.buffer.asUint8List());
  return file.path;
}

Future<double> _alphaAt(ui.Image img, int x, int y) async {
  final data = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
  return data!.getUint8((y * img.width + x) * 4 + 3) / 255;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('grid', () {
    test('columns give an exact fractional cell; old clients get it rounded',
        () {
      final h = _Harness();
      h.map.setGridColumns(30);
      expect(h.state.cellSize, closeTo(2048 / 30, 1e-9));
      expect(h.encounter.gridSize, 68);
      expect(h.encounter.gridCell, closeTo(2048 / 30, 1e-9));

      // A whole size drops the fraction again.
      h.map.setGridSize(60);
      expect(h.encounter.gridCell, 0);
      expect(h.state.cellSize, 60);
    });

    test('drawing a square aligns cell and offset, and the DM can fine-tune',
        () {
      final h = _Harness();
      h.map.setTool(BattleMapTool.gridAlign);
      h.map.startAlign(const Offset(212, 130));
      h.map.updateAlign(const Offset(352, 270));
      h.map.endAlign();
      expect(h.state.cellSize, 140);
      expect(h.state.gridOffset, const Offset(72, 130));
      expect(h.state.gridVisible, isTrue);

      // "The box spans two squares."
      h.map.setAlignSquares(2);
      expect(h.state.cellSize, 70);
      expect(h.state.gridOffset, const Offset(2, 60));
      h.map.nudgeGrid(const Offset(-3, 0));
      expect(h.encounter.gridOffsetX, 69);
      h.map.resetAlignment();
      expect(h.encounter.gridOffsetX, 0);
      expect(h.state.cellSize, 70);

      // A tap is not a square.
      h.map.startAlign(const Offset(10, 10));
      h.map.endAlign();
      expect(h.state.cellSize, 70);
      expect(h.state.alignBox, isNull);
    });

    test('tokens stay one square big when the square changes', () {
      final h = _Harness();
      h.map.setGridSize(70);
      expect(h.state.tokenSize, 70);
      expect(h.encounter.tokenSize, 70);
      // A token size the DM picked keeps its ratio to the square.
      h.map.setGlobalTokenSize(35);
      h.map.setGridSize(100);
      expect(h.state.tokenSize, 50);
    });

    test('a quick-added row gets its numbers into the table', () {
      final h = _Harness();
      h.combat.addDirectRow('Goblin', stats: {'hp': '9'});
      final row = h.encounter.combatants.single;
      expect(row.stats, containsPair('hp', '9'));
      expect(row.stats, containsPair('max_hp', '9'));
      expect(row.stats, containsPair('ac', '10'));
    });

    test('a snapped 1×1 token sits inside a square, a 2×2 one on the lines',
        () {
      final h = _Harness();
      h.map.setGridSize(100);
      h.map.moveToken('a', const Offset(130, 170));
      h.map.snapTokenToGrid('a');
      expect(h.state.tokenPositions['a'], const Offset(150, 150));
      h.map.setTokenSizeMultiplier('a', 4); // 4 × 50 px = two cells
      h.map.snapTokenToGrid('a');
      expect(h.state.tokenPositions['a'], const Offset(200, 200));
    });
  });

  group('undo', () {
    test('takes back shapes, marks, strokes and token moves, newest first',
        () async {
      final h = _Harness();
      final map = h.map;
      expect(map.canUndo, isFalse);

      map.setTool(BattleMapTool.rect);
      map.startShapeDraft(const Offset(0, 0), ShapeKind.rect);
      map.updateShapeDraft(const Offset(100, 100));
      map.commitShapeDraft();

      map.setTool(BattleMapTool.ruler);
      map.startMeasurement(const Offset(0, 0));
      map.updateMeasurement(const Offset(200, 0));
      map.commitMeasurement();

      map.dragTokenMove('a', const Offset(300, 0),
          from: Offset.zero, radius: 25, color: Colors.red);
      map.moveToken('a', const Offset(300, 0));
      map.endTokenMove('a', const Offset(300, 0));

      map.setTool(BattleMapTool.draw);
      map.startAnnotationStroke(const Offset(0, 0));
      map.continueAnnotationStroke(const Offset(90, 90));
      map.endAnnotationStroke();
      expect(h.state.strokes, hasLength(1));

      await map.undo();
      expect(h.state.strokes, isEmpty);
      await map.undo();
      expect(h.state.tokenPositions['a'], Offset.zero);
      await map.undo();
      expect(h.state.persistentMeasurements, isEmpty);
      expect(h.state.shapes, hasLength(1));
      await map.undo();
      expect(h.state.shapes, isEmpty);
      expect(map.canUndo, isFalse);
    });

    test('a token whose trail was dropped is skipped', () async {
      final h = _Harness();
      h.map.setTool(BattleMapTool.rect);
      h.map.startShapeDraft(Offset.zero, ShapeKind.rect);
      h.map.updateShapeDraft(const Offset(50, 50));
      h.map.commitShapeDraft();
      h.map.dragTokenMove('a', const Offset(90, 0),
          from: Offset.zero, radius: 25, color: Colors.red);
      h.map.moveToken('a', const Offset(90, 0));
      h.map.endTokenMove('a', const Offset(90, 0));
      h.map.clearTokenMoves(); // a new round

      await h.map.undo();
      expect(h.state.shapes, isEmpty);
      expect(h.state.tokenPositions['a'], const Offset(90, 0));
    });

    test('rectangle fog, reveal and "clear everything" can all be taken back',
        () async {
      final h = _Harness();
      final map = h.map;
      await map.fillFog();
      map.setTool(BattleMapTool.fogErase);
      map.setFogShape(FogShape.rect);
      map.startFogDraft(const Offset(100, 100));
      map.continueFogDraft(const Offset(300, 200));
      await map.commitFogDraft();
      expect(await _alphaAt(h.state.fogImage!, 200, 150), 0);
      expect(await _alphaAt(h.state.fogImage!, 50, 50), 1);

      await map.undo();
      expect(await _alphaAt(h.state.fogImage!, 200, 150), 1);

      await map.clearAll();
      expect(await _alphaAt(h.state.fogImage!, 200, 150), 0);
      await map.undo();
      expect(await _alphaAt(h.state.fogImage!, 200, 150), 1);
      await map.undo(); // the first fill
      expect(h.state.fogImage, isNull);
    });

    test('circle fog is centred on where the drag began', () async {
      final h = _Harness();
      h.map.setTool(BattleMapTool.fogAdd);
      h.map.setFogShape(FogShape.circle);
      h.map.startFogDraft(const Offset(500, 500));
      h.map.continueFogDraft(const Offset(600, 500));
      await h.map.commitFogDraft();
      expect(await _alphaAt(h.state.fogImage!, 500, 500), 1);
      expect(await _alphaAt(h.state.fogImage!, 500, 420), 1);
      expect(await _alphaAt(h.state.fogImage!, 590, 590), 0);
    });
  });

  group('pictures', () {
    late Directory dir;
    setUp(() async => dir = await Directory.systemTemp.createTemp('bm_img'));
    tearDown(() => dir.delete(recursive: true));

    test('add, hide, lock, duplicate, delete — persisted and undoable',
        () async {
      final h = _Harness();
      final map = h.map;
      expect(await map.addImage(await _png(dir, 200, 100)), isTrue);
      final image = h.state.images.single;
      // Two cells on the longer side, shape kept, selected for moving.
      expect((image.width, image.height), (100.0, 50.0));
      expect(h.state.selectedImageId, image.id);
      expect(h.encounter.mapImages, hasLength(1));

      map.toggleImageHidden(image.id);
      expect(h.state.images.single.hidden, isTrue);
      expect(h.encounter.mapImages.single['hidden'], true);

      map.toggleImageLocked(image.id);
      map.duplicateImage(image.id);
      expect(h.state.images, hasLength(2));
      expect(h.state.images.last.locked, isFalse);
      map.deleteImage(image.id);
      expect(h.state.images, hasLength(1));

      await map.undo();
      expect(h.state.images, hasLength(2));
      await map.undo(); // duplicate
      await map.undo(); // lock
      await map.undo(); // hide
      expect(h.state.images.single.hidden, isFalse);
      expect(h.encounter.mapImages.single.containsKey('hidden'), isFalse);
      await map.undo(); // add
      expect(h.encounter.mapImages, isEmpty);
    });

    test('a drag is one undo step, and one that moved nothing leaves none',
        () async {
      final h = _Harness();
      await h.map.addImage(await _png(dir, 100, 100));
      final image = h.state.images.single;
      h.map.beginImageEdit();
      h.map.endImageEdit(snap: true); // a tap
      h.map.beginImageEdit();
      for (var i = 1; i <= 5; i++) {
        h.map.updateImage(
            image.copyWith(center: image.center + Offset(i * 10, 0)));
      }
      h.map.endImageEdit();
      expect(h.encounter.mapImages.single['x'], image.center.dx + 50);
      await h.map.undo();
      expect(h.state.images.single, image);
      await h.map.undo();
      expect(h.state.images, isEmpty);
    });

    test('an unreadable file adds nothing', () async {
      final h = _Harness();
      expect(await h.map.addImage('${dir.path}/missing.png'), isFalse);
      expect(h.state.images, isEmpty);
    });

    test('players get neither hidden pictures nor the old grid', () {
      const shown = MapImage(
          id: 'a', path: '/x/a.png', center: Offset(10, 10), width: 5, height: 5);
      final encounter = Encounter(
        id: 'e',
        gridSize: 68,
        gridCell: 68.27,
        gridOffsetX: 12,
        mapImages: [
          shown.toJson(),
          shown.copyWith(id: 'b', hidden: true).toJson(),
        ],
      );
      final snap = BattleMapSnapshotBuilder.build(
        encounter: encounter,
        entities: const {},
        schema: null,
      );
      expect(snap.images, [shown]);
      // Survives the trip to the player window / the cloud.
      final back = BattleMapSnapshot.fromJson(snap.toJson());
      expect(back.images, [shown]);
      expect((back.grid.cell, back.grid.offset), (68.27, const Offset(12, 0)));
    });

    test('a saved encounter keeps its pictures and alignment', () {
      final e = Encounter(
          id: 'e',
          gridCell: 68.27,
          gridOffsetY: 4,
          mapImages: [
            const MapImage(
                    id: 'a',
                    path: '/x/a.png',
                    center: Offset(1, 2),
                    width: 3,
                    height: 4,
                    rotation: 1,
                    locked: true)
                .toJson(),
            {'id': 'broken'},
          ]);
      final back = Encounter.fromJson(e.toJson());
      expect(back.gridCell, 68.27);
      expect(back.gridOffsetY, 4);
      final images = MapImage.parseList(back.mapImages);
      expect(images.single.rotation, 1);
      expect(images.single.locked, isTrue);
    });
  });

  test('hit testing follows the rotation', () {
    const image = MapImage(
        id: 'a',
        path: 'p.png',
        center: Offset(100, 100),
        width: 100,
        height: 20,
        rotation: 1.5707963267948966);
    expect(image.contains(const Offset(100, 145)), isTrue);
    expect(image.contains(const Offset(145, 100)), isFalse);
  });
}
