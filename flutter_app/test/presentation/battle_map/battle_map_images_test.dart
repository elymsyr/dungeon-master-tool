import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:dungeon_master_tool/application/providers/combat_provider.dart';
import 'package:dungeon_master_tool/application/services/asset_ref_resolver.dart';
import 'package:dungeon_master_tool/application/services/battle_map_snapshot_builder.dart';
import 'package:dungeon_master_tool/application/services/event_bus.dart';
import 'package:dungeon_master_tool/application/services/map_image_upload.dart';
import 'package:dungeon_master_tool/application/services/projection_output_online.dart';
import 'package:dungeon_master_tool/core/config/app_paths.dart';
import 'package:dungeon_master_tool/domain/entities/schema/default_dnd5e_schema.dart';
import 'package:dungeon_master_tool/domain/value_objects/asset_ref.dart';
import 'package:dungeon_master_tool/domain/value_objects/map_image.dart';
import 'package:dungeon_master_tool/domain/value_objects/map_shape.dart';
import 'package:dungeon_master_tool/presentation/l10n/app_localizations.dart';
import 'package:dungeon_master_tool/presentation/screens/battle_map/battle_map_notifier.dart';
import 'package:dungeon_master_tool/presentation/screens/battle_map/battle_map_painter.dart';
import 'package:dungeon_master_tool/presentation/screens/battle_map/battle_map_screen.dart';
import 'package:dungeon_master_tool/presentation/theme/palettes.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _LocalFiles implements AssetRefResolver {
  @override
  Future<File?> resolve(AssetRef ref) async {
    final file = File(ref.raw);
    return file.existsSync() ? file : null;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<String> _noise(Directory dir, String name, int w, int h) async {
  final rnd = math.Random(1);
  final pixels = Uint8List(w * h * 4);
  for (var i = 0; i < pixels.length; i++) {
    pixels[i] = i % 4 == 3 ? 255 : rnd.nextInt(256);
  }
  final buffer = await ui.ImmutableBuffer.fromUint8List(pixels);
  final codec = await ui.ImageDescriptor.raw(buffer,
          width: w, height: h, pixelFormat: ui.PixelFormat.rgba8888)
      .instantiateCodec();
  final image = (await codec.getNextFrame()).image;
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  final file = File('${dir.path}/$name.png');
  await file.writeAsBytes(data!.buffer.asUint8List());
  return file.path;
}

void main() {
  late Directory dir;
  setUpAll(() {
    AppPaths.dataRoot = '/tmp/bm_img_test';
    AppPaths.worldsDir = '/tmp/bm_img_test/worlds';
  });
  setUp(() async => dir = await Directory.systemTemp.createTemp('bm_pic'));
  tearDown(() => dir.delete(recursive: true));

  testWidgets('a picture too heavy for the cloud is redrawn smaller',
      (t) async {
    await t.runAsync(() async {
      final big = await _noise(dir, 'ogre', 600, 300);
      final size = await File(big).length();
      expect(await fitMapImageForCloud(big, maxBytes: size), big);
      final small = await fitMapImageForCloud(big, maxBytes: size ~/ 3);
      expect(small, isNot(big));
      expect(small, endsWith('ogre.png'));
      expect(await File(small).length(), lessThanOrEqualTo(size ~/ 3));
      final descriptor = await ui.ImageDescriptor.encoded(
          await ui.ImmutableBuffer.fromFilePath(small));
      expect(descriptor.width, descriptor.height * 2);
      final broken = File('${dir.path}/broken.png')
        ..writeAsBytesSync(List.filled(100, 7));
      expect(await fitMapImageForCloud(broken.path, maxBytes: 10), broken.path);
    });
  });

  testWidgets('players get the published ref of shown pictures only',
      (t) async {
    const shown = MapImage(
        id: 'a', path: '/w/media/a.png', center: Offset.zero, width: 9, height: 9);
    final data = <String, dynamic>{'world_id': 'w'};
    final c = ProviderContainer(overrides: [
      combatProvider.overrideWith((_) => CombatNotifier(
          () => {},
          () => generateDefaultDnd5eSchema(),
          () => [],
          () => data,
          AppEventBus(),
          (_) async {},
          (_) async {},
          () => true)),
    ]);
    final combat = c.read(combatProvider.notifier)..createEncounter('e');
    final snapshot = BattleMapSnapshotBuilder.build(
      encounter: c.read(combatProvider).activeEncounter!.copyWith(mapImages: [
        shown.toJson(),
        shown
            .copyWith(id: 'b', path: '/w/media/secret.png', hidden: true)
            .toJson(),
      ]),
      entities: const {},
      schema: null,
    );
    final uploaded = <String>[];
    final sent = await t.runAsync(() => withPublishedMedia(snapshot.toJson(),
        (path) async {
      uploaded.add(path);
      return 'dmt-content://abc.png';
    }));
    expect(uploaded, ['/w/media/a.png']);
    final images = (sent as Map)['images'] as List;
    expect(images.single['path'], 'dmt-content://abc.png');
    expect('$sent', isNot(contains('secret')));
    expect(combat, isNotNull);
    await t.pump(const Duration(seconds: 3));
    c.dispose();
  });

  testWidgets('place from the library, then move, resize, rotate and edit it',
      (t) async {
    t.view.physicalSize = const Size(1400, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final data = <String, dynamic>{'world_id': 'w'};
    final c = ProviderContainer(overrides: [
      assetRefResolverProvider.overrideWithValue(_LocalFiles()),
      combatProvider.overrideWith((_) => CombatNotifier(
          () => {},
          () => generateDefaultDnd5eSchema(),
          () => [],
          () => data,
          AppEventBus(),
          (_) async {},
          (_) async {},
          () => true)),
    ]);
    c.read(combatProvider.notifier).createEncounter('e');
    final id = c.read(combatProvider).activeEncounter!.id;
    await t.pumpWidget(UncontrolledProviderScope(
      container: c,
      child: MaterialApp(
        localizationsDelegates: L10n.localizationsDelegates,
        supportedLocales: L10n.supportedLocales,
        theme: ThemeData.dark().copyWith(extensions: [themePalettes['dark']!]),
        home: Scaffold(body: BattleMapScreen(encounterId: id)),
      ),
    ));
    await t.pumpAndSettle();
    final n = c.read(battleMapProvider(id).notifier);
    // ignore: invalid_use_of_protected_member
    BattleMapState s() => n.state;

    Future<void> settle() async {
      await t.pumpAndSettle();
      await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 60)));
      await t.pumpAndSettle();
    }

    await t.runAsync(
        () async => n.addImage(await _noise(dir, 'tree', 200, 200)));
    await settle();
    final canvas = find.byWidgetPredicate(
        (w) => w is CustomPaint && w.painter is BattleMapPainter);
    Offset at(Offset onMap) =>
        t.getTopLeft(canvas) + n.canvasToScreen(onMap);

    Future<void> drag(Offset from, Offset to) async {
      final g = await t.startGesture(from, kind: PointerDeviceKind.mouse);
      for (var i = 1; i <= 8; i++) {
        await g.moveTo(Offset.lerp(from, to, i / 8)!);
        await t.pump();
      }
      await g.up();
      await settle();
    }

    Future<void> tap(String label) async {
      await t.tap(find.text(label).last);
      await settle();
    }

    MapImage image() => s().images.first;

    // Just placed: selected, with its options.
    expect(find.text('Duplicate'), findsOneWidget);
    s().gridSnap ? n.setGridSnap(false) : null;
    await settle();

    var was = image();
    await drag(at(was.center), at(was.center) + const Offset(80, 40));
    expect((image().center - was.center - const Offset(80, 40)).distance,
        lessThan(2));

    was = image();
    final corner = was.center + Offset(was.width / 2, was.height / 2);
    await drag(at(corner), at(corner) + const Offset(50, 50));
    expect(image().width, greaterThan(was.width + 50));
    expect(image().center, was.center);

    was = image();
    final knob = t.getTopLeft(canvas) +
        imageHandles(was, n.viewTransform.value).rotate;
    await drag(knob, at(was.center) + Offset((knob - at(was.center)).distance, 0));
    expect(image().rotation, closeTo(math.pi / 2, 0.01));

    await tap('Hide');
    expect(image().hidden, isTrue);
    await tap('Reveal');
    expect(image().hidden, isFalse);
    await tap('Lock');
    expect(image().locked, isTrue);
    was = image();
    await drag(at(was.center), at(was.center) + const Offset(80, 40));
    expect(image().center, was.center, reason: 'locked stays put');
    // The drag panned the map instead; a tap picks a locked one to unlock it.
    await t.tapAt(at(was.center));
    await settle();
    expect(s().selectedImageId, was.id);
    await tap('Unlock');
    await tap('Duplicate');
    expect(s().images, hasLength(2));
    final copy = s().images.last.id;
    await tap('Done');
    expect(s().selectedImageId, isNull);
    expect(find.text('Duplicate'), findsNothing);
    // A spot the copy on top does not cover.
    await t.tapAt(at(was.center - const Offset(80, 80)));
    await settle();
    await t.pump();
    await tap('To front');
    expect(s().images.last.id, was.id);
    await tap('Delete');
    expect(s().images.map((i) => i.id), [copy]);

    // Delete key and Escape.
    await t.tapAt(at(s().images.single.center));
    await settle();
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await settle();
    expect(s().selectedImageId, isNull);
    await t.tapAt(at(s().images.single.center));
    await settle();
    await t.sendKeyEvent(LogicalKeyboardKey.delete);
    await settle();
    expect(s().images, isEmpty);
    expect(c.read(combatProvider).activeEncounter!.mapImages, isEmpty);

    // Everything drawn survives a fresh notifier (app restart).
    await t.runAsync(
        () async => n.addImage(await _noise(dir, 'rock', 100, 100)));
    n.setTool(BattleMapTool.rect);
    n.startShapeDraft(Offset.zero, ShapeKind.rect);
    n.updateShapeDraft(const Offset(80, 80));
    n.commitShapeDraft();
    n.setTool(BattleMapTool.draw);
    n.startAnnotationStroke(Offset.zero);
    n.continueAnnotationStroke(const Offset(50, 50));
    n.endAnnotationStroke();
    n.setTool(BattleMapTool.ruler);
    n.startMeasurement(Offset.zero);
    n.updateMeasurement(const Offset(200, 0));
    n.commitMeasurement();
    n.setGridColumns(32);
    n.setFeetPerCell(10);
    n.setDiagonalRule(2);
    n.setShowAllHp(true);
    await t.runAsync(n.fillFog);
    await t.pump(const Duration(seconds: 3));
    await settle();
    for (var i = 0; i < 5; i++) {
      await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 400)));
      await t.pump(const Duration(seconds: 3));
    }
    await t.pumpWidget(const SizedBox());
    final saved = c.read(combatProvider).activeEncounter!;
    final sub = c.listen(battleMapProvider(id), (_, _) {});
    c.invalidate(battleMapProvider(id));
    final again = c.read(battleMapProvider(id).notifier);
    expect(saved.mapImages, hasLength(1));
    await t.runAsync(() => again.init(saved));
    final r = c.read(battleMapProvider(id));
    expect(again, isNot(same(n)));
    expect(r.images, hasLength(1));
    expect(r.shapes, hasLength(1));
    expect(r.strokes, hasLength(1));
    expect(r.persistentMeasurements, hasLength(1));
    expect(r.cellSize, closeTo(64, 0.01));
    expect(r.feetPerCell, 10);
    expect(r.diagonalRule, 2);
    expect(r.showAllHp, isTrue);
    expect(r.fogImage, isNotNull);
    sub.close();
    await t.pump(const Duration(seconds: 3));
    c.dispose();
  });
}
