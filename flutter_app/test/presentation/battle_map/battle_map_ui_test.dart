import 'dart:ui' as ui;

import 'package:dungeon_master_tool/application/providers/combat_provider.dart';
import 'package:dungeon_master_tool/application/services/event_bus.dart';
import 'package:dungeon_master_tool/core/config/app_paths.dart';
import 'package:dungeon_master_tool/domain/entities/schema/default_dnd5e_schema.dart';
import 'package:dungeon_master_tool/domain/entities/session.dart';
import 'package:dungeon_master_tool/domain/value_objects/grid_distance.dart';
import 'package:dungeon_master_tool/domain/value_objects/map_shape.dart';
import 'package:dungeon_master_tool/presentation/l10n/app_localizations.dart';
import 'package:dungeon_master_tool/presentation/screens/battle_map/battle_map_notifier.dart';
import 'package:dungeon_master_tool/presentation/screens/battle_map/battle_map_painter.dart';
import 'package:dungeon_master_tool/presentation/screens/battle_map/battle_map_screen.dart';
import 'package:dungeon_master_tool/presentation/theme/palettes.dart';
import 'package:dungeon_master_tool/presentation/widgets/battle_map/token_widget.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// Drives the DM's battle map the way a hand does: taps on the bar, menus and
/// options, drags on the canvas. Checks what each one did to the map.
void main() {
  AppPaths.dataRoot = '/tmp/bm_ui_test';
  AppPaths.worldsDir = '/tmp/bm_ui_test/worlds';
  final data = <String, dynamic>{'world_id': 'w'};
  late ProviderContainer c;
  late BattleMapNotifier n;
  late String id;
  late WidgetTester tester;

  // ignore: invalid_use_of_protected_member
  BattleMapState s() => n.state;
  Encounter encounter() => c.read(combatProvider).activeEncounter!;

  final canvasFinder = find.byWidgetPredicate(
      (w) => w is CustomPaint && w.painter is BattleMapPainter);

  Future<void> settle() async {
    await tester.pumpAndSettle();
    // Fog is composed with real image work.
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 40)));
    await tester.pumpAndSettle();
  }

  Future<void> pump(WidgetTester t, {Size size = const Size(1400, 900)}) async {
    tester = t;
    data
      ..clear()
      ..['world_id'] = 'w';
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    c = ProviderContainer(overrides: [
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
    c.read(combatProvider.notifier).createEncounter('e');
    id = c.read(combatProvider).activeEncounter!.id;
    await t.pumpWidget(UncontrolledProviderScope(
      container: c,
      child: MaterialApp(
        localizationsDelegates: L10n.localizationsDelegates,
        supportedLocales: L10n.supportedLocales,
        theme: ThemeData.dark().copyWith(extensions: [themePalettes['dark']!]),
        home: Scaffold(body: BattleMapScreen(encounterId: id)),
      ),
    ));
    n = c.read(battleMapProvider(id).notifier);
    await settle();
  }

  Future<void> done() async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 3)); // debounced autosaves
    c.dispose();
  }

  Future<void> tap(String label) async {
    final f = find.text(label);
    expect(f, findsWidgets, reason: 'no "$label" on screen');
    await tester.tap(f.last);
    await settle();
  }

  Offset at(double x, double y) => tester.getTopLeft(canvasFinder) + Offset(x, y);

  Future<void> drag(Offset from, Offset to) async {
    final g = await tester.startGesture(from, kind: PointerDeviceKind.mouse);
    for (var i = 1; i <= 8; i++) {
      await g.moveTo(Offset.lerp(from, to, i / 8)!);
      await tester.pump();
    }
    await g.up();
    await settle();
  }

  testWidgets('desktop: tools draw, measure, label and erase', (t) async {
    await pump(t);

    await tap('Measure');
    expect(s().activeTool, BattleMapTool.ruler);
    for (final (label, tool) in [
      ('Ruler', BattleMapTool.ruler),
      ('Circle', BattleMapTool.circle),
      ('Cone', BattleMapTool.aoeCone),
      ('Line area', BattleMapTool.aoeLine),
      ('Sphere', BattleMapTool.aoeCircle),
      ('Cube', BattleMapTool.aoeSquare),
    ]) {
      await tap(label);
      expect(s().activeTool, tool);
      final before = s().persistentMeasurements.length;
      await drag(at(200, 200), at(320, 260));
      expect(s().persistentMeasurements.length, before + 1, reason: label);
      expect(s().persistentMeasurements.last.type, tool);
    }
    // A sector takes two drags: radius, then angle.
    await tap('Sector');
    var before = s().persistentMeasurements.length;
    await drag(at(500, 300), at(620, 300));
    await drag(at(620, 300), at(600, 380));
    expect(s().persistentMeasurements.length, before + 1);
    expect(s().persistentMeasurements.last.type, BattleMapTool.aoeSector);

    await tap('Draw');
    expect(s().activeTool, BattleMapTool.draw);
    await drag(at(100, 400), at(300, 420));
    expect(s().strokes, hasLength(1));
    await tap('Line');
    await drag(at(100, 450), at(300, 450));
    await tap('Rectangle');
    await drag(at(400, 400), at(500, 480));
    expect(s().shapes.map((e) => e.kind), [ShapeKind.line, ShapeKind.rect]);
    await tap('Text');
    await tester.tapAt(at(700, 300));
    await settle();
    await tester.enterText(find.byType(TextField), 'Door');
    await tap('Add');
    expect(s().shapes.last.kind, ShapeKind.text);
    expect(s().shapes.last.text, 'Door');
    // Cancel adds nothing.
    await tester.tapAt(at(700, 500));
    await settle();
    await tap('Cancel');
    expect(s().shapes, hasLength(3));

    // The label can be dragged in the Move tool.
    await tap('Move');
    final was = s().shapes.last.points.first;
    await drag(at(705, 303), at(805, 353));
    expect(s().shapes.last.points.first, isNot(was));

    await tap('Draw'); // comes back to the last draw tool
    expect(s().activeTool, BattleMapTool.text);
    await tap('Erase');
    await drag(at(100, 450), at(300, 450));
    expect(s().shapes.map((e) => e.kind), isNot(contains(ShapeKind.line)));

    // Undo takes the erase back.
    await tap('Undo');
    expect(s().shapes.map((e) => e.kind), contains(ShapeKind.line));

    // A tap on a mark in Move deletes it.
    await tap('Move');
    before = s().persistentMeasurements.length;
    await tester.tapAt(at(260, 230));
    await settle();
    expect(s().persistentMeasurements.length, lessThan(before));

    // Keyboard.
    final shapes = s().shapes.length;
    final marks = s().persistentMeasurements.length;
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await settle();
    expect(
        (s().shapes.length, s().persistentMeasurements.length),
        isNot((shapes, marks)));
    await tap('Fog');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await settle();
    expect(s().activeTool, BattleMapTool.navigate);
    await done();
  });

  testWidgets('desktop: layers and the Clear menu', (t) async {
    await pump(t);

    Future<void> makeOneOfEach(double y) async {
      await tap('Draw');
      await tap('Pen');
      await drag(at(100, y), at(200, y));
      await tap('Rectangle');
      await drag(at(300, y), at(360, y + 40));
      await tap('Measure');
      await tap('Ruler');
      await drag(at(500, y), at(600, y));
    }

    await makeOneOfEach(200);
    // Switch layer through the chip.
    await tester.tap(find.text('Object').last);
    await settle();
    await tap('GM only');
    expect(s().activeLayer, ShapeLayer.gm);
    await makeOneOfEach(300);
    expect((s().strokes.length, s().shapes.length,
        s().persistentMeasurements.length), (2, 2, 2));
    expect(s().shapes.last.layer, ShapeLayer.gm);

    Future<void> clear(String item) async {
      await tap('Clear');
      await tap(item);
    }

    await clear('Clear pen drawing');
    expect(s().strokes.single.layer, ShapeLayer.object);
    await clear('Clear measurements');
    expect(s().persistentMeasurements.single.layer, ShapeLayer.object);
    await clear('Clear shapes and text');
    expect(s().shapes.single.layer, ShapeLayer.object);
    await clear('Clear everything');
    expect((s().strokes.length, s().shapes.length,
        s().persistentMeasurements.length), (0, 0, 0));
    await tap('Undo');
    expect((s().strokes.length, s().shapes.length,
        s().persistentMeasurements.length), (1, 1, 1));
    await done();
  });

  testWidgets('desktop: fog shapes, cover all and reveal all', (t) async {
    await pump(t);
    await tap('Fog');
    expect(s().activeTool, BattleMapTool.fogErase);
    await tap('Cover all');
    expect(s().fogImage, isNotNull);
    for (final shape in ['Freehand', 'Rectangle', 'Circle']) {
      await tap(shape);
      final before = s().fogImage;
      await drag(at(200, 200), at(300, 300));
      expect(identical(s().fogImage, before), isFalse, reason: shape);
    }
    expect(s().fogShape, FogShape.circle);
    await tap('Cover');
    expect(s().activeTool, BattleMapTool.fogAdd);
    Future<int> alpha() async {
      final d = await tester.runAsync(() => s()
          .fogImage!
          .toByteData(format: ui.ImageByteFormat.rawRgba));
      return d!.getUint8((1000 * 2048 + 1000) * 4 + 3);
    }

    await tap('Reveal all');
    expect(await alpha(), 0);
    await tap('Undo');
    expect(await alpha(), 255);
    await done();
  });

  testWidgets('desktop: grid menu, alignment and advanced settings', (t) async {
    await pump(t);
    Future<void> menu(String item) async {
      if (find.text(item).evaluate().isEmpty) await tap('Grid');
      await tap(item);
    }

    final visible = s().gridVisible;
    await menu('Show grid');
    expect(s().gridVisible, !visible);
    final snap = s().gridSnap;
    await menu('Snap to Grid');
    expect(s().gridSnap, !snap);

    final across = (s().canvasWidth / s().cellSize).round();
    final row = find.ancestor(
        of: find.text('Squares across'), matching: find.byType(Row));
    await tester.tap(
        find.descendant(of: row.first, matching: find.byIcon(Icons.add)));
    await settle();
    expect((s().canvasWidth / s().cellSize).round(), across + 1);
    await tester.tap(
        find.descendant(of: row.first, matching: find.byIcon(Icons.remove)));
    await settle();
    expect((s().canvasWidth / s().cellSize).round(), across);

    // Advanced is closed until asked for.
    expect(find.text('Feet / Cell'), findsNothing);
    await menu('Advanced');
    final feet = s().feetPerCell;
    Future<void> step(String label, IconData icon) async {
      final r = find.ancestor(of: find.text(label), matching: find.byType(Row));
      await tester
          .tap(find.descendant(of: r.first, matching: find.byIcon(icon)));
      await settle();
    }

    await step('Feet / Cell', Icons.add);
    expect(s().feetPerCell, feet + 1);
    final cell = s().cellSize.round();
    await step('Square size (px)', Icons.add);
    expect(s().cellSize, cell + 1);
    await tap('5-10-5');
    expect(diagonalRuleFromInt(s().diagonalRule), DiagonalRule.fiveTenFive);
    if (!s().gridVisible) await tap('Show grid');
    await tap('Coordinates');
    expect(s().gridCoordinates, isTrue);

    await tap('Line up with the map');
    expect(s().activeTool, BattleMapTool.gridAlign);
    await drag(at(200, 200), at(300, 300));
    final aligned = s().cellSize;
    final offset = s().gridOffset;
    expect(aligned, closeTo(100 / n.viewTransform.value.scale, 1));
    expect(find.text('Squares in box'), findsNothing);
    await tap('Advanced');
    await tester.tap(find.byIcon(Icons.arrow_forward));
    await settle();
    expect(s().gridOffset, isNot(offset));
    final box = find.ancestor(
        of: find.text('Squares in box'), matching: find.byType(Row));
    await tester.tap(
        find.descendant(of: box.first, matching: find.byIcon(Icons.add)));
    await settle();
    expect(s().cellSize, closeTo(aligned / 2, 0.01));
    await tap('Reset');
    expect(s().gridOffset, Offset.zero);
    await tap('Done');
    expect(s().activeTool, BattleMapTool.navigate);
    expect(encounter().gridSize, s().cellSize.round());
    await done();
  });

  testWidgets('desktop: players menu, map fit, zoom and pan', (t) async {
    await pump(t);
    await tap('Players');
    final hp = s().showAllHp;
    await tap('Players see monster HP');
    expect(s().showAllHp, !hp);
    final hud = s().hideTokenHud;
    await tap('HP bar and conditions under tokens');
    expect(s().hideTokenHud, !hud);
    final token = s().tokenSize;
    await tester.drag(find.byType(Slider), const Offset(60, 0));
    await settle();
    expect(s().tokenSize, greaterThan(token));
    expect(encounter().tokenSize, s().tokenSize);
    await tap('Players'); // closes

    final home = n.viewTransform.value;
    await drag(at(400, 400), at(500, 450));
    expect(n.viewTransform.value.panOffset, isNot(home.panOffset));
    await tester.sendEventToBinding(PointerScrollEvent(
        position: at(400, 400), scrollDelta: const Offset(0, -120)));
    await settle();
    expect(n.viewTransform.value.scale, greaterThan(home.scale));
    await tap('Map');
    expect(find.text('Open Map Image'), findsOneWidget);
    expect(find.text('Add Map'), findsOneWidget);
    await tap('Fit to screen');
    // The whole map, centred.
    final view = tester.getSize(canvasFinder);
    final fit = view.shortestSide / s().canvasWidth;
    expect(n.viewTransform.value.scale, closeTo(fit, 0.001));
    await done();
  });

  testWidgets('desktop: a token is dragged, snaps, trails and undoes',
      (t) async {
    await pump(t);
    c.read(combatProvider.notifier).addDirectRow('Goblin', stats: {'hp': '9'});
    await settle();
    final token = find.byType(TokenWidget);
    expect(token, findsOneWidget);
    final cid = encounter().combatants.single.id;
    final start = s().tokenPositions[cid]!;
    final from = tester.getCenter(token);
    await drag(from, from + const Offset(150, 90));
    final moved = s().tokenPositions[cid]!;
    expect(moved, isNot(start));
    expect(n.tokenMoves.value, contains(cid));
    expect(find.textContaining(' ft · '), findsOneWidget);
    await tap('Undo');
    expect(s().tokenPositions[cid], start);

    // The menu: damage, hide, remove.
    await tester.longPress(token);
    await settle();
    if (find.text('Damage').evaluate().isEmpty) {
      await tester.tap(token, buttons: kSecondaryButton);
      await settle();
    }
    await tap('Damage');
    expect(encounter().combatants.single.hp, 4);
    await tap('Heal');
    expect(encounter().combatants.single.hp, 9);
    await tap('Hide');
    expect(encounter().hiddenTokenIds, contains(cid));
    await tap('Reveal');
    expect(encounter().hiddenTokenIds, isEmpty);
    await tap('Remove');
    expect(encounter().combatants, isEmpty);
    expect(find.byType(TokenWidget), findsNothing);
    await done();
  });

  testWidgets('phone: bar, More sheet and options all fit and work',
      (t) async {
    await pump(t, size: const Size(360, 740));
    expect(find.text('Grid'), findsNothing); // lives under More
    await tap('Measure');
    await tap('Cone');
    expect(s().activeTool, BattleMapTool.aoeCone);
    await tap('Draw');
    await tap('Rectangle');
    await drag(at(60, 200), at(200, 300));
    expect(s().shapes, hasLength(1));
    await tap('Fog');
    await tap('Cover all');
    expect(s().fogImage, isNotNull);
    await tap('Move');

    final visible = s().gridVisible;
    await tap('More');
    await tap('Show grid');
    expect(s().gridVisible, !visible);
    await tap('Players see monster HP');
    await tester.ensureVisible(find.text('Line up with the map'));
    await tap('Line up with the map');
    expect(s().activeTool, BattleMapTool.gridAlign);
    await tap('Advanced');
    expect(find.text('Squares in box'), findsOneWidget);
    await tap('Done');
    await tap('More');
    await tester.ensureVisible(find.text('Clear everything'));
    await tap('Clear everything');
    expect(s().shapes, isEmpty);
    expect(s().fogImage, isNotNull, reason: 'fog revealed, not dropped');
    await done();
  });
}
