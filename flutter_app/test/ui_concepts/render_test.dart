// Renders every concept screen to PNG at phone size:
//   SHOTS=<folder> flutter test test/ui_concepts/render_test.dart
import 'dart:io';
import 'dart:ui' as ui;

import 'package:dungeon_master_tool/domain/entities/schema/field_schema.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'book.dart';
import 'data.dart';
import 'edit.dart';
import 'fields.dart';
import 'gallery.dart';
import 'goblin.dart';
import 'table.dart';

Future<void> _fonts() async {
  Future<void> family(String name, List<String> files) async {
    final loader = FontLoader(name);
    for (final f in files) {
      loader.addFont(Future.value(ByteData.sublistView(File(f).readAsBytesSync())));
    }
    await loader.load();
  }

  for (final n in ['Alegreya', 'AlegreyaSans', 'Barlow', 'BarlowC', 'Manrope', 'Brico']) {
    await family(n, [for (final w in [400, 500, 700, 800]) '$assetDir/$n$w.ttf']);
  }
  await family('MaterialIcons', [
    '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf'
  ]);
}

void main() {
  final shots = Platform.environment['SHOTS'] ?? '/tmp/ui_concepts';
  final screens = <String, Widget Function()>{
    'b-table-1': () => const TableWorlds(), 'b-table-2': () => const TableMonster(),
    'b-table-3': () => const TableCombat(),
    'd-goblin-1': () => const GoblinWorlds(), 'd-goblin-2': () => const GoblinMonster(),
    'd-goblin-3': () => const GoblinCombat(),
    for (final (i, t) in bookThemes.indexed)
      for (final (n, screen) in <Widget Function()>[
        () => BookWorlds(), () => BookMonster(), () => BookCombat()
      ].indexed)
        'a-book-t$i-${n + 1}': () {
          bookTheme = t;
          return screen();
        },
    for (final (i, t) in galleryThemes.indexed)
      for (final (n, screen) in <Widget Function()>[
        () => GalleryWorlds(), () => GalleryMonster(), () => GalleryCombat()
      ].indexed)
        'c-gallery-t$i-${n + 1}': () {
          galleryTheme = t;
          return screen();
        },
  };

  for (final MapEntry(:key, :value) in screens.entries) {
    testWidgets(key, (t) async {
      debugDisableShadows = false;
      await t.runAsync(_fonts);
      t.view.physicalSize = const Size(780, 1688);
      t.view.devicePixelRatio = 2;
      addTearDown(t.view.reset);
      // Decode the pictures before any screen asks for them.
      await t.pumpWidget(const MaterialApp(home: SizedBox()));
      final context = t.element(find.byType(SizedBox).first);
      await t.runAsync(() async {
        for (final name in images) {
          await precacheImage(art(name), context);
        }
      });
      final boundary = GlobalKey();
      await t.pumpWidget(RepaintBoundary(
        key: boundary,
        child: MaterialApp(debugShowCheckedModeBanner: false, home: Material(child: value())),
      ));
      await t.pumpAndSettle();
      await t.runAsync(() async {
        final render = boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final image = await render.toImage(pixelRatio: 2);
        final png = await image.toByteData(format: ui.ImageByteFormat.png);
        Directory(shots).createSync(recursive: true);
        File('$shots/$key.png').writeAsBytesSync(png!.buffer.asUint8List());
      });
      debugDisableShadows = true;
    });
  }

  for (final (key, skin) in [
    ('stress-a', () => Skin.book(bookThemes.first)),
    ('stress-c', () => Skin.gallery(galleryThemes.first)),
  ]) {
    testWidgets(key, (t) async {
      // Every field type the app has is on the card exactly once.
      final listed = [for (final g in groups.values) ...g];
      expect(listed.toSet(), FieldType.values.toSet());
      expect(listed.length, FieldType.values.length);
      await t.runAsync(_fonts);
      t.view.physicalSize = const Size(780, 8000);
      t.view.devicePixelRatio = 2;
      addTearDown(t.view.reset);
      await t.pumpWidget(const MaterialApp(home: SizedBox()));
      final context = t.element(find.byType(SizedBox).first);
      await t.runAsync(() async {
        for (final name in images) {
          await precacheImage(art(name), context);
        }
      });
      final boundary = GlobalKey();
      await t.pumpWidget(MaterialApp(
        debugShowCheckedModeBanner: false,
        home: Material(
          child: SingleChildScrollView(
            child: RepaintBoundary(
                key: boundary, child: StressCard(skin(), key.endsWith('a') ? 'A1' : 'C1')),
          ),
        ),
      ));
      await t.pumpAndSettle();
      await t.runAsync(() async {
        final render = boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final image = await render.toImage(pixelRatio: 2);
        final png = await image.toByteData(format: ui.ImageByteFormat.png);
        File('$shots/$key.png').writeAsBytesSync(png!.buffer.asUint8List());
      });
    });
  }

  // Edit mode and the template editor. `null` height = as tall as the page.
  final more = <String, (double?, Widget Function(Skin, String))>{
    'edit': (null, (s, n) => EditCard(s, n)),
    'tpl-1': (844, (s, _) => TemplateLayout(s)),
    'tpl-2': (844, (s, _) => TemplatePicker(s)),
    'tpl-3': (844, (s, _) => TemplateTableSettings(s)),
  };
  for (final (id, skin) in [
    ('a', () => Skin.book(bookThemes.first)),
    ('c', () => Skin.gallery(galleryThemes.first)),
  ]) {
    for (final MapEntry(:key, :value) in more.entries) {
      testWidgets('$key-$id', (t) async {
        final (height, build) = value;
        await t.runAsync(_fonts);
        t.view.physicalSize = Size(780, (height ?? 6000) * 2);
        t.view.devicePixelRatio = 2;
        addTearDown(t.view.reset);
        await t.pumpWidget(const MaterialApp(home: SizedBox()));
        final context = t.element(find.byType(SizedBox).first);
        await t.runAsync(() async {
          for (final name in images) {
            await precacheImage(art(name), context);
          }
        });
        final boundary = GlobalKey();
        final screen = RepaintBoundary(
            key: boundary, child: build(skin(), id == 'a' ? 'A1' : 'C1'));
        await t.pumpWidget(MaterialApp(
          debugShowCheckedModeBanner: false,
          home: Material(
              child: height == null ? SingleChildScrollView(child: screen) : screen),
        ));
        await t.pumpAndSettle();
        await t.runAsync(() async {
          final render = boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
          final image = await render.toImage(pixelRatio: 2);
          final png = await image.toByteData(format: ui.ImageByteFormat.png);
          Directory(shots).createSync(recursive: true);
          File('$shots/$key-$id.png').writeAsBytesSync(png!.buffer.asUint8List());
        });
      });
    }
  }
}
